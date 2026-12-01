"""Ghi GPS xe buýt và xử lý quẹt vé. Mọi dòng được lọc trước để không làm hỏng cả lô."""
import sys
from collections import Counter

import pymysql

from streaming_db import conn, fmt, multi_insert

_GPS_HEAD = "INSERT INTO gps_record (bus_id,trip_id,recorded_at,latitude,longitude,speed_kmh,heading)"
_GPS_TAIL = "ON DUPLICATE KEY UPDATE gps_id = gps_id"
SKEW_MS = 300_000  # ±5 phút so với giờ DB, giống trigger / sp_scan_ticket


def _log(msg):
    print(msg, file=sys.stderr, flush=True)


def _db_now_ms(cur):
    cur.execute("SELECT UNIX_TIMESTAMP(NOW(3))*1000")
    return float(cur.fetchone()[0])


def _insert_gps(rows, stats):
    """Chèn lô; lô lỗi (trigger SIGNAL / FK / CHECK) thì tách đôi để cô lập dòng sai và bỏ nó."""
    try:
        multi_insert(_GPS_HEAD, "(%s,%s,%s,%s,%s,%s,%s)", rows, _GPS_TAIL)
    except pymysql.MySQLError as e:
        if len(rows) == 1:
            stats["bad"] += 1
            _log(f"gps: bỏ dòng lỗi {rows[0][:3]} -> {e.args}")
            return
        mid = len(rows) // 2
        _insert_gps(rows[:mid], stats)
        _insert_gps(rows[mid:], stats)


def write_gps(rows, cat):
    """rows: dict(bus_id, trip_id, ts, lat, lon, speed_kmh, heading) đã qua lọc kiểu ở Spark."""
    if not rows:
        return {"written": 0}
    cat.get(lambda: any(r["bus_id"] not in cat.buses for r in rows))
    cur = conn().cursor()
    now = _db_now_ms(cur)
    stats = Counter(bad=0, drop_bus=0, drop_ts=0, drop_coord=0)
    good = {}
    for r in rows:
        if r["bus_id"] not in cat.buses:
            stats["drop_bus"] += 1
        elif abs(r["ts"] - now) > SKEW_MS:
            stats["drop_ts"] += 1
        elif not r["lat"] or not r["lon"] or abs(r["lat"]) > 90 or abs(r["lon"]) > 180:
            stats["drop_coord"] += 1
        else:  # trùng (xe, giây): giữ điểm đến sau
            good[(r["bus_id"], int(r["ts"] // 1000))] = r
    trip_ids = {r["trip_id"] for r in good.values() if r["trip_id"] is not None}
    owner = {}
    if trip_ids:  # trip_id phải thuộc đúng xe, sai thì để NULL cho trigger tự gán chuyến đang chạy
        cur.execute("SELECT trip_id, bus_id FROM trip WHERE trip_id IN (%s)" % ",".join(["%s"] * len(trip_ids)),
                    list(trip_ids))
        owner = dict(cur.fetchall())
    out = []
    for (bus, sec), r in sorted(good.items()):  # sắp theo bus_id: tránh deadlock giữa các lô
        trip = r["trip_id"] if owner.get(r["trip_id"]) == bus else None
        sp, hd = r["speed_kmh"], r["heading"]
        out.append((bus, trip, fmt(sec * 1000), r["lat"], r["lon"],
                    sp if sp is not None and 0 <= sp <= 200 else None,
                    hd if hd is not None and 0 <= hd <= 359 else None))
    _insert_gps(out, stats)
    return {"written": len(out) - stats["bad"], **{k: v for k, v in stats.items() if v}}


def write_scan(rows, cat):
    """rows: dict(code, bus_id, route_id, stop_id, ts). Gọi sp_scan_ticket từng lượt, cộng lượt lên xe 'accepted'."""
    if not rows:
        return {"written": 0}
    cat.get(lambda: any(r["bus_id"] not in cat.buses for r in rows))
    cur = conn().cursor()
    now = _db_now_ms(cur)
    stats = Counter()
    boardings = Counter()
    for r in rows:
        if r["bus_id"] not in cat.buses or abs(r["ts"] - now) > SKEW_MS or not 0 < len(r["code"]) <= 32:
            stats["drop"] += 1
            continue
        try:
            cur.execute("CALL sp_scan_ticket(%s,%s,%s)", (r["code"], r["bus_id"], fmt(r["ts"])))
            res = cur.fetchone()
            while cur.nextset():  # đọc hết result set còn lại, nếu không kết nối bị lệch lệnh
                pass
        except pymysql.MySQLError as e:
            stats["sql_error"] += 1
            _log(f"scan: bỏ lượt bus={r['bus_id']} -> {e.args}")
            continue
        stats[res[0] if res else "no_result"] += 1
        if res and res[0] == "accepted":
            if r["route_id"] in cat.routes and r["stop_id"] in cat.stops:
                boardings[(fmt(r["ts"] // 60000 * 60000), r["route_id"], r["stop_id"])] += 1
            else:
                stats["drop_route_stop"] += 1
    for (w, route, stop), n in boardings.items():  # cộng dồn: replay có thể đếm trùng (at-least-once)
        try:
            cur.execute("INSERT INTO ridership_stats (window_start,route_id,stop_id,boardings) VALUES (%s,%s,%s,%s) "
                        "ON DUPLICATE KEY UPDATE boardings=boardings+VALUES(boardings)", (w, route, stop, n))
        except pymysql.MySQLError as e:
            stats["ridership_error"] += 1
            _log(f"ridership: bỏ {w},{route},{stop} -> {e.args}")
    return dict(stats)

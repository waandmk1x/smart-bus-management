"""Luồng GPS / quẹt vé lên-xuống: kiểm tra từng dòng rồi gọi thủ tục DB (các thủ tục đã idempotent nên
at-least-once an toàn). Dòng hỏng thì bỏ và đếm; lỗi dữ liệu (FK, CHECK...) của 1 dòng chỉ ghi log rồi đi tiếp."""
import sys
import time
from collections import Counter

import pymysql

from streaming_db import conn, fmt, retry

FUTURE_MS = 60_000  # ts quá 1 phút trong tương lai bị loại (sẽ làm hỏng "mới nhất thắng" của BUS_STATE)
# Lỗi do dữ liệu của dòng (FK 1452, CHECK 3819/4025, ngoài miền 1264/1265/1292/1366, NULL 1048, SIGNAL 1644).
# Lỗi khác (mất kết nối, deadlock hết lượt thử...) thì raise để batch thất bại và được phát lại.
_DATA_ERR = (1644, 3819, 4025, 1452, 1264, 1265, 1292, 1366, 1048)


def _log(msg):
    print(msg, file=sys.stderr, flush=True)


def _ok_ts(ts):
    return ts is not None and 0 < ts <= time.time() * 1000 + FUTURE_MS


def _call(cur, tag, sql, params, stats):
    """CALL 1 dòng. Trả True nếu chạy xong; False nếu dòng bị bỏ vì lỗi dữ liệu."""
    def run():
        cur.execute(sql, params)
        while cur.nextset():  # đọc hết result set còn lại, nếu không kết nối bị lệch lệnh
            pass
    try:
        retry(run)
        return True
    except pymysql.MySQLError as e:
        if not e.args or e.args[0] not in _DATA_ERR:
            raise
        stats["sql_error"] += 1
        _log(f"{tag}: bỏ dòng {params[:3]} -> {e.args}")
        return False


def _run(rows, tag, check, sql, to_params, on_done=None):
    """rows: dict từ Spark (None = JSON hỏng). check(r) -> bool hợp lệ; to_params(r) -> tham số CALL."""
    stats = Counter()
    cur = conn().cursor()
    for r in rows:
        if r is None or not check(r):
            stats["bad_msg"] += 1
        elif _call(cur, tag, sql, to_params(r), stats):
            stats["ok"] += 1
            if on_done:
                on_done(cur, stats, r)
    return dict(stats)


def write_gps(rows):
    """bus.gps -> sp_ingest_gps_signal(bus, trip, segment, next_stop, lat, lon, speed, heading, eta, recorded_at)."""
    def check(r):
        return (r["bus_id"] is not None and r["lat"] is not None and r["lon"] is not None and _ok_ts(r["ts"])
                and abs(r["lat"]) <= 90 and abs(r["lon"]) <= 180)

    def params(r):
        sp, hd, eta = r["speed_kmh"], r["heading"], r["eta_seconds"]
        return (r["bus_id"], r["trip_id"], r["segment_id"], r["next_stop_id"], r["lat"], r["lon"],
                sp if sp is not None and sp >= 0 else None, hd if hd is not None and 0 <= hd <= 360 else None,
                eta if eta is not None and eta >= 0 else None, fmt(r["ts"]))
    return _run(rows, "gps", check, "CALL sp_ingest_gps_signal(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)", params)


SCAN_TYPES = ("tap_in", "tap_out")


def write_scan(rows):
    """bus.ticket.scan -> sp_validate_and_scan_ticket(code, bus, trip, stop, scan_type, scanned_at, @r, @f);
    đếm kết quả theo loại quẹt, VD result_tap_in_VALID, result_tap_out_TRIP_MISMATCH."""
    def on_done(cur, stats, r):
        cur.execute("SELECT @r")
        stats[f"result_{r['type']}_{cur.fetchone()[0]}"] += 1
    return _run(rows, "scan",
                lambda r: bool(r["code"]) and len(r["code"]) <= 32 and r["bus_id"] is not None
                and r["stop_id"] is not None and r["type"] in SCAN_TYPES and _ok_ts(r["ts"]),
                "CALL sp_validate_and_scan_ticket(%s,%s,%s,%s,%s,%s,@r,@f)",
                lambda r: (r["code"], r["bus_id"], r["trip_id"], r["stop_id"], r["type"], fmt(r["ts"])), on_done)

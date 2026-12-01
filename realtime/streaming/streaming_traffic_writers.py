"""Ghi kết quả giao thông vào traffic_segment_live / traffic_segment_stats."""
import time

from streaming_db import conn, fmt, multi_insert
from streaming_los import metrics

_LIVE_COLS = ("vehicles", "density_per_km_lane", "avg_speed_kmh", "los", "last_event_at", "updated_at")
# Chỉ ghi đè khi cửa sổ mới hơn hoặc bằng; window_start gán CUỐI (phép gán chạy trái -> phải).
_LIVE_TAIL = "ON DUPLICATE KEY UPDATE " + ",".join(
    f"{c}=IF(VALUES(window_start)>=window_start,VALUES({c}),{c})" for c in _LIVE_COLS) \
    + ",window_start=GREATEST(window_start,VALUES(window_start))"
_STATS_COLS = ("vehicles", "avg_speed_kmh", "density_per_km_lane", "los",
               "veh_moto", "veh_car", "veh_truck", "veh_bus")
_STATS_TAIL = "ON DUPLICATE KEY UPDATE " + ",".join(f"{c}=VALUES({c})" for c in _STATS_COLS)
_last_purge = [0.0]
_last_decay = [0.0]


def write_live(rows, cat, window_s=10):
    """rows: (edge, window_start_ms, n, avg_speed_ms, last_ts_ms) từ TrafficState.live()."""
    cat.get(lambda: any(r[0] not in cat.seg for r in rows))
    out, unknown = [], 0
    for e, ws, n, avg, last in rows:
        seg = cat.seg.get(e)
        if seg is None:
            unknown += 1
            continue
        vh, d, sp, lv = metrics(n, avg, window_s, seg)
        out.append((seg[0], fmt(ws), vh, d, sp, lv, fmt(last, True)))
    multi_insert("INSERT INTO traffic_segment_live (segment_id,window_start,vehicles,density_per_km_lane,"
                 "avg_speed_kmh,los,last_event_at,updated_at)", "(%s,%s,%s,%s,%s,%s,%s,NOW(3))", out, _LIVE_TAIL)
    decayed = 0
    if time.time() - _last_decay[0] > 10:  # đoạn không còn xe quá 15 s: về 0 xe, tránh "xe ma" trên bản đồ
        _last_decay[0] = time.time()
        decayed = conn().cursor().execute(
            "UPDATE traffic_segment_live SET vehicles=0, density_per_km_lane=0, avg_speed_kmh=NULL, los='A' "
            "WHERE vehicles>0 AND updated_at < NOW(3) - INTERVAL 15 SECOND")
    return {"live": len(out), "unknown_edge": unknown, "decayed": decayed}


def write_stats(rows, cat, window_s=60):
    """rows: (edge, minute_ms, n, avg_speed_ms, n_moto, n_car, n_truck, n_bus) từ TrafficState.stats()."""
    cat.get(lambda: any(r[0] not in cat.seg for r in rows))
    out = []
    for r in rows:
        seg = cat.seg.get(r[0])
        if seg:
            vh, d, sp, lv = metrics(r[2], r[3], window_s, seg)
            out.append((seg[0], fmt(r[1]), vh, sp, d, lv, r[4], r[5], r[6], r[7]))
    multi_insert("INSERT INTO traffic_segment_stats (segment_id,window_start,vehicles,avg_speed_kmh,"
                 "density_per_km_lane,los,veh_moto,veh_car,veh_truck,veh_bus)",
                 "(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)", out, _STATS_TAIL)
    purged = 0
    if time.time() - _last_purge[0] > 300:  # mỗi 5 phút xóa thống kê cũ hơn 6 giờ
        _last_purge[0] = time.time()
        purged = conn().cursor().execute("DELETE FROM traffic_segment_stats WHERE window_start < NOW() - INTERVAL 6 HOUR")
    return {"stats": len(out), "purged": purged}

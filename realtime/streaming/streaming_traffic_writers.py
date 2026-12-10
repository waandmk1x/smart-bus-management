"""Ghi TRAFFIC_STATUS: mỗi trigger upsert MỌI đoạn trong catalog (đoạn không có xe -> tốc độ giới hạn, 'smooth')."""
from streaming_db import fmt, multi_insert
from streaming_los import congestion_level

_COLS = ("avg_speed", "congestion_level", "active_buses", "vehicle_count")
# Không ghi đè bằng lần đo cũ hơn (phát lại sau restart). measured_at gán CUỐI: MariaDB/MySQL gán từ trái sang phải
# nên các cột trước vẫn so với measured_at cũ. Dùng VALUES() để chạy cả MariaDB 10.4 lẫn MySQL 8.
_TAIL = "ON DUPLICATE KEY UPDATE " + ",".join(
    f"{c}=IF(VALUES(measured_at)>=measured_at,VALUES({c}),{c})" for c in _COLS) \
    + ",measured_at=GREATEST(measured_at,VALUES(measured_at))"


def write_traffic(live, max_ts, cat, window_s=10):
    """live: (edge, n, avg_speed_ms, last_ts_ms, n_bus) từ TrafficState.live(); max_ts: giờ sự kiện mới nhất (ms).
    vehicle_count = round(n bản ghi / cửa sổ) (mỗi xe 1 bản ghi/giây); active_buses cùng định nghĩa cho lớp 'bus'."""
    cat.get(lambda: any(r[0] not in cat.seg for r in live))
    by_edge = {r[0]: r for r in live}
    out = []
    for edge, (seg_id, _len, limit, _lanes) in cat.seg.items():
        r = by_edge.get(edge)
        if r:
            _, n, avg, last, nb = r
            speed = round(min(avg * 3.6, 999.9), 1)
            out.append((seg_id, speed, congestion_level(speed, limit), round(nb / window_s), round(n / window_s),
                        fmt(last)))
        else:
            out.append((seg_id, limit, "smooth", 0, 0, fmt(max_ts)))
    multi_insert("INSERT INTO TRAFFIC_STATUS (segment_id,avg_speed,congestion_level,active_buses,vehicle_count,"
                 "measured_at)", "(%s,%s,%s,%s,%s,%s)", out, _TAIL)
    return {"segments": len(out), "with_vehicles": len(by_edge),
            "unknown_edge": sum(1 for e in by_edge if e not in cat.seg)}

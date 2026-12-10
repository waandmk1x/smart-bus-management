"""Truy vấn chỉ-đọc cho dashboard (schema 21 bảng). Mọi tham số đi qua placeholder %s."""
import json
import os
import time

import pymysql
import pymysql.cursors

STALE_SECONDS = 30  # TRAFFIC_STATUS.measured_at cũ hơn mức này coi như đoạn không còn dữ liệu
# Chuyến đang chạy theo hợp đồng: status 'active', đã xuất bến, chưa kết thúc
RUNNING = "t.status = 'active' AND t.actual_dep_time IS NOT NULL AND t.actual_arr_time IS NULL"


def connect():
    """1 kết nối/request; timeout ngắn để DB treo không làm treo dashboard."""
    conn = pymysql.connect(
        host=os.environ.get("DB_HOST", "db"), port=int(os.environ.get("DB_PORT", "3306")),
        user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"],
        database=os.environ.get("DB_NAME", "smart_bus_db"), charset="utf8mb4",
        connect_timeout=3, read_timeout=5, write_timeout=5,
        cursorclass=pymysql.cursors.DictCursor, autocommit=True)
    with conn.cursor() as cur:
        cur.execute("SET SESSION max_statement_time = 3")  # MariaDB: giết truy vấn quá 3 s
    return conn


def _q(sql, args=()):
    conn = connect()
    try:
        with conn.cursor() as cur:
            cur.execute(sql, args)
            return cur.fetchall()
    finally:
        conn.close()


def _num(v):
    return None if v is None else float(v)


_seg_cache = {"at": 0.0, "body": None}


def segments():
    """Hình học tĩnh (SEGMENT JOIN ROAD, đường thẳng start->end), cache 10 phút (bytes JSON dựng sẵn)."""
    if _seg_cache["body"] is None or time.time() - _seg_cache["at"] > 600:
        rows = _q("SELECT s.segment_id, r.road_name, s.segment_name, r.road_type, r.speed_limit, r.lanes_count,"
                  " s.length_m, s.start_lat, s.start_lng, s.end_lat, s.end_lng"
                  " FROM SEGMENT s JOIN ROAD r USING (road_id) ORDER BY s.segment_id LIMIT 5000")
        out = [{"id": r["segment_id"], "name": r["road_name"], "seg": r["segment_name"], "type": r["road_type"],
                "limit": r["speed_limit"], "lanes": r["lanes_count"], "len": _num(r["length_m"]),
                "geo": [[_num(r["start_lat"]), _num(r["start_lng"])], [_num(r["end_lat"]), _num(r["end_lng"])]]}
               for r in rows]
        body = json.dumps(out, separators=(",", ":")).encode()
        if not rows:  # chưa seed: không cache để lần sau đọc lại
            return body
        _seg_cache["body"], _seg_cache["at"] = body, time.time()
    return _seg_cache["body"]


def traffic():
    """Mỗi dòng: [segment_id, tốc độ TB, mức, số xe, mật độ xe/km, active_buses, measured_at]. Chỉ dòng còn mới.
    Mật độ NULL với đoạn < 20 m (nút giao ngắn vài mét: 1-2 xe đã thành hàng trăm xe/km)."""
    rows = _q("SELECT ts.segment_id, ts.avg_speed, ts.congestion_level, ts.vehicle_count, ts.active_buses,"
              " IF(s.length_m >= 20, ts.vehicle_count / (s.length_m / 1000), NULL) AS density, ts.measured_at"
              " FROM TRAFFIC_STATUS ts JOIN SEGMENT s USING (segment_id)"
              " WHERE ts.measured_at >= NOW() - INTERVAL %s SECOND LIMIT 5000", (STALE_SECONDS,))
    return {"rows": [[r["segment_id"], _num(r["avg_speed"]), r["congestion_level"], r["vehicle_count"],
                      _num(r["density"]), r["active_buses"], r["measured_at"].strftime("%H:%M:%S")]
                     for r in rows]}


def buses():
    """Xe thuộc chuyến đang chạy + trạm kế + dự báo mới nhất (MAX nếu TRIP không phân hướng nên có dòng trùng)."""
    rows = _q(
        "SELECT x.*, IF(x.forecast IS NULL, NULL, fn_get_crowd_level(x.forecast, x.bus_id)) AS forecast_level FROM ("
        "SELECT b.bus_id, b.license_plate, r.route_name, bs.lat, bs.lng, bs.speed_kmh, bs.passenger_count,"
        " fn_get_crowd_level(bs.passenger_count, b.bus_id) AS crowd, bs.eta_seconds, bs.signal_status,"
        " TIMESTAMPDIFF(SECOND, bs.updated_at, NOW()) AS age_s, st.stop_name,"
        " (SELECT MAX(cf.predicted_count) FROM CROWD_FORECAST cf WHERE cf.trip_id = bs.trip_id"
        "    AND cf.stop_id = bs.next_stop_id AND cf.predicted_at = (SELECT MAX(c2.predicted_at)"
        "    FROM CROWD_FORECAST c2 WHERE c2.trip_id = bs.trip_id AND c2.stop_id = bs.next_stop_id)) AS forecast"
        " FROM BUS_STATE bs JOIN BUS b USING (bus_id) JOIN TRIP t ON t.trip_id = bs.trip_id"
        " JOIN ROUTE r ON r.route_id = t.route_id LEFT JOIN STOP st ON st.stop_id = bs.next_stop_id"
        f" WHERE {RUNNING} LIMIT 500) x")
    out = []
    for r in rows:
        out.append({"id": r["bus_id"], "plate": r["license_plate"], "route": r["route_name"],
                    "lat": _num(r["lat"]), "lon": _num(r["lng"]), "speed": _num(r["speed_kmh"]),
                    "pax": r["passenger_count"], "crowd": r["crowd"], "eta": r["eta_seconds"],
                    "signal": r["signal_status"], "age": r["age_s"], "stop": r["stop_name"],
                    "forecast": r["forecast"], "forecast_level": r["forecast_level"]})
    return {"buses": out}


def kpi():
    lvl = {r["congestion_level"]: r["n"] for r in _q(
        "SELECT congestion_level, COUNT(*) AS n FROM TRAFFIC_STATUS"
        " WHERE measured_at >= NOW() - INTERVAL %s SECOND GROUP BY congestion_level", (STALE_SECONDS,))}
    agg = _q("SELECT COALESCE(SUM(vehicle_count), 0) AS veh,"
             " SUM(avg_speed * vehicle_count) / NULLIF(SUM(vehicle_count), 0) AS spd"
             " FROM TRAFFIC_STATUS WHERE measured_at >= NOW() - INTERVAL %s SECOND", (STALE_SECONDS,))[0]
    lag = _q("SELECT TIMESTAMPDIFF(SECOND, MAX(measured_at), NOW()) AS lag_s FROM TRAFFIC_STATUS")[0]["lag_s"]
    top = _q("SELECT s.segment_id, r.road_name, ts.congestion_level, ts.avg_speed FROM TRAFFIC_STATUS ts"
             " JOIN SEGMENT s USING (segment_id) JOIN ROAD r USING (road_id)"
             " WHERE ts.measured_at >= NOW() - INTERVAL %s SECOND"
             " ORDER BY FIELD(ts.congestion_level, 'blocked', 'heavy', 'moderate', 'smooth'), ts.avg_speed LIMIT 5",
             (STALE_SECONDS,))
    run = _q("SELECT COUNT(*) AS trips, COALESCE(SUM(bs.signal_status = 'online'), 0) AS online"
             " FROM TRIP t LEFT JOIN BUS_STATE bs ON bs.bus_id = t.bus_id AND bs.trip_id = t.trip_id"
             f" WHERE {RUNNING}")[0]
    # khách lên = lượt tap_in hợp lệ; đủ mọi tuyến (<= vài chục) để tổng không thiếu
    routes = _q("SELECT r.route_name, COUNT(*) AS n FROM TICKET_SCAN s JOIN TRIP t ON t.trip_id = s.trip_id"
                " JOIN ROUTE r ON r.route_id = t.route_id WHERE s.scanned_at >= NOW() - INTERVAL 5 MINUTE"
                " AND s.scan_type = 'tap_in' AND s.result = 'VALID' GROUP BY r.route_id, r.route_name ORDER BY n DESC")
    scans = _q("SELECT IF(result = 'VALID', CONCAT('VALID_', UPPER(scan_type)), result) AS result, COUNT(*) AS n"
               " FROM TICKET_SCAN WHERE scanned_at >= NOW() - INTERVAL 5 MINUTE GROUP BY 1 ORDER BY n DESC LIMIT 12")
    return {"levels": lvl, "vehicles": _num(agg["veh"]), "avg_speed": _num(agg["spd"]),
            "top_congested": [{"id": r["segment_id"], "name": r["road_name"], "level": r["congestion_level"],
                               "speed": _num(r["avg_speed"])} for r in top],
            "trips_running": run["trips"], "buses_online": int(run["online"]), "data_lag_s": lag,
            "boardings_5m": sum(int(r["n"]) for r in routes),
            "top_routes": [{"route": r["route_name"], "boarded": int(r["n"])} for r in routes[:10]],
            "scans_5m": {r["result"]: r["n"] for r in scans}}

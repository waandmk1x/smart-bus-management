"""Truy vấn chỉ-đọc cho dashboard. Mọi tham số đi qua placeholder %s."""
import json
import os
import time

import pymysql
import pymysql.cursors

STALE_SECONDS = 30  # đoạn có updated_at cũ hơn mức này coi như trống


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
    """Hình học tĩnh, cache 10 phút trong bộ nhớ (trả bytes JSON dựng sẵn)."""
    if _seg_cache["body"] is None or time.time() - _seg_cache["at"] > 600:
        rows = _q("SELECT segment_id, street_name, road_type, length_m, lanes, free_flow_kmh,"
                  " geometry_json FROM road_segment ORDER BY segment_id LIMIT 5000")
        out = [{"id": r["segment_id"], "name": r["street_name"], "type": r["road_type"],
                "len": _num(r["length_m"]), "lanes": r["lanes"], "ff": _num(r["free_flow_kmh"]),
                "geo": json.loads(r["geometry_json"])} for r in rows]
        body = json.dumps(out, separators=(",", ":")).encode()
        if not rows:  # chưa seed: không cache để lần sau đọc lại
            return body
        _seg_cache["body"], _seg_cache["at"] = body, time.time()
    return _seg_cache["body"]


def traffic():
    """Mỗi dòng: [segment_id, xe, mật độ/km/làn, tốc độ, LOS]. Chỉ dòng còn mới."""
    rows = _q("SELECT segment_id, vehicles, density_per_km_lane, avg_speed_kmh, los"
              " FROM traffic_segment_live WHERE updated_at >= NOW(3) - INTERVAL %s SECOND LIMIT 5000",
              (STALE_SECONDS,))
    return {"rows": [[r["segment_id"], _num(r["vehicles"]), _num(r["density_per_km_lane"]),
                      _num(r["avg_speed_kmh"]), r["los"]] for r in rows]}


def buses():
    rows = _q("SELECT bus_id, bus_code, license_plate, route_code, direction, latitude, longitude,"
              " speed_kmh, heading, TIMESTAMPDIFF(SECOND, recorded_at, NOW()) AS age_s"
              " FROM v_bus_realtime WHERE is_online = 1 LIMIT 500")
    return {"buses": [{"id": r["bus_id"], "code": r["bus_code"], "plate": r["license_plate"],
                       "route": r["route_code"], "dir": r["direction"], "lat": _num(r["latitude"]),
                       "lon": _num(r["longitude"]), "speed": _num(r["speed_kmh"]),
                       "heading": r["heading"], "age": r["age_s"]} for r in rows]}


def kpi():
    agg = _q("SELECT COUNT(*) AS segs, COALESCE(SUM(vehicles),0) AS veh,"
             " SUM(avg_speed_kmh * vehicles) / NULLIF(SUM(IF(avg_speed_kmh IS NULL, 0, vehicles)),0) AS spd,"
             " SUM(los IN ('E','F')) AS ef,"
             " AVG(TIMESTAMPDIFF(MICROSECOND, last_event_at, updated_at)) / 1000000 AS pipe_s,"
             " TIMESTAMPDIFF(MICROSECOND, MAX(updated_at), NOW(3)) / 1000000 AS lag_s"
             " FROM traffic_segment_live WHERE updated_at >= NOW(3) - INTERVAL %s SECOND",
             (STALE_SECONDS,))[0]
    # lag_s toàn cục (kể cả dòng cũ) để biết pipeline đã dừng hay chỉ thưa dữ liệu
    lag = _q("SELECT TIMESTAMPDIFF(MICROSECOND, MAX(updated_at), NOW(3)) / 1000000 AS lag_s"
             " FROM traffic_segment_live")[0]["lag_s"]
    los = {r["los"]: r["n"] for r in _q(
        "SELECT los, COUNT(*) AS n FROM traffic_segment_live WHERE updated_at >= NOW(3) - INTERVAL %s SECOND"
        " GROUP BY los", (STALE_SECONDS,))}
    top = _q("SELECT s.segment_id, s.street_name, l.los, l.avg_speed_kmh, l.vehicles"
             " FROM traffic_segment_live l JOIN road_segment s USING (segment_id)"
             " WHERE l.updated_at >= NOW(3) - INTERVAL %s SECOND"
             " ORDER BY l.los DESC, l.avg_speed_kmh ASC LIMIT 5", (STALE_SECONDS,))
    nbus = _q("SELECT COUNT(*) AS n FROM v_bus_realtime WHERE is_online = 1")[0]["n"]
    routes = _q("SELECT r.route_code, SUM(rs.boardings) AS n FROM ridership_stats rs"
                " JOIN route r USING (route_id) WHERE rs.window_start >= NOW() - INTERVAL 5 MINUTE"
                " GROUP BY r.route_code ORDER BY n DESC LIMIT 5")
    boardings = _q("SELECT COALESCE(SUM(boardings), 0) AS n FROM ridership_stats"
                   " WHERE window_start >= NOW() - INTERVAL 5 MINUTE")[0]["n"]
    return {"segments": agg["segs"], "vehicles": _num(agg["veh"]), "avg_speed": _num(agg["spd"]),
            "los": los, "pct_ef": round(100 * float(agg["ef"] or 0) / agg["segs"], 1) if agg["segs"] else None,
            "top_congested": [{"id": r["segment_id"], "name": r["street_name"], "los": r["los"],
                               "speed": _num(r["avg_speed_kmh"]), "vehicles": _num(r["vehicles"])} for r in top],
            "buses_online": nbus,
            "boardings_5m": int(boardings),  # tổng mọi tuyến, không chỉ top 5
            "top_routes": [{"route": r["route_code"], "boardings": int(r["n"])} for r in routes],
            "pipeline_s": _num(agg["pipe_s"]), "data_lag_s": _num(lag)}


def history(segment_id):
    rows = _q("SELECT window_start, vehicles, avg_speed_kmh, los FROM traffic_segment_stats"
              " WHERE segment_id = %s AND window_start >= NOW() - INTERVAL 60 MINUTE"
              " ORDER BY window_start LIMIT 120", (segment_id,))
    return {"segment_id": segment_id, "points": [
        [r["window_start"].strftime("%H:%M"), _num(r["vehicles"]), _num(r["avg_speed_kmh"]), r["los"]]
        for r in rows]}

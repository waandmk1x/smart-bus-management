"""Seed DB từ kịch bản SUMO (idempotent: chạy lại không nhân đôi). Dùng: python seed-database.py
Dữ liệu: road_segment (edge), bus_stop (busStop), route + route_stop (ptLine OSM), pool bus SIM-xxxx, vé giả lập.
Nguồn tuyến/trạm là OpenStreetMap, hành khách/vé là DỮ LIỆU SINH GIẢ LẬP (xem README)."""
import importlib
import json
import os
import re
import secrets
import xml.etree.ElementTree as ET
from datetime import datetime
import sumolib
from sumolib.geomhelper import positionAtShapeOffset

cfg = importlib.import_module("scenario-config")
Db = importlib.import_module("sim-db").Db
POOL_SIZE, MONTHLY_PAID, UNPAID, CANCELLED = 300, 5000, 50, 50
STOP_ADDR = "sumo:"  # bus_stop không có cột id ngoài -> lưu id busStop SUMO ở address (không đổi schema)


def route_code(line):
    """'78:0' -> '78'; '78:1' -> '78-2' (trùng mã thì thêm hậu tố, giới hạn 10 ký tự theo schema)."""
    ref, idx = line.rsplit(":", 1)
    return (ref if idx == "0" else f"{ref}-{int(idx) + 1}")[:10]


def seed_segments(db, net):
    ff = json.load(open(os.path.join(cfg.SCEN, "freeflow.json")))
    rows = []
    for e in net.getEdges():
        geo = [[round(lat, 6), round(lon, 6)] for lon, lat in (net.convertXY2LonLat(x, y) for x, y in e.getShape())]
        rows.append((e.getID(), (e.getName() or None) and e.getName()[:150], e.getType()[:40], round(e.getLength(), 1),
                     e.getLaneNumber(), ff.get(e.getID()), json.dumps(geo, separators=(",", ":"))))
    db.many("INSERT INTO road_segment (edge_id,street_name,road_type,length_m,lanes,free_flow_kmh,geometry_json) "
            "VALUES (%s,%s,%s,%s,%s,%s,%s) ON DUPLICATE KEY UPDATE street_name=VALUES(street_name),"
            "road_type=VALUES(road_type),length_m=VALUES(length_m),lanes=VALUES(lanes),"
            "free_flow_kmh=VALUES(free_flow_kmh),geometry_json=VALUES(geometry_json)", rows)
    return len(rows)


def seed_stops(db, net):
    have = {r[0] for r in db.query("SELECT address FROM bus_stop WHERE address LIKE %s", (STOP_ADDR + "%",))}
    rows = []
    for s in ET.parse(os.path.join(cfg.SCEN, "bus-stops.add.xml")).getroot().iter("busStop"):
        if STOP_ADDR + s.get("id") in have:
            continue
        mid = (float(s.get("startPos")) + float(s.get("endPos"))) / 2
        x, y = positionAtShapeOffset(net.getLane(s.get("lane")).getShape(), mid)
        lon, lat = net.convertXY2LonLat(x, y)
        rows.append(((s.get("name") or "Trạm " + s.get("id"))[:100], STOP_ADDR + s.get("id"), round(lat, 6), round(lon, 6)))
    db.many("INSERT INTO bus_stop (stop_name,address,latitude,longitude) VALUES (%s,%s,%s,%s)", rows)
    return len(rows)


def seed_routes(db, net):
    """Mỗi flow buýt = 1 route outbound; route_stop theo thứ tự <stop> trong route."""
    root = ET.parse(os.path.join(cfg.SCEN, "bus-flows-600.rou.xml")).getroot()
    routes = {r.get("id"): r for r in root.iter("route")}
    stop_id = {a[len(STOP_ADDR):]: i for i, a in db.query("SELECT stop_id,address FROM bus_stop WHERE address LIKE %s", (STOP_ADDR + "%",))}
    n = 0
    for fl in root.iter("flow"):
        name = next((p.get("value") for p in fl.iter("param") if p.get("key") == "name"), fl.get("line"))
        r = routes[fl.get("route")]
        parts = [p.strip() for p in re.split(r"\s+-\s+", name)]
        km = max(sum(net.getEdge(e).getLength() for e in r.get("edges").split()) / 1000, 0.01)
        rid = db.execute(
            "INSERT INTO route (route_code,route_name,starting_point,ending_point,distance_km) VALUES (%s,%s,%s,%s,%s) "
            "ON DUPLICATE KEY UPDATE route_id=LAST_INSERT_ID(route_id),route_name=VALUES(route_name),"
            "starting_point=VALUES(starting_point),ending_point=VALUES(ending_point),distance_km=VALUES(distance_km)",
            (route_code(fl.get("line")), name[:100], parts[0][:150], parts[-1][:150], round(km, 2)))
        stops = [stop_id[s.get("busStop")] for s in r.iter("stop") if s.get("busStop") in stop_id]
        db.many("INSERT INTO route_stop (route_id,direction,stop_order,stop_id) VALUES (%s,'outbound',%s,%s) "
                "ON DUPLICATE KEY UPDATE stop_id=VALUES(stop_id)", [(rid, i + 1, s) for i, s in enumerate(stops)])
        db.execute("DELETE FROM route_stop WHERE route_id=%s AND direction='outbound' AND stop_order>%s", (rid, len(stops)))
        n += 1
    return n


def seed_buses(db):
    rows = [(f"SIM-{i:04d}", f"HN-SIM-{i:04d}", "Xe buýt mô phỏng", 30 + i % 3 * 5, 20 + i % 4 * 5, f"VAL-SIM-{i:04d}")
            for i in range(1, POOL_SIZE + 1)]
    db.many("INSERT INTO bus (bus_code,license_plate,bus_type,seating_capacity,standing_capacity,validator_device_id,status) "
            "VALUES (%s,%s,%s,%s,%s,%s,'active') ON DUPLICATE KEY UPDATE status='active'", rows)
    return POOL_SIZE


def seed_tickets(db):
    """Bù cho đủ số lượng mục tiêu (idempotent). Vé tháng liên tuyến, không hết hạn, mã hex ngẫu nhiên."""
    now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    specs = [("paid", MONTHLY_PAID), ("unpaid", UNPAID), ("cancelled", CANCELLED)]
    added = 0
    for status, target in specs:
        have = db.scalar("SELECT COUNT(*) FROM ticket WHERE ticket_type='monthly' AND status=%s AND max_rides IS NULL "
                         "AND passenger_id IS NULL AND route_id IS NULL AND trip_id IS NULL", (status,))
        rows = [(secrets.token_hex(16), status, now, now if status == "paid" else None, "ewallet" if status == "paid" else None)
                for _ in range(max(target - have, 0))]
        db.many("INSERT INTO ticket (ticket_code,ticket_type,original_price,valid_from,max_rides,status,paid_at,payment_method) "
                "VALUES (%s,'monthly',200000,%s,NULL,%s,%s,%s)", [(c, v, s, p, m) for c, s, v, p, m in rows])
        added += len(rows)
    return added


def ensure_seeded(db):
    """Gọi khi khởi động: chỉ seed khi DB trống (road_segment rỗng)."""
    if db.scalar("SELECT COUNT(*) FROM road_segment") == 0:
        seed_all(db)


def seed_all(db):
    net = sumolib.net.readNet(os.path.join(cfg.SCEN, "net.net.xml.gz"))
    print("seed road_segment:", seed_segments(db, net))
    print("seed bus_stop (mới):", seed_stops(db, net))
    print("seed route:", seed_routes(db, net))
    print("seed bus:", seed_buses(db))
    print("seed ticket (mới):", seed_tickets(db))


if __name__ == "__main__":
    seed_all(Db())
    d = Db()
    for t in ("road_segment", "bus_stop", "route", "route_stop", "bus", "ticket"):
        print(f"{t}: {d.scalar(f'SELECT COUNT(*) FROM {t}')} dòng")

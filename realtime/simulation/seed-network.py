"""Seed phần mạng đường + tuyến buýt từ kịch bản SUMO vào ROAD, SEGMENT, STOP, ROUTE, ROUTE_STOP.
Idempotent: SEGMENT/STOP khóa theo external_ref (id edge/busStop SUMO), ROUTE khóa theo route_name. Nguồn: OpenStreetMap."""
import importlib
import os
import re
import xml.etree.ElementTree as ET
from collections import defaultdict
from sumolib.geomhelper import positionAtShapeOffset

cfg = importlib.import_module("scenario-config")


def route_name(ref):
    return f"Tuyến {ref}"[:100]


def edge_of_lane(lane_id):
    return lane_id.rsplit("_", 1)[0]


def seed_roads_segments(db, net):
    """ROAD = gom edge theo (tên đường OSM, loại); speed_limit = tốc độ lớn nhất của các edge (km/h), lanes_count = số làn lớn nhất.
    SEGMENT = mỗi edge 1 dòng, tọa độ 2 đầu shape đổi sang WGS84. Tập edge = net.getEdges() (không có edge nội bộ nút giao)."""
    groups = defaultdict(list)
    for e in net.getEdges():
        typ = (e.getType() or "highway.unknown")[:30]
        groups[((e.getName() or f"Đường không tên ({typ})")[:150], typ)].append(e)
    for (name, typ), edges in groups.items():
        spd, lanes = round(max(e.getSpeed() for e in edges) * 3.6), max(e.getLaneNumber() for e in edges)
        rid = db.scalar("SELECT road_id FROM ROAD WHERE road_name=%s AND road_type=%s LIMIT 1", (name, typ))
        if rid is None:
            rid = db.execute("INSERT INTO ROAD (road_name,road_type,speed_limit,lanes_count) VALUES (%s,%s,%s,%s)",
                             (name, typ, max(spd, 1), lanes))
        else:
            db.execute("UPDATE ROAD SET speed_limit=%s, lanes_count=%s, status='active' WHERE road_id=%s", (max(spd, 1), lanes, rid))
        rows = []
        for e in edges:
            shp = e.getShape()
            (lon1, lat1), (lon2, lat2) = net.convertXY2LonLat(*shp[0]), net.convertXY2LonLat(*shp[-1])
            rows.append((rid, (e.getName() or None), round(lat1, 7), round(lon1, 7), round(lat2, 7), round(lon2, 7),
                         max(round(e.getLength(), 1), 0.1), e.getID()))
        db.many("INSERT INTO SEGMENT (road_id,segment_name,start_lat,start_lng,end_lat,end_lng,length_m,external_ref) "
                "VALUES (%s,%s,%s,%s,%s,%s,%s,%s) ON DUPLICATE KEY UPDATE road_id=VALUES(road_id),"
                "segment_name=VALUES(segment_name),start_lat=VALUES(start_lat),start_lng=VALUES(start_lng),"
                "end_lat=VALUES(end_lat),end_lng=VALUES(end_lng),length_m=VALUES(length_m)", rows)
    return len(groups), sum(len(v) for v in groups.values())


def seed_stops(db, net):
    seg = dict((r[0], r[1]) for r in db.query("SELECT external_ref, segment_id FROM SEGMENT WHERE external_ref IS NOT NULL"))
    rows = []
    for s in ET.parse(os.path.join(cfg.SCEN, "bus-stops.add.xml")).getroot().iter("busStop"):
        mid = (float(s.get("startPos")) + float(s.get("endPos"))) / 2
        lane = net.getLane(s.get("lane"))
        lon, lat = net.convertXY2LonLat(*positionAtShapeOffset(lane.getShape(), mid))
        rows.append((seg.get(edge_of_lane(s.get("lane"))), (s.get("name") or "Trạm " + s.get("id"))[:100],
                     round(lat, 7), round(lon, 7), s.get("id")))
    db.many("INSERT INTO STOP (segment_id,stop_name,lat,lng,external_ref) VALUES (%s,%s,%s,%s,%s) "
            "ON DUPLICATE KEY UPDATE segment_id=VALUES(segment_id),stop_name=VALUES(stop_name),lat=VALUES(lat),lng=VALUES(lng)", rows)
    return len(rows)


def seed_routes(db, net):
    """Mỗi ref tuyến = 1 ROUTE; ptLine 'ref:0' = outbound, 'ref:1' = inbound. Trạm lặp trong cùng chiều: giữ lần đầu (PK)."""
    root = ET.parse(os.path.join(cfg.SCEN, "bus-flows-600.rou.xml")).getroot()
    routes = {r.get("id"): r for r in root.iter("route")}
    stop_id = dict(db.query("SELECT external_ref, stop_id FROM STOP WHERE external_ref IS NOT NULL"))
    by_ref, n_rs = defaultdict(dict), 0
    for fl in root.iter("flow"):
        ref, idx = fl.get("line").rsplit(":", 1)
        name = next((p.get("value") for p in fl.iter("param") if p.get("key") == "name"), ref)
        by_ref[ref][idx] = (name, routes[fl.get("route")])
    for ref, dirs in by_ref.items():
        name, r = dirs.get("0") or dirs["1"]
        parts = [p.strip() for p in re.split(r"\s+-\s+", name)]
        km = max(sum(net.getEdge(e).getLength() for e in r.get("edges").split()) / 1000, 0.01)
        args = (parts[0][:150], parts[-1][:150], round(km, 2), route_name(ref))
        rid = db.scalar("SELECT route_id FROM ROUTE WHERE route_name=%s LIMIT 1", (route_name(ref),))
        if rid is None:
            rid = db.execute("INSERT INTO ROUTE (start_point,end_point,distance_km,route_name) VALUES (%s,%s,%s,%s)", args)
        else:
            db.execute("UPDATE ROUTE SET start_point=%s,end_point=%s,distance_km=%s,status='active' WHERE route_name=%s", args)
        for idx, direction in (("0", "outbound"), ("1", "inbound")):
            if idx not in dirs:
                continue
            ids = list(dict.fromkeys(stop_id[s.get("busStop")] for s in dirs[idx][1].iter("stop") if s.get("busStop") in stop_id))
            db.many("INSERT INTO ROUTE_STOP (route_id,direction,stop_id,stop_order) VALUES (%s,%s,%s,%s) "
                    "ON DUPLICATE KEY UPDATE stop_order=VALUES(stop_order)", [(rid, direction, s, i + 1) for i, s in enumerate(ids)])
            if ids:
                db.execute("DELETE FROM ROUTE_STOP WHERE route_id=%s AND direction=%s AND stop_id NOT IN (%s)"
                           % ("%s", "%s", ",".join(map(str, ids))), (rid, direction))
            n_rs += len(ids)
    return len(by_ref), n_rs

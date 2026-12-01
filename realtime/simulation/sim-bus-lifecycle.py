"""Vòng đời xe buýt: cấp bus từ pool DB khi xuất bến (INSERT trip running), GPS 5 s/lần, quẹt vé khi dừng trạm,
trả bus + UPDATE trip khi tới đích. DB lỗi thì bỏ qua xe đó (mô phỏng vẫn chạy)."""
import collections
import importlib
import json
import os
import libsumo

seed = importlib.import_module("seed-database")  # dùng route_code() cho cùng quy tắc đặt mã
cfg = importlib.import_module("scenario-config")
GPS_EVERY_S, DEFAULT_DWELL_S, ETA_SLACK = 5, 20.0, 1.3   # ETA = thời gian tự do x 1,3 + dừng trạm


class Bus:
    def __init__(self, vid, bus_id, trip_id, route_id, capacity):
        self.vid, self.bus_id, self.trip_id, self.route_id, self.cap = vid, bus_id, trip_id, route_id, capacity
        self.onboard, self.at_stop, self.pending = 0, False, []   # pending: [(sim_t đến hạn, code, stop_id)]
        self.phase = hash(vid) % GPS_EVERY_S                       # rải GPS đều qua các giây


class BusFleet:
    def __init__(self, db, sink, gen, speed, topics):
        self.db, self.sink, self.gen, self.speed, self.topics = db, sink, gen, speed, topics
        rows = db.query("SELECT bus_id, seating_capacity+standing_capacity FROM bus "
                        "WHERE bus_code LIKE 'SIM-%%' AND status='active' ORDER BY bus_id")
        self.cap = dict(rows)
        self.pool = collections.deque(self.cap)
        self.route_id = dict(db.query("SELECT route_code, route_id FROM route"))
        self.stop_id = {a[len(seed.STOP_ADDR):]: i for a, i in
                        db.query("SELECT address, stop_id FROM bus_stop WHERE address LIKE %s", (seed.STOP_ADDR + "%",))}
        self.buses, self.dropped, self.pool_exhausted = {}, set(), 0
        self.freeflow = json.load(open(os.path.join(cfg.SCEN, "freeflow.json")))   # km/h theo edge
        self.close_stale()

    def close_stale(self):
        """Khởi động: đóng mọi trip 'running' của pool bus cũ (lần chạy trước sập)."""
        n = self.db.execute("UPDATE trip SET status='cancelled' WHERE status='running' AND bus_id IN (%s)"
                            % ",".join(map(str, self.cap)))
        return n

    def depart(self, vid):
        route_id = self.route_id.get(seed.route_code(libsumo.vehicle.getLine(vid)))
        if route_id is None or not self.pool:
            self.pool_exhausted += route_id is not None
            self.dropped.add(vid)
            return
        bus_id = self.pool.popleft()
        free_s = sum(libsumo.lane.getLength(e + "_0") / max(self.freeflow.get(e, 30) / 3.6, 2.0) for e in libsumo.vehicle.getRoute(vid))
        est = max(60, int((free_s * ETA_SLACK + len(libsumo.vehicle.getStops(vid, 50)) * DEFAULT_DWELL_S) / self.speed))
        try:
            trip_id = self.db.execute(
                "INSERT INTO trip (route_id,direction,bus_id,scheduled_departure_at,scheduled_arrival_at,"
                "actual_departure_at,status) VALUES (%s,'outbound',%s,NOW(),NOW()+INTERVAL %s SECOND,NOW(),'running')",
                (route_id, bus_id, est))
        except Exception as ex:                      # DB lỗi: trả bus, xe vẫn chạy nhưng không phát
            print("depart_db_error", vid, ex, flush=True)
            self.pool.append(bus_id)
            self.dropped.add(vid)
            return
        self.buses[vid] = Bus(vid, bus_id, trip_id, route_id, self.cap[bus_id])

    def arrive(self, vid, status="completed"):
        self.dropped.discard(vid)
        b = self.buses.pop(vid, None)
        if b is None:
            return
        try:
            self.db.execute("UPDATE trip SET status=%s, actual_arrival_at=NOW() WHERE trip_id=%s AND status='running'",
                            (status, b.trip_id))
        except Exception as ex:
            print("arrive_db_error", vid, ex, flush=True)
        self.pool.append(b.bus_id)

    def step(self, t, now_ms):
        """Gọi mỗi giây mô phỏng sau simulationStep: GPS, dừng trạm, quẹt vé đến hạn."""
        for b in list(self.buses.values()):
            vid = b.vid
            if (t + b.phase) % GPS_EVERY_S == 0:
                lon, lat = libsumo.simulation.convertGeo(*libsumo.vehicle.getPosition(vid))
                self.sink.send(self.topics["gps"], str(b.bus_id), json.dumps(
                    {"bus_id": b.bus_id, "trip_id": b.trip_id, "ts": now_ms, "lat": round(lat, 6), "lon": round(lon, 6),
                     "speed_kmh": round(libsumo.vehicle.getSpeed(vid) * 3.6, 1),
                     "heading": int(round(libsumo.vehicle.getAngle(vid))) % 360}, separators=(",", ":")))
            at = libsumo.vehicle.isAtBusStop(vid)
            if at and not b.at_stop:                 # vừa vào trạm
                st = libsumo.vehicle.getStops(vid, 1)
                sid = self.stop_id.get(st[0].stoppingPlaceID) if st else None
                if sid:
                    b.onboard, scans = self.gen.at_stop(b.onboard, b.cap, st[0].duration or DEFAULT_DWELL_S)
                    b.pending = [(t + int(d) + 1, code, sid) for d, code in scans]
            b.at_stop = at
            while b.pending and b.pending[0][0] <= t:
                _, code, sid = b.pending.pop(0)
                self.sink.send(self.topics["scan"], str(b.bus_id), json.dumps(
                    {"code": code, "bus_id": b.bus_id, "trip_id": b.trip_id, "route_id": b.route_id,
                     "stop_id": sid, "ts": now_ms}, separators=(",", ":")))

    def reap_missing(self):
        """Bus không còn trong SUMO mà chưa có sự kiện 'arrived' (bị xóa) -> đóng trip."""
        alive = set(libsumo.vehicle.getIDList())
        for vid in [v for v in self.buses if v not in alive]:
            self.arrive(vid, "cancelled")

    def shutdown(self):
        for vid in list(self.buses):
            self.arrive(vid, "cancelled")

"""Xe buýt trên SUMO -> Kafka: GPS 5 s/lần (bus.gps), quẹt vé khi dừng trạm (bus.ticket.scan): khách xuống quẹt tap_out
ngay khi xe dừng, khách lên quẹt tap_in rải trong thời gian dừng. Số khách trên xe do DB tự tính từ các lượt quẹt. Chuyến (TRIP) do sim-trip-planner quản lý; DB lỗi thì mô phỏng vẫn chạy, các UPDATE chuyến xếp hàng chờ DB sống lại
(xe xuất bến đúng lúc DB chết thì không tạo được TRIP nên chạy mà không phát dữ liệu)."""
import importlib
import json
import time
import libsumo

planner_mod = importlib.import_module("sim-trip-planner")
GPS_EVERY_S, DEFAULT_DWELL_S, MIN_SPEED_MS = 5, 20.0, 3.0
dumps = lambda d: json.dumps(d, separators=(",", ":"))


class Bus:
    def __init__(self, vid, plan, cap):
        self.vid, self.plan, self.cap = vid, plan, cap
        self.at_stop, self.phase = False, hash(vid) % GPS_EVERY_S   # phase: rải GPS đều qua các giây
        self.riders, self.forgot = [], []   # mã vé đang trên xe; mã đã xuống mà quên quẹt (DB chốt khi chuyến completed)
        self.stop = None          # trạm đang dừng: {"id", "pending": [(sim_t đến hạn, code, "tap_in"|"tap_out")]}
        self.seg = None           # segment_id DB gần nhất biết được (edge nội bộ ':...' giữ nguyên đoạn cũ)


class BusFleet:
    def __init__(self, db, sink, gen, speed, topics, headway):
        self.db, self.sink, self.gen, self.topics = db, sink, gen, topics
        self.planner = planner_mod.TripPlanner(db, headway, speed)
        self.cap = self.planner.cap
        self.seg_id = dict(db.query("SELECT external_ref, segment_id FROM SEGMENT WHERE external_ref IS NOT NULL"))
        self.stop_id = dict(db.query("SELECT external_ref, stop_id FROM STOP WHERE external_ref IS NOT NULL"))
        self.buses = {}

    @property
    def exhausted(self):
        return self.planner.exhausted

    def adopt(self, sim_t, vids):
        """Vào nhịp thật: nhận các buýt đang chạy từ warm-up (chiếm bus/tài xế trước), rồi lên kế hoạch các chuyến sắp tới."""
        for vid in vids:
            self.depart(vid, time.time())
        self.planner.init_window(sim_t)
        self.planner.tick(sim_t, time.time())

    def depart(self, vid, now):
        p = self.planner.start(vid, now)
        if p is not None:
            self.buses[vid] = Bus(vid, p, self.cap[p.bus_id])
            self._gps(self.buses[vid], int(now * 1000))   # GPS ngay lúc xuất bến: BUS_STATE nhận chuyến mới trước lượt quẹt đầu tiên

    def arrive(self, vid, now, now_ms):
        b = self.buses.pop(vid, None)
        if b is not None:
            self._leave_stop(b, 0, now_ms)
            # khách quên quẹt xuống / còn trên xe (xe bị xóa giữa tuyến): DB chỉ mở khóa vé khi chuyến completed (sau COMPLETE_DELAY_S)
            self.gen.release(b.riders + b.forgot, hold_s=planner_mod.COMPLETE_DELAY_S + 30)
            self.planner.finish(b.plan, now)

    # ---- phát Kafka ----
    def _send(self, topic, b, payload):
        self.sink.send(self.topics[topic], str(b.plan.bus_id), dumps(payload))

    def _gps(self, b, now_ms):
        vid = b.vid
        lon, lat = libsumo.simulation.convertGeo(*libsumo.vehicle.getPosition(vid))
        speed = libsumo.vehicle.getSpeed(vid)
        seg = self.seg_id.get(libsumo.vehicle.getRoadID(vid))   # ':...' hoặc edge ngoài SEGMENT -> None -> giữ đoạn cũ
        b.seg = seg if seg is not None else b.seg
        stops = libsumo.vehicle.getStops(vid, 1)
        next_stop, eta = None, None
        if stops:
            next_stop = self.stop_id.get(stops[0].stoppingPlaceID)
            try:
                dist = libsumo.vehicle.getDrivingDistance(vid, stops[0].lane.rsplit("_", 1)[0], stops[0].endPos)
                eta = int(dist / max(speed, MIN_SPEED_MS)) if dist >= 0 else None
            except Exception:   # xe ở edge không nằm trên tuyến còn lại: không tính được quãng đường
                pass
        self._send("gps", b, {"bus_id": b.plan.bus_id, "trip_id": b.plan.trip_id, "segment_id": b.seg, "next_stop_id": next_stop,
                              "lat": round(lat, 6), "lon": round(lon, 6), "speed_kmh": round(speed * 3.6, 1),
                              "heading": int(round(libsumo.vehicle.getAngle(vid))) % 360, "eta_seconds": eta, "ts": now_ms})

    def _scan(self, b, code, stop_id, typ, now_ms):
        self._send("scan", b, {"code": code, "bus_id": b.plan.bus_id, "trip_id": b.plan.trip_id, "stop_id": stop_id,
                               "type": typ, "ts": now_ms})
        if typ == "tap_out":
            self.gen.release((code,))

    def _enter_stop(self, b, t):
        st = libsumo.vehicle.getStops(b.vid, 50)
        sid = self.stop_id.get(st[0].stoppingPlaceID) if st else None
        if not sid:
            return
        last = len(st) <= 1                                       # trạm cuối: xuống hết, không lên
        out = self.gen.alight(b.riders, last)
        b.forgot += [c for c, tap in out if not tap]
        ins = [] if last else self.gen.board(b.riders, b.cap, st[0].duration or DEFAULT_DWELL_S, b.plan.route_id)
        b.stop = {"id": sid, "pending": [(t + 1, c, "tap_out") for c, tap in out if tap]
                  + [(t + int(d) + 1, c, "tap_in") for d, c in ins]}

    def _leave_stop(self, b, t, now_ms):
        """Xe rời trạm: phát nốt lượt quẹt còn lại của trạm."""
        s, b.stop = b.stop, None
        if s is None:
            return
        for _, code, typ in s["pending"]:
            self._scan(b, code, s["id"], typ, now_ms)

    def step(self, t, now, now_ms):
        """Gọi mỗi giây mô phỏng sau simulationStep: kế hoạch chuyến, GPS, dừng/rời trạm, quẹt vé đến hạn."""
        if t % planner_mod.PLAN_EVERY_S == 0:
            self.planner.tick(t, now)
        for b in list(self.buses.values()):
            if (t + b.phase) % GPS_EVERY_S == 0:
                self._gps(b, now_ms)
            at = libsumo.vehicle.isAtBusStop(b.vid)
            if at and not b.at_stop:
                self._enter_stop(b, t)
            elif b.at_stop and not at:
                self._leave_stop(b, t, now_ms)
            b.at_stop = at
            while b.stop and b.stop["pending"] and b.stop["pending"][0][0] <= t:
                _, code, typ = b.stop["pending"].pop(0)
                self._scan(b, code, b.stop["id"], typ, now_ms)

    def reap_missing(self, now, now_ms):
        """Bus không còn trong SUMO mà chưa có sự kiện 'arrived' (bị xóa) -> đóng chuyến."""
        alive = set(libsumo.vehicle.getIDList())
        for vid in [v for v in self.buses if v not in alive]:
            self.arrive(vid, now, now_ms)

    def shutdown(self, now, now_ms):
        for vid in list(self.buses):
            self.arrive(vid, now, now_ms)
        try:
            self.planner.flush_later()
            self.planner.flush()
            self.planner.close_stale()   # đóng nốt chuyến chưa chạy; DB chết thì lần khởi động sau dọn
        except Exception as ex:
            print("shutdown_db_error", ex, flush=True)

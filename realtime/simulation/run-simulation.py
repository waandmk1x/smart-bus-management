"""Chạy SUMO (libsumo) theo nhịp thật, phát snapshot xe / GPS buýt / quẹt vé / số khách lên Kafka, quản lý TRIP trong DB.
Dùng: python run-simulation.py [--profile peak-am] [--scale 1.0] [--speed 1.0] [--warmup 900] [--duration 0] [--dry]
Mặc định đọc SIM_PROFILE/SIM_SCALE/SIM_SPEED/SIM_WARMUP_S từ môi trường (compose). --dry: không Kafka/DB (đo step time)."""
import argparse
import importlib
import os
import signal
import time
import libsumo
from libsumo import constants as tc

cfg = importlib.import_module("scenario-config")
TOPICS = {"snap": "traffic.vehicle.snapshot", "gps": "bus.gps", "scan": "bus.ticket.scan"}
SUB = [tc.VAR_ROAD_ID, tc.VAR_LANEPOSITION, tc.VAR_SPEED]
stop = False
MAX_LAG_S = 10.0
# Pacing dùng time.monotonic (không bị NTP kéo lùi); time.time chỉ dùng cho ts sự kiện.
# ts = giờ thật nên mật độ (đếm bản ghi / 10 s) chỉ đúng khi SIM_SPEED=1 và bước theo kịp thời gian thực.


def on_signal(*_):
    global stop
    stop = True


def snapshot_lines(res, cls, now_ms):
    """Mỗi xe 1 bản ghi / giây; bỏ edge nội bộ nút giao (id bắt đầu ':')."""
    for vid, r in res.items():
        edge = r[tc.VAR_ROAD_ID]
        if edge and edge[0] != ":":
            yield vid, ('{"v":"%s","e":"%s","p":%.1f,"s":%.1f,"c":"%s","ts":%d}'
                        % (vid, edge, r[tc.VAR_LANEPOSITION], r[tc.VAR_SPEED], cls.get(vid, "other"), now_ms))


class LoadGovernor:
    """Giảm scale 10% (>= 0,3) khi bước > 0,8 s hoặc số xe trong mạng > max_veh, liên tiếp 10 lần;
    nhẹ (bước < 0,4 s và xe < 80% max_veh) 60 bước thì tăng lại tới scale gốc. max_veh chặn mạng tích xe dần tới tắc cứng."""
    def __init__(self, base, max_veh):
        self.base, self.scale, self.max_veh, self.slow, self.fast = base, base, max_veh, 0, 0

    def update(self, cost, nveh):
        self.slow = self.slow + 1 if (cost > 0.8 or nveh > self.max_veh) else 0
        self.fast = self.fast + 1 if (cost < 0.4 and nveh < 0.8 * self.max_veh) else 0
        new = None
        if self.slow >= 10 and self.scale > 0.3:
            new, self.slow = max(0.3, self.scale * 0.9), 0
        elif self.fast >= 60 and self.scale < self.base:
            new, self.fast = min(self.base, self.scale * 1.1), 0
        if new and abs(new - self.scale) > 1e-9:
            print(f"scale {self.scale:.2f} -> {new:.2f} (bước {cost:.2f}s, xe {nveh})", flush=True)
            self.scale = new
            cfg.apply_scale(new)


def main():
    env = os.environ.get
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", default=env("SIM_PROFILE", "peak-am"))
    ap.add_argument("--scale", type=float, default=float(env("SIM_SCALE", "1.0")))
    ap.add_argument("--speed", type=float, default=float(env("SIM_SPEED", "1.0")))
    ap.add_argument("--warmup", type=int, default=int(env("SIM_WARMUP_S", "900")))
    ap.add_argument("--duration", type=int, default=0, help="giây mô phỏng sau warm-up, 0 = chạy mãi")
    ap.add_argument("--max-vehicles", type=int, default=int(env("SIM_MAX_VEHICLES", "2500")))
    ap.add_argument("--dry", action="store_true")
    a = ap.parse_args()
    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)

    sink = fleet = None
    if not a.dry:
        Db = importlib.import_module("sim-db").Db
        db = Db()
        importlib.import_module("seed-database").seed_all(db)   # idempotent
        sink = importlib.import_module("sim-kafka-producer").KafkaSink()
        tg = importlib.import_module("sim-ticket-generator")
        gen = tg.TicketGen(tg.load_pools(db), cfg.load_profile()["profiles"][a.profile]["ticket_lambda_per_stop"])
        headway = cfg.load_profile()["profiles"][a.profile]["bus_headway_s"]

    libsumo.start(cfg.sumo_args(a.profile, a.scale))
    if not a.dry:   # TripPlanner đọc độ dài lane nên phải tạo sau libsumo.start
        fleet = importlib.import_module("sim-bus-lifecycle").BusFleet(db, sink, gen, a.speed, TOPICS, headway)
    cfg.apply_scale(a.scale)
    cls, gov, tick = {}, LoadGovernor(a.scale, a.max_vehicles), 1.0 / a.speed
    print(f"start profile={a.profile} scale={a.scale} speed={a.speed} warmup={a.warmup}s dry={a.dry}", flush=True)
    sim_t = emitted = 0
    t0 = nxt = last_log = None
    steps_cost, sent_prev = [], {}
    try:
        while not stop:
            c0 = time.monotonic()
            libsumo.simulationStep()
            sim_t += 1
            warm = sim_t <= a.warmup
            for vid in libsumo.simulation.getDepartedIDList():
                libsumo.vehicle.subscribe(vid, SUB)
                typ = libsumo.vehicle.getTypeID(vid)
                cls[vid] = cfg.vehicle_class(typ)
                if typ == "busbus" and fleet:
                    fleet.planner.observe(vid, sim_t)
                    if not warm:
                        fleet.depart(vid, time.time())
            for vid in libsumo.simulation.getArrivedIDList():
                cls.pop(vid, None)
                if fleet:
                    fleet.arrive(vid, time.time(), int(time.time() * 1000))
            if sim_t == a.warmup and fleet:      # vào nhịp thật: nhận các buýt đang chạy từ warm-up
                fleet.adopt(sim_t, [v for v in libsumo.vehicle.getIDList() if cls.get(v) == "bus"])
            if warm:
                if sim_t % 300 == 0:
                    print(f"warm-up {sim_t}/{a.warmup}s xe={libsumo.vehicle.getIDCount()}", flush=True)
                continue
            now_ms = int(time.time() * 1000)
            nveh = 0
            if sink:
                res = libsumo.vehicle.getAllSubscriptionResults()
                for vid, line in snapshot_lines(res, cls, now_ms):
                    sink.send(TOPICS["snap"], vid, line)
                    nveh += 1
                fleet.step(sim_t, now_ms / 1000, now_ms)
                if sim_t % 60 == 0:
                    fleet.reap_missing(now_ms / 1000, now_ms)
                sink.poll()
            cost = time.monotonic() - c0
            gov.update(cost, libsumo.vehicle.getIDCount())
            steps_cost.append(cost)
            emitted += 1
            if t0 is None:
                t0 = nxt = last_log = time.monotonic()
            nxt += tick
            lag = time.monotonic() - nxt
            if lag > MAX_LAG_S:   # host/VM bị đóng băng: bỏ nợ thời gian thay vì phát dồn (ts thật sẽ lệch so với giờ mô phỏng)
                print(f"lag_resync lag_s={lag:.1f} -> 0", flush=True)
                nxt, lag = time.monotonic(), 0.0
            if emitted % 10 == 0:
                sent = dict(sink.sent) if sink else {}
                rate = {k: (sent[k] - sent_prev.get(k, 0)) / max(time.monotonic() - last_log, 1e-6) for k in sent}
                print(f"t={sim_t - a.warmup}s xe={libsumo.vehicle.getIDCount()} snapshot={nveh} bước={1000 * sum(steps_cost) / len(steps_cost):.0f}ms "
                      f"(max {1000 * max(steps_cost):.0f}) lag_s={max(lag, 0):.2f} scale={gov.scale:.2f} "
                      f"msg/s={ {k.split('.')[-1]: round(v) for k, v in rate.items()} } "
                      f"bus={len(fleet.buses) if fleet else 0} hết_xe={fleet.exhausted if fleet else 0}", flush=True)
                steps_cost, sent_prev, last_log = [], sent, time.monotonic()
            if lag < 0:
                time.sleep(min(-lag, 1.0))   # chặn ngủ quá 1 s khi đồng hồ nhảy
            if a.duration and emitted >= a.duration:
                break
            # Kịch bản chỉ sinh xe đến --end (24 h mô phỏng). Hết xe thì thoát; restart: unless-stopped của compose
            # dựng lại vòng mới (warm-up, close_stale dọn chuyến dở) thay vì chạy mãi trên mạng đường trống.
            if sim_t % 60 == 0 and libsumo.simulation.getMinExpectedNumber() == 0:
                print(f"hết kịch bản sau {sim_t}s mô phỏng: thoát để chạy vòng mới", flush=True)
                break
    finally:
        libsumo.close()
        if fleet:
            fleet.shutdown(time.time(), int(time.time() * 1000))
        if sink:
            left = sink.flush()
            print(f"flush xong, còn {left} tin chưa gửi, lỗi giao {sink.errors}, đã gửi {dict(sink.sent)}", flush=True)


if __name__ == "__main__":
    main()

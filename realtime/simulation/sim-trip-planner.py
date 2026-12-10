"""Lập kế hoạch + theo dõi chuyến (TRIP) cho xe buýt SUMO.
- Tạo TRIP TRƯỚC giờ xuất bến PLAN_AHEAD_S giây (status 'active', actual_* NULL) để event dự báo kịp sinh CROWD_FORECAST.
- Xe SUMO xuất bến -> ghi actual_dep_time; hết tuyến -> actual_arr_time + 'completed' sau COMPLETE_DELAY_S giây (chờ các lượt tap_out
  cuối đi qua Kafka/Spark vào DB trước, rồi trigger trg_trip_completed_reset_bus chốt vé quên quẹt xuống). Chưa chạy mà hủy -> 'inactive'.
- Không bus/tài xế nào chạy 2 chuyến cùng lúc: gán theo cửa sổ thời gian dự kiến, nếu lúc xuất bến bus/tài xế vẫn bận (chuyến trước
  chạy quá giờ) thì đổi sang người rảnh. UPDATE lỗi vì DB chết -> xếp hàng (đúng thứ tự) rồi đồng bộ lại khi DB sống."""
import collections
import importlib
import json
import os
import xml.etree.ElementTree as ET
from datetime import datetime
import libsumo
import pymysql

cfg = importlib.import_module("scenario-config")
PLAN_AHEAD_S, PLAN_EVERY_S, SLACK_S, ORPHAN_S = 1800, 10, 120, 900   # cửa sổ lên kế hoạch, nhịp, đệm sau chuyến, quá hạn không xuất bến
ETA_SLACK, DWELL_S, MAX_PENDING, COMPLETE_DELAY_S = 1.3, 20.0, 5000, 30
POOL_BUS = "SELECT bus_id, seating_capacity+standing_capacity FROM BUS WHERE validator_id LIKE 'SIM-VAL-%' AND status='active' ORDER BY bus_id"
POOL_DRIVER = "SELECT driver_id FROM DRIVER WHERE license_number LIKE 'SIM-%' AND status='active' ORDER BY driver_id"
# Xe xuất bến là xe trống: đặt lại số khách để lượt quẹt bị mất (VD dựng lại container Spark, đọc từ offset mới nhất) không cộng
# dồn sang chuyến mới. Hết chuyến thì trigger của DB tự đưa về 0 khi chuyến chuyển 'completed'.
RESET_PAX = "UPDATE BUS_STATE SET passenger_count = 0 WHERE bus_id = %s"
COMPLETE = "UPDATE TRIP SET status='completed', actual_arr_time=%s WHERE trip_id=%s AND status='active'"


def fmt(ts):
    return datetime.fromtimestamp(int(ts)).strftime("%Y-%m-%d %H:%M:%S")   # cắt về giây, giờ địa phương (+07:00)


class Plan:
    def __init__(self, trip_id, route_id, bus_id, driver_id, dep_ts, arr_ts):
        self.trip_id, self.route_id, self.bus_id, self.driver_id = trip_id, route_id, bus_id, driver_id
        self.dep_ts, self.arr_ts = dep_ts, arr_ts


class TripPlanner:
    def __init__(self, db, headway, speed):
        self.db, self.speed = db, speed
        self.cap = dict(db.query(POOL_BUS))
        self.bus_free = {b: 0.0 for b in self.cap}                     # bus_id -> epoch hết cửa sổ đã đặt
        self.drv_free = {d: 0.0 for (d,) in db.query(POOL_DRIVER)}
        self.run_bus, self.run_drv = set(), set()
        self.route_id = {n[len("Tuyến "):]: i for n, i in db.query("SELECT route_name, route_id FROM ROUTE WHERE route_name LIKE 'Tuyến %'")}
        self.plans, self.pending, self.next_n, self.exhausted, self.base = {}, collections.deque(), None, 0, {}
        self.later = collections.deque()   # (epoch đến hạn, sql, args): chuyến chờ chuyển 'completed'
        self.flows = self._load_flows(headway)
        self.close_stale()

    def _load_flows(self, headway):
        ff = json.load(open(os.path.join(cfg.SCEN, "freeflow.json")))
        root = ET.parse(os.path.join(cfg.SCEN, f"bus-flows-{headway}.rou.xml")).getroot()
        routes = {r.get("id"): r for r in root.iter("route")}
        out = []
        for fl in root.iter("flow"):
            r = routes[fl.get("route")]
            free = sum(libsumo.lane.getLength(e + "_0") / max(ff.get(e, 30) / 3.6, 2.0) for e in r.get("edges").split())
            est = max(60, int((free * ETA_SLACK + len(r.findall("stop")) * DWELL_S) / self.speed))
            out.append({"id": fl.get("id"), "begin": float(fl.get("begin")), "period": float(fl.get("period")),
                        "route_id": self.route_id.get(fl.get("line").rsplit(":", 1)[0]), "est": est})
        return [f for f in out if f["route_id"]]

    def close_stale(self):
        """Khởi động/thoát: đóng chuyến dở hoặc chưa chạy của pool mô phỏng (đã chạy -> completed, trigger chốt vé còn
        in_transit; chưa chạy -> hủy inactive)."""
        self.db.execute("UPDATE TRIP SET status=IF(actual_dep_time IS NULL, 'inactive', 'completed'), "
                        "actual_arr_time=IF(actual_dep_time IS NULL, NULL, NOW()) "
                        "WHERE status='active' AND actual_arr_time IS NULL AND "
                        "bus_id IN (SELECT bus_id FROM BUS WHERE validator_id LIKE 'SIM-VAL-%')")

    # ---- hàng đợi UPDATE chịu lỗi DB (giữ thứ tự để DB không bao giờ thấy 2 chuyến chồng nhau của 1 bus) ----
    def _do(self, sql, args):
        self.pending.append((sql, args))
        while len(self.pending) > MAX_PENDING:
            self.pending.popleft()
        self.flush()

    def flush_later(self):
        """Thoát: chuyển ngay các chuyến đang chờ sang completed (không chờ đủ COMPLETE_DELAY_S)."""
        while self.later:
            self._do(*self.later.popleft()[1:])

    def flush(self):
        while self.pending:
            try:
                self.db.execute(*self.pending[0])
            except (pymysql.err.OperationalError, pymysql.err.InterfaceError, OSError):
                return                              # DB chết/ngắt mạch: giữ hàng đợi, thử lại tick sau
            except Exception as ex:                  # lỗi SQL thật: bỏ thao tác này để khỏi kẹt hàng đợi
                print("trip_sql_error", ex, flush=True)
            self.pending.popleft()

    @staticmethod
    def _pick(free, running, t):
        ok = [(f, k) for k, f in free.items() if f <= t and k not in running]
        return min(ok)[1] if ok else None             # người rảnh lâu nhất -> chia đều

    # ---- lập kế hoạch ----
    def observe(self, vid, sim_t):
        """Ghi giờ xuất bến thật (giây mô phỏng) của xe buýt trong warm-up: SUMO đổi pha xuất bến khi SIM_SCALE != 1 nên không suy từ
        begin + n x period được; mốc quan sát cuối cùng của mỗi flow là gốc để dự đoán các chuyến sau (cách nhau đúng 1 period)."""
        if self.next_n is None:
            fid, n = vid.rsplit(".", 1)
            self.base[fid] = (int(n), sim_t)

    def dep_sim(self, f, n):
        n0, t0 = self.base.get(f["id"], (-1, f["begin"] - f["period"]))
        return t0 + (n - n0) * f["period"]

    def init_window(self, sim_t):
        """Gọi 1 lần khi vào nhịp thật: chỉ số xe kế tiếp của từng flow (xe đã xuất bến trước đó không lên kế hoạch)."""
        self.next_n = {}
        for f in self.flows:
            n = self.base.get(f["id"], (-1, 0))[0] + 1
            while self.dep_sim(f, n) <= sim_t:
                n += 1
            self.next_n[f["id"]] = n

    def tick(self, sim_t, now):
        while self.later and self.later[0][0] <= now:
            self._do(*self.later.popleft()[1:])
        self.flush()
        if self.next_n is None:
            self.init_window(sim_t)
        for vid, p in list(self.plans.items()):     # kế hoạch quá hạn mà xe không xuất bến (SUMO bỏ vì kẹt) -> hủy
            if now > p.dep_ts + ORPHAN_S:
                del self.plans[vid]
                self._do("UPDATE TRIP SET status='inactive' WHERE trip_id=%s AND actual_dep_time IS NULL", (p.trip_id,))
        new = []
        for f in self.flows:
            n = self.next_n[f["id"]]
            while self.dep_sim(f, n) - sim_t <= PLAN_AHEAD_S * self.speed:
                new.append((now + (self.dep_sim(f, n) - sim_t) / self.speed, f"{f['id']}.{n}", f, n))
                n += 1
            self.next_n[f["id"]] = n
        for dep, vid, f, n in sorted(new, key=lambda x: x[0]):
            if vid in self.plans:   # đã lên kế hoạch (chỉ số bị lùi vì 1 chuyến sớm hơn lỗi): không tạo TRIP trùng
                continue
            # lỗi (DB chết, hết xe/tài xế) mà chưa tới giờ xuất bến: lùi chỉ số để tick sau thử lại; quá giờ thì start() tạo chuyến lúc xe chạy
            if self._create(f, dep, vid) is None and dep > now:
                self.next_n[f["id"]] = min(self.next_n[f["id"]], n)

    def _create(self, f, dep, vid, started=False):
        """started=True: xe đã xuất bến (chuyến tạo muộn) nên chỉ chọn bus/tài xế không đang chạy."""
        run_b, run_d = (self.run_bus, self.run_drv) if started else ((), ())
        bus, drv = self._pick(self.bus_free, run_b, dep), self._pick(self.drv_free, run_d, dep)
        if bus is None or drv is None:
            self.exhausted += 1
            return None
        arr = dep + f["est"]
        try:
            tid = self.db.execute("INSERT INTO TRIP (route_id,bus_id,driver_id,sched_dep_time,sched_arr_time,actual_dep_time,status) "
                                  "VALUES (%s,%s,%s,%s,%s,%s,'active')", (f["route_id"], bus, drv, fmt(dep), fmt(arr), fmt(dep) if started else None))
        except Exception as ex:
            print("plan_db_error", vid, ex, flush=True)
            return None
        self.bus_free[bus] = self.drv_free[drv] = arr + SLACK_S
        p = self.plans[vid] = Plan(tid, f["route_id"], bus, drv, dep, arr)
        return p

    # ---- vòng đời ----
    def start(self, vid, now):
        """Xe SUMO xuất bến. Trả Plan (đã gán bus/tài xế rảnh) hoặc None nếu không còn xe/tài xế rảnh hay DB chết."""
        p = self.plans.pop(vid, None)
        if p is None:                               # xe đang chạy từ warm-up / kế hoạch bị lỡ: tạo chuyến ngay
            f = next((f for f in self.flows if vid.startswith(f["id"] + ".")), None)
            if f is None:
                return None
            p = self._create(f, now, vid, started=True)
            self.plans.pop(vid, None)
            if p is None:
                return None
        elif p.bus_id in self.run_bus or p.driver_id in self.run_drv:   # đổi sang bus/tài xế rảnh
            bus = p.bus_id if p.bus_id not in self.run_bus else self._pick(self.bus_free, self.run_bus, now)
            drv = p.driver_id if p.driver_id not in self.run_drv else self._pick(self.drv_free, self.run_drv, now)
            if bus is None or drv is None:
                self.exhausted += 1
                self._do("UPDATE TRIP SET status='inactive' WHERE trip_id=%s", (p.trip_id,))
                return None
            p.bus_id, p.driver_id = bus, drv
            self.bus_free[bus] = max(self.bus_free[bus], p.arr_ts + SLACK_S)
            self.drv_free[drv] = max(self.drv_free[drv], p.arr_ts + SLACK_S)
        self.run_bus.add(p.bus_id)
        self.run_drv.add(p.driver_id)
        self._do("UPDATE TRIP SET bus_id=%s, driver_id=%s, actual_dep_time=%s WHERE trip_id=%s AND actual_arr_time IS NULL",
                 (p.bus_id, p.driver_id, fmt(now), p.trip_id))
        self._do(RESET_PAX, (p.bus_id,))
        return p

    def finish(self, p, now):
        self.run_bus.discard(p.bus_id)
        self.run_drv.discard(p.driver_id)
        self.later.append((now + COMPLETE_DELAY_S, COMPLETE, (fmt(now), p.trip_id)))

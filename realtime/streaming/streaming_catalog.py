"""Cache dữ liệu tham chiếu từ DB (đoạn đường, xe, tuyến, trạm), làm mới định kỳ và khi gặp id lạ."""
import threading
import time

from streaming_db import conn


class Catalog:
    def __init__(self, ttl=30, min_gap=10):
        self.ttl, self.min_gap = ttl, min_gap
        self.t = 0.0
        self.lock = threading.Lock()
        self.seg, self.buses, self.routes, self.stops = {}, frozenset(), frozenset(), frozenset()

    def _refresh(self, max_age):
        with self.lock:
            if time.time() - self.t < max_age:
                return
            cur = conn().cursor()
            cur.execute("SELECT edge_id, segment_id, length_m/1000, lanes, free_flow_kmh FROM road_segment")
            self.seg = {e: (int(i), float(L), int(n), float(f) if f is not None else None)
                        for e, i, L, n, f in cur.fetchall()}
            cur.execute("SELECT bus_id FROM bus")
            self.buses = frozenset(r[0] for r in cur.fetchall())
            cur.execute("SELECT route_id FROM route")
            self.routes = frozenset(r[0] for r in cur.fetchall())
            cur.execute("SELECT stop_id FROM bus_stop")
            self.stops = frozenset(r[0] for r in cur.fetchall())
            self.t = time.time()

    def get(self, missing):
        """Làm mới theo ttl; nếu `missing()` còn id lạ thì làm mới sớm (cách nhau >= min_gap giây)."""
        self._refresh(self.ttl)
        if missing():
            self._refresh(self.min_gap)
        return self

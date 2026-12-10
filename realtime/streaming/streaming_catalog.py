"""Cache danh mục đoạn đường từ DB (SEGMENT JOIN ROAD), làm mới định kỳ và khi gặp edge SUMO lạ."""
import threading
import time

from streaming_db import conn
from streaming_los import DEFAULT_SPEED_LIMIT


class Catalog:
    def __init__(self, ttl=30, min_gap=10):
        self.ttl, self.min_gap = ttl, min_gap
        self.t = 0.0
        self.lock = threading.Lock()
        self.seg = {}  # external_ref (edge SUMO) -> (segment_id, length_m, speed_limit km/h, lanes_count)

    def _refresh(self, max_age):
        with self.lock:
            if time.time() - self.t < max_age:
                return
            cur = conn().cursor()
            cur.execute("SELECT s.external_ref, s.segment_id, s.length_m, r.speed_limit, r.lanes_count "
                        "FROM SEGMENT s JOIN ROAD r ON r.road_id = s.road_id WHERE s.external_ref IS NOT NULL")
            self.seg = {e: (int(i), float(L), float(v or DEFAULT_SPEED_LIMIT), n)
                        for e, i, L, v, n in cur.fetchall()}
            self.t = time.time()

    def get(self, missing):
        """Làm mới theo ttl; nếu `missing()` còn edge lạ thì làm mới sớm (cách nhau >= min_gap giây)."""
        self._refresh(self.ttl)
        if missing():
            self._refresh(self.min_gap)

"""Trạng thái giao thông trên driver: gộp thùng 2 s do Spark tính từng micro-batch thành
cửa sổ trượt 10 s (live) và cửa sổ 1 phút (stats). Spark không giữ state (không state store -> nhẹ CPU/IO).
ponytail: state mất khi restart job (phút đang chạy bị ghi thiếu; cửa sổ 10 s hồi lại sau 10 s)."""
BIN_MS = 2000
MIN_MS = 60000
# Chỉ chốt thùng khi dữ liệu cuối của nó vừa tới (end <= ts mới nhất + dung sai): thiếu tối đa ~1 s của thùng cuối.
COMPLETE_SLACK_MS = 1000
CLASSES = ("moto", "car", "truck", "bus")


class TrafficState:
    def __init__(self):
        self.bins = {}     # edge -> {bin_ms: [n, tổng tốc độ m/s, last_ts]}
        self.mins = {}     # (edge, minute_ms) -> [n, tổng tốc độ, {lớp xe: set id xe}]
        self.touched = set()
        self.max_ts = 0

    def add_bins(self, rows):
        """rows: (edge, bin_ms, n, sum_speed_ms, last_ts) tăng thêm của micro-batch này."""
        for e, b, n, s, last in rows:
            x = self.bins.setdefault(e, {}).setdefault(b, [0, 0.0, 0])
            x[0] += n
            x[1] += s or 0.0
            x[2] = max(x[2], last)
            key = (e, b // MIN_MS * MIN_MS)
            m = self.mins.setdefault(key, [0, 0.0, {}])
            m[0] += n
            m[1] += s or 0.0
            self.touched.add(key)
            self.max_ts = max(self.max_ts, last)

    def add_ids(self, rows):
        """rows: (edge, minute_ms, lớp, id xe) đã khử trùng trong micro-batch."""
        for e, minute, c, v in rows:
            self.mins.setdefault((e, minute), [0, 0.0, {}])[2].setdefault(c, set()).add(v)
            self.touched.add((e, minute))

    def live(self, window_s=10):
        """[(edge, window_start_ms, n, avg_speed_ms, last_ts)] cho mọi đoạn còn xe trong cửa sổ; đồng thời dọn thùng cũ."""
        end = (self.max_ts + COMPLETE_SLACK_MS) // BIN_MS * BIN_MS
        start = end - window_s * 1000
        out = []
        for e in list(self.bins):
            bins = self.bins[e] = {b: v for b, v in self.bins[e].items() if b >= start}
            if not bins:
                del self.bins[e]
                continue
            used = [v for b, v in bins.items() if b < end]
            n = sum(v[0] for v in used)
            if n:
                out.append((e, start, n, sum(v[1] for v in used) / n, max(v[2] for v in used)))
        return out

    def stats(self):
        """[(edge, minute_ms, n, avg_speed_ms, n_moto, n_car, n_truck, n_bus)] của các khóa vừa đổi; dọn phút cũ."""
        out = []
        for key in self.touched:
            n, s, sets = self.mins[key]
            if n:
                out.append((key[0], key[1], n, s / n) + tuple(len(sets.get(c, ())) for c in CLASSES))
        self.touched = set()
        old = self.max_ts - 2 * MIN_MS
        self.mins = {k: v for k, v in self.mins.items() if k[1] >= old}
        return out

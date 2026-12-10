"""Trạng thái giao thông trên driver: gộp thùng 2 s do Spark tính từng micro-batch thành cửa sổ trượt 10 s.
Spark không giữ state (không state store -> nhẹ CPU/IO).
ponytail: state mất khi restart job (cửa sổ 10 s hồi lại sau 10 s)."""
import time

BIN_MS = 2000
# Chỉ chốt thùng khi dữ liệu cuối của nó vừa tới (end <= ts mới nhất + dung sai): thiếu tối đa ~1 s của thùng cuối.
COMPLETE_SLACK_MS = 1000


class TrafficState:
    def __init__(self):
        self.bins = {}     # edge -> {bin_ms: [n bản ghi, tổng tốc độ m/s, last_ts, n bản ghi lớp bus]}
        self.max_ts = 0

    def add_bins(self, rows):
        """rows: (edge, bin_ms, n, sum_speed_ms, last_ts, n_bus) tăng thêm của micro-batch này."""
        now_ms = int(time.time() * 1000)
        for e, b, n, s, last, nb in rows:
            x = self.bins.setdefault(e, {}).setdefault(b, [0, 0.0, 0, 0])
            x[0] += n
            x[1] += s or 0.0
            x[2] = max(x[2], last)
            x[3] += nb or 0
            self.max_ts = max(self.max_ts, min(last, now_ms))   # kẹp: ts tương lai không đẩy cửa sổ đi trước giờ thật

    def live(self, window_s=10):
        """[(edge, n, avg_speed_ms, last_ts, n_bus)] cho mọi đoạn còn xe trong cửa sổ; đồng thời dọn thùng cũ."""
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
                out.append((e, n, sum(v[1] for v in used) / n, max(v[2] for v in used), sum(v[3] for v in used)))
        return out

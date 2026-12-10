"""Sinh khách lên/xuống và lượt quẹt vé GIẢ LẬP khi xe buýt dừng trạm (hành khách là dữ liệu sinh, không phải dữ liệu thật).
Lên xe: số lượt quẹt tap_in k ~ Poisson(lambda theo hồ sơ), chặn theo chỗ trống. Mã vé lấy từ TICKET đã seed (seed-fleet-tickets.py):
đa số vé tháng liên tuyến, vé tháng theo đúng tuyến, một ít vé lượt (dùng 1 lần), vé hết hạn / inactive / hết lượt / sai tuyến
và 2% mã ngẫu nhiên không tồn tại. Chỉ mã hợp lệ mới thành khách trên xe; mã sai bị máy quẹt từ chối nên khách không lên.
Xuống xe: ~25% khách mỗi trạm (trạm cuối xuống hết) quẹt tap_out; FORGET_P khách quên quẹt, DB tự chốt khi chuyến completed.
Mã vé đang trên xe được giữ chỗ (riding) để 1 vé không lên 2 xe cùng lúc."""
import collections
import math
import random
import secrets
import time

# tiền tố mã vé: TM tháng liên tuyến, TR tháng theo tuyến (đúng tuyến), TW = TR của tuyến khác (sai tuyến),
# TL lượt chưa dùng, TE hết hạn, TI inactive, TN hết lượt. Phần còn lại (0.02) = mã ngẫu nhiên.
KINDS = (("TM", 0.850), ("TR", 0.050), ("TL", 0.040), ("TE", 0.010), ("TI", 0.010), ("TN", 0.010), ("TW", 0.010))
BOARDING = {"TM", "TR", "TL"}   # loại mã quẹt lên hợp lệ
ALIGHT_P, FORGET_P = 0.25, 0.03


def load_pools(db):
    """{tiền tố: [mã vé]}, riêng TR là {route_id: [mã]}; vé lượt chỉ lấy vé chưa dùng (restart không phát lại vé đã trừ lượt)."""
    where = {"TL": " AND rides_used=0 AND status='active'"}
    pools = {k: [c for (c,) in db.query("SELECT ticket_code FROM TICKET WHERE ticket_code LIKE %s" + where.get(k, ""), (k + "%",))]
             for k in ("TM", "TL", "TE", "TI", "TN")}
    pools["TR"] = {}
    for code, route in db.query("SELECT ticket_code, route_id FROM TICKET WHERE ticket_code LIKE 'TR%' AND route_id IS NOT NULL"):
        pools["TR"].setdefault(route, []).append(code)
    return pools


def poisson(lam, rnd):
    """Knuth; lam nhỏ (<20) nên đủ nhanh."""
    limit, k, p = math.exp(-lam), 0, 1.0
    while True:
        p *= rnd.random()
        if p <= limit:
            return k
        k += 1


class TicketGen:
    def __init__(self, pools, lam, seed=7):
        self.pools, self.lam, self.rnd = pools, lam, random.Random(seed)
        self.pools["TL"] = self.rnd.sample(pools["TL"], len(pools["TL"]))   # trộn; mỗi vé lượt chỉ phát 1 lần
        self.riding = set()
        self.cooling = collections.deque()   # (monotonic đến hạn, [mã]): mã chờ DB mở khóa rồi mới trả về pool

    def _free(self, codes):
        """Mã ngẫu nhiên chưa ở trên xe nào (thử vài lần; pool lớn hơn nhiều số khách nên gần như luôn trúng)."""
        for _ in range(8):
            c = self.rnd.choice(codes)
            if c not in self.riding:
                return c
        return None

    def code(self, route_id):
        """(mã, có lên xe không)."""
        r, acc = self.rnd.random(), 0.0
        for kind, w in KINDS:
            acc += w
            if r >= acc:
                continue
            tr = self.pools["TR"]
            if kind == "TL":
                c = self.pools["TL"].pop() if self.pools["TL"] else None
            elif kind == "TR":
                c = self._free(tr[route_id]) if tr.get(route_id) else None
            elif kind == "TW":
                other = [k for k in tr if k != route_id]
                c = self._free(tr[self.rnd.choice(other)]) if other else None   # vé đang trên xe khác sẽ ra ALREADY_IN_TRANSIT
            else:
                c = self._free(self.pools[kind]) if self.pools.get(kind) else None
            if c is None:   # pool rỗng / đang bận hết: quay về vé tháng liên tuyến
                kind, c = "TM", self._free(self.pools["TM"])
            return (c, kind in BOARDING) if c else (secrets.token_hex(16), False)
        return secrets.token_hex(16), False   # mã sai hoàn toàn

    def alight(self, riders, last_stop):
        """Khách xuống: [(mã, có quẹt tap_out không)]; ~25% mỗi trạm, trạm cuối xuống hết. Xóa khỏi riders."""
        out = riders[:] if last_stop else [c for c in riders if self.rnd.random() < ALIGHT_P]
        gone = set(out)
        riders[:] = [c for c in riders if c not in gone]
        return [(c, self.rnd.random() >= FORGET_P) for c in out]

    def _expire(self):
        while self.cooling and self.cooling[0][0] <= time.monotonic():
            self.riding.difference_update(self.cooling.popleft()[1])

    def board(self, riders, capacity, dwell_s, route_id):
        """Lượt quẹt tap_in tại trạm: [(giây_trễ_kể_từ_lúc_dừng, mã)] đã sắp xếp. Số khách lên <= chỗ trống; mã hợp lệ
        được thêm vào riders và giữ chỗ, mã bị từ chối vẫn phát lượt quẹt nhưng khách không lên."""
        self._expire()
        out, room = [], max(capacity - len(riders), 0)
        for _ in range(poisson(self.lam, self.rnd)):
            if room == 0:
                break
            c, ok = self.code(route_id)
            if ok:
                riders.append(c)
                self.riding.add(c)
                room -= 1
            out.append((self.rnd.uniform(1, max(dwell_s - 1, 2)), c))
        return sorted(out)

    def release(self, codes, hold_s=0):
        """Trả mã về pool khi khách đã quẹt xuống (hold_s=0: topic quẹt vé 1 partition nên tap_out luôn vào DB trước
        lượt tap_in sau đó). Mã quên quẹt xuống chỉ được DB mở khóa khi chuyến completed nên giữ thêm hold_s giây."""
        if hold_s:
            self.cooling.append((time.monotonic() + hold_s, list(codes)))
        else:
            self.riding.difference_update(codes)


if __name__ == "__main__":  # tự kiểm tra
    pools = {"TM": ["TM%d" % i for i in range(400)], "TL": ["TL%d" % i for i in range(500)], "TE": ["TE1"], "TI": ["TI1"],
             "TN": ["TN1"], "TR": {1: ["TR1-%d" % i for i in range(30)], 2: ["TR2-%d" % i for i in range(30)]}}
    g = TicketGen(pools, 3.0)
    riders, tot, kinds, forgot = [], 0, {}, 0
    for _ in range(2000):
        out = g.alight(riders, False)
        forgot += sum(1 for _, tap in out if not tap)
        g.release(c for c, _ in out)
        sc = g.board(riders, 60, 20, 1)
        tot += len(sc)
        for _, c in sc:
            k = c[:3] if c.startswith("TR") else c[:2] if c[0] == "T" else "rand"
            kinds[k] = kinds.get(k, 0) + 1
        assert 0 <= len(riders) <= 60 and len(set(riders)) == len(riders) and set(riders) == g.riding
        assert all(1 <= t <= 19 for t, _ in sc)
    assert [c for c, _ in g.alight(["a", "b"], True)] == ["a", "b"]
    assert 2.5 < tot / 2000 < 3.6, tot / 2000
    assert kinds["TM"] / tot > 0.8 and kinds["TR1"] > 0 and kinds["TR2"] > 0 and 0.01 < kinds["rand"] / tot < 0.04, kinds
    assert 0 < forgot, forgot
    g.release(["TM1"], hold_s=0.05)
    g.riding.add("TM1")
    g._expire()
    assert "TM1" in g.riding
    time.sleep(0.06)
    g._expire()
    assert "TM1" not in g.riding
    print("ticket-generator OK, TB", round(tot / 2000, 2), "lượt/lần dừng", kinds, "quên quẹt", forgot)

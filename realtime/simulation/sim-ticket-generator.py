"""Sinh lượt quẹt vé GIẢ LẬP khi xe buýt dừng trạm (hành khách là dữ liệu sinh, không phải dữ liệu thật).
k ~ Poisson(lambda theo hồ sơ), chặn theo sức chứa; một phần xuống xe trước; 2% mã sai; 1% quẹt đúp trong 10 s."""
import math
import random
import secrets


def poisson(lam, rnd):
    """Knuth; lam nhỏ (<20) nên đủ nhanh."""
    limit, k, p = math.exp(-lam), 0, 1.0
    while True:
        p *= rnd.random()
        if p <= limit:
            return k
        k += 1


class TicketGen:
    def __init__(self, good_codes, bad_codes, lam, seed=7):
        self.good, self.bad, self.lam = good_codes, bad_codes, lam
        self.rnd = random.Random(seed)

    def code(self):
        r = self.rnd.random()
        if r < 0.01 and self.bad:                 # vé chưa trả tiền / đã hủy
            return self.rnd.choice(self.bad)
        if r < 0.02:                              # mã sai hoàn toàn
            return secrets.token_hex(16)
        return self.rnd.choice(self.good)

    def at_stop(self, onboard, capacity, dwell_s):
        """Trả (onboard mới, [(giây_trễ_kể_từ_lúc_dừng, code)]). Quẹt đúp = cùng mã lặp lại sau 1-9 s."""
        onboard -= sum(1 for _ in range(onboard) if self.rnd.random() < 0.25)   # ~25% xuống trước
        k = min(poisson(self.lam, self.rnd), max(capacity - onboard, 0))
        scans = []
        for _ in range(k):
            code, t = self.code(), self.rnd.uniform(1, max(dwell_s - 1, 2))
            scans.append((t, code))
            if self.rnd.random() < 0.01:
                scans.append((t + self.rnd.uniform(1, 9), code))
        return onboard + k, sorted(scans)


if __name__ == "__main__":  # tự kiểm tra
    g = TicketGen(["a" * 32], ["b" * 32], 3.0)
    tot, ob = 0, 0
    for _ in range(2000):
        ob, sc = g.at_stop(ob, 60, 20)
        tot += len(sc)
        assert 0 <= ob <= 60 and all(1 <= t <= 29 for t, _ in sc)
    assert 2.5 < tot / 2000 < 3.6, tot / 2000
    print("ticket-generator OK, TB", tot / 2000, "lượt/lần dừng")

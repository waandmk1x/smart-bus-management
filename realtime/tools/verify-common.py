"""Phần dùng chung của công cụ nghiệm thu: bảng kết quả, ghi kết quả, phân vị, truy vấn."""
MAIN_STREETS = ("Đường Xuân Thủy", "Đường Cầu Giấy")
FRESH_S = 30  # đoạn có measured_at cũ hơn mức này coi như không còn dữ liệu (giống dashboard)
RUNNING = "t.status = 'active' AND t.actual_dep_time IS NOT NULL AND t.actual_arr_time IS NULL"
TOPICS = ("traffic.vehicle.snapshot", "bus.gps", "bus.ticket.scan")
results = []  # (tiêu chí, giá trị đo, ngưỡng, PASS/FAIL/SKIP)


def record(name, value, target, ok):
    status = "SKIP" if ok is None else ("PASS" if ok else "FAIL")
    results.append((name, value, target, status))


def p(values, q):
    """Phân vị q (0..100) của danh sách số; None nếu rỗng."""
    if not values:
        return None
    values = sorted(values)
    return values[min(len(values) - 1, int(round(q / 100 * (len(values) - 1))))]


def query(db, sql, args=()):
    with db.cursor() as cur:
        cur.execute(sql, args)
        return cur.fetchall()

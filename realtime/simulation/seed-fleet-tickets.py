"""Seed đội xe, tài xế, hành khách và vé giả lập (DỮ LIỆU SINH, không phải dữ liệu thật). Idempotent: khóa theo biển số,
số bằng lái, username, mã vé (INSERT IGNORE / ON DUPLICATE) nên chạy lại không nhân đôi.
Nhận diện dữ liệu của mô phỏng: bus.validator_id 'SIM-VAL-xxxx', driver.license_number 'SIM-xxxx', mã vé tiền tố TM/TR/TL/TE/TI/TN."""
import random
import secrets
from datetime import datetime, timedelta

# N_MONTHLY lớn hơn nhiều số khách đồng thời (~150 xe x ~12 khách) để bộ sinh vé luôn có vé tháng chưa ở trên xe nào
N_BUS, N_DRIVER, N_PAX, N_MONTHLY, N_SINGLE, N_BAD, N_PER_ROUTE = 250, 250, 200, 6000, 3000, 40, 30
HO = ["Nguyễn", "Trần", "Lê", "Phạm", "Hoàng", "Vũ", "Đặng", "Bùi", "Đỗ", "Ngô"]
DEM = ["Văn", "Thị", "Minh", "Quang", "Thu", "Hữu", "Ngọc", "Đức"]
TEN = ["An", "Bình", "Cường", "Dũng", "Hà", "Hùng", "Lan", "Linh", "Nam", "Phương", "Sơn", "Tuấn", "Yến"]
# Mã vé: TM tháng liên tuyến (route_id NULL), TR tháng theo tuyến (route_id = 1 tuyến mô phỏng), TL lượt chưa dùng,
# TE hết hạn, TI inactive, TN hết lượt (active nhưng rides_used = max_rides)


def full_name(i):
    r = random.Random(i)
    return f"{r.choice(HO)} {r.choice(DEM)} {r.choice(TEN)}"


def seed_buses(db):
    rows = [(f"29B-{100 + i // 100:03d}.{i % 100:02d}", "Xe buýt mô phỏng", 30 + i % 3 * 5, 20 + i % 4 * 5,
             "SIM-VAL-%04d" % i) for i in range(1, N_BUS + 1)]
    db.many("INSERT IGNORE INTO BUS (license_plate,bus_type,seating_capacity,standing_capacity,validator_id,status,reg_expiry) "
            "VALUES (%s,%s,%s,%s,%s,'active',DATE_ADD(CURDATE(), INTERVAL 2 YEAR))", rows)
    return db.scalar("SELECT COUNT(*) FROM BUS WHERE validator_id LIKE 'SIM-VAL-%'")


def seed_drivers(db):
    rows = [(full_name(1000 + i), "09%08d" % (10000000 + i * 7919), f"SIM-{i:04d}") for i in range(1, N_DRIVER + 1)]
    db.many("INSERT INTO DRIVER (full_name,phone,license_number,license_expiry,status) "
            "VALUES (%s,%s,%s,DATE_ADD(CURDATE(), INTERVAL 5 YEAR),'active') "
            "ON DUPLICATE KEY UPDATE status='active', license_expiry=GREATEST(license_expiry, DATE_ADD(CURDATE(), INTERVAL 1 YEAR))", rows)
    return db.scalar("SELECT COUNT(*) FROM DRIVER WHERE license_number LIKE 'SIM-%'")


def seed_passengers(db):
    """Tài khoản hành khách giả lập; password_hash là chuỗi ngẫu nhiên không ai biết (không đăng nhập được)."""
    db.many("INSERT INTO APP_USER (username,password_hash,full_name,role) VALUES (%s,%s,%s,'passenger') "
            "ON DUPLICATE KEY UPDATE is_active=1",
            [(f"sim_hanhkhach_{i:04d}", "!sim-" + secrets.token_hex(24), full_name(i)) for i in range(1, N_PAX + 1)])
    uid = db.query("SELECT user_id FROM APP_USER WHERE username LIKE 'sim\\_hanhkhach\\_%' ORDER BY username")
    db.many("INSERT INTO PASSENGER (user_id,phone,email,passenger_type) VALUES (%s,%s,%s,%s) "
            "ON DUPLICATE KEY UPDATE phone=VALUES(phone)",
            [(u[0], "08%08d" % (20000000 + i * 104729), f"sim{i + 1}@example.com", "Sinh viên" if i % 4 == 0 else "Thường")
             for i, u in enumerate(uid)])
    return [r[0] for r in db.query("SELECT p.passenger_id FROM PASSENGER p JOIN APP_USER u ON u.user_id=p.user_id "
                                   "WHERE u.username LIKE 'sim\\_hanhkhach\\_%' ORDER BY u.username")]


def seed_tickets(db, pax_ids):
    """Đủ loại để quẹt ra VALID, EXPIRED, TICKET_INACTIVE, NO_RIDES_LEFT, WRONG_ROUTE. Vé tháng max_rides NULL; vé lượt max_rides = 1."""
    now = datetime.now()
    d = lambda days: (now + timedelta(days=days)).strftime("%Y-%m-%d %H:%M:%S")
    paid = d(0)
    rows = []
    for i in range(1, N_MONTHLY + 1):    # 200 vé đầu gắn hành khách (sinh viên giảm 50%)
        pid = pax_ids[i - 1] if i <= len(pax_ids) else None
        rows.append((f"TM{i:06d}", pid, None, "Vé tháng", 200000, 0.5 if pid and i % 4 == 1 else 0, d(-10), d(30), None, 0, "active"))
    routes = [r for (r,) in db.query("SELECT route_id FROM ROUTE WHERE route_name LIKE 'Tuyến %' ORDER BY route_id")]
    rows += [(f"TR{i:06d}", None, routes[(i - 1) % len(routes)], "Vé tháng theo tuyến", 120000, 0, d(-10), d(30), None, 0, "active")
             for i in range(1, N_PER_ROUTE * len(routes) + 1)]
    rows += [(f"TL{i:06d}", None, None, "Vé lượt", 7000, 0, d(-10), d(365), 1, 0, "active") for i in range(1, N_SINGLE + 1)]
    rows += [(f"TE{i:06d}", None, None, "Vé tháng", 200000, 0, d(-35), d(-5), None, 0, "active") for i in range(1, N_BAD + 1)]
    rows += [(f"TI{i:06d}", None, None, "Vé tháng", 200000, 0, d(-10), d(30), None, 0, "inactive") for i in range(1, N_BAD + 1)]
    rows += [(f"TN{i:06d}", None, None, "Vé lượt", 7000, 0, d(-10), d(365), 1, 1, "active") for i in range(1, N_BAD + 1)]
    db.many("INSERT IGNORE INTO TICKET (ticket_code,passenger_id,route_id,ticket_type,original_price,discount_rate,valid_from,valid_to,"
            "max_rides,rides_used,status,payment_method,paid_at) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,'ewallet','" + paid + "')", rows)
    # vé hợp lệ của lần seed trước sắp hết hạn thì gia hạn (TE giữ nguyên hết hạn)
    db.execute("UPDATE TICKET SET valid_to=%s WHERE (ticket_code LIKE 'TM%%' OR ticket_code LIKE 'TR%%') AND valid_to < %s", (d(30), d(7)))
    db.execute("UPDATE TICKET SET valid_to=%s WHERE ticket_code LIKE 'TL%%' AND valid_to < %s", (d(365), d(30)))
    return db.scalar("SELECT COUNT(*) FROM TICKET WHERE ticket_code REGEXP '^T[MRLEIN][0-9]{6}$'")

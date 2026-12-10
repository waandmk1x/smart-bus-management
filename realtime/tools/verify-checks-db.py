"""Tiêu chí nghiệm thu đọc từ DB: giao thông, độ trễ, toàn vẹn dữ liệu."""
import importlib
import time

C = importlib.import_module("verify-common")
record, p, query = C.record, C.p, C.query
RUNNING, FRESH_S, MAIN_STREETS, TOPICS = C.RUNNING, C.FRESH_S, C.MAIN_STREETS, C.TOPICS


def check_traffic(db, window_s=60, every_s=10):
    """Lấy mẫu TRAFFIC_STATUS nhiều lần trong window_s giây rồi lấy trung bình theo đoạn."""
    per_seg, net, main = {}, [], []  # per_seg: id -> (tên đường, dài m, [(km/h, số xe)])
    for i in range(max(1, window_s // every_s)):
        for r in query(db, """
            SELECT s.segment_id, r.road_name, s.length_m, ts.avg_speed, COALESCE(ts.vehicle_count, 0)
              FROM TRAFFIC_STATUS ts JOIN SEGMENT s USING (segment_id) JOIN ROAD r USING (road_id)
             WHERE ts.measured_at >= NOW() - INTERVAL %s SECOND""", (FRESH_S,)):
            sid, road, length, speed, veh = r[0], r[1], float(r[2]), float(r[3]), float(r[4])
            per_seg.setdefault(sid, (road, length, []))[2].append((speed, veh))
            net.append((speed, veh))
            if road in MAIN_STREETS:
                main.append((speed, veh))
        if i < window_s // every_s - 1:
            time.sleep(every_s)
    wavg = lambda xs: sum(s * v for s, v in xs) / sum(v for _, v in xs) if sum(v for _, v in xs) else None
    record("Tốc độ TB toàn mạng (tham khảo)", "không có dữ liệu" if not net else f"{wavg(net) or 0:.1f} km/h", "ghi nhận", None)
    speed = wavg(main)
    record("Tốc độ giờ cao điểm Xuân Thủy + Cầu Giấy", f"{speed or 0:.1f} km/h", "6-16 km/h",
           None if speed is None else 6 <= speed <= 16)
    xt = {sid: v for sid, v in per_seg.items() if v[0] == "Đường Xuân Thủy" and v[1] >= 20}  # < 20 m: mật độ vô nghĩa
    dens = [sum(x for _, x in smp) / len(smp) / (ln / 1000) for _, ln, smp in xt.values()]
    record("Mật độ Xuân Thủy (tham khảo)", "không có dữ liệu" if not dens else f"{sum(dens) / len(dens):.0f} xe/km",
           "ghi nhận", None)
    # Lưu lượng q = k x v (mật độ xe/km x tốc độ km/h), đoạn bận nhất Xuân Thủy, TB các lần lấy mẫu.
    # KHÔNG dùng "số xe khác nhau mỗi phút x 60": khi tắc 1 xe nằm trên đoạn nhiều phút nên bị đếm lặp.
    flows = [sum(v / (ln / 1000) * s for s, v in smp) / len(smp) for _, ln, smp in xt.values()]
    flow = max(flows) if flows else None
    record("Lưu lượng đoạn bận nhất Xuân Thủy", f"{flow or 0:.0f} xe/h", "14.000 ±25% (số đếm 2014)",
           None if flow is None else 10500 <= flow <= 17500)


def check_latency(db, samples=30):
    # Độ trễ traffic = tuổi của lần đo MỚI NHẤT trong TRAFFIC_STATUS, lấy mẫu mỗi giây (độ phân giải 1 s).
    seg = []
    for _ in range(samples):
        (age,) = query(db, "SELECT TIMESTAMPDIFF(SECOND, MAX(measured_at), NOW()) FROM TRAFFIC_STATUS")[0]
        if age is not None:
            seg.append(float(age))
        time.sleep(1)
    # GPS: tuổi bản ghi BUS_STATE của xe đang chạy. Gồm cả chu kỳ phát 5 s của xe nên ngưỡng rộng hơn traffic.
    bus = [float(r[0]) for r in query(db, f"""
        SELECT TIMESTAMPDIFF(SECOND, bs.updated_at, NOW()) FROM BUS_STATE bs
          JOIN TRIP t ON t.trip_id = bs.trip_id WHERE {RUNNING}""")]
    for label, vals, p50_max, p95_max in (("Độ trễ traffic (NOW - MAX(measured_at))", seg, 3, 5),
                                          ("Độ trễ GPS buýt (NOW - BUS_STATE.updated_at)", bus, 6, 10)):
        p50, p95 = p(vals, 50), p(vals, 95)
        record(label, "không có dữ liệu" if p95 is None else f"p50 {p50:.1f} s, p95 {p95:.1f} s",
               f"p50 <= {p50_max} s, p95 <= {p95_max} s", None if p95 is None else p50 <= p50_max and p95 <= p95_max)


def check_integrity(db):
    """Kiểm toàn vẹn dữ liệu nghiệp vụ: số dòng vi phạm phải bằng 0."""
    one = lambda sql: int(query(db, sql)[0][0] or 0)
    dup = lambda col: one(f"SELECT COUNT(*) FROM (SELECT {col} FROM TRIP t WHERE {RUNNING} "
                          f"GROUP BY {col} HAVING COUNT(*) > 1) x")
    for name, n in (("Bus có > 1 chuyến đang chạy", dup("bus_id")), ("Tài xế có > 1 chuyến đang chạy", dup("driver_id")),
                    ("TICKET.rides_used > max_rides", one("SELECT COUNT(*) FROM TICKET WHERE rides_used > max_rides")),
                    # vé in_transit phải có lượt tap_in VALID gần nhất thuộc 1 chuyến chưa completed (chuyến xong thì trigger đã chốt)
                    ("Vé in_transit thuộc chuyến đã completed", one(
                        "SELECT COUNT(*) FROM TICKET tk JOIN TICKET_SCAN s ON s.scan_id = (SELECT MAX(scan_id) FROM TICKET_SCAN "
                        "WHERE ticket_id = tk.ticket_id AND scan_type = 'tap_in' AND result = 'VALID') JOIN TRIP t ON t.trip_id = s.trip_id "
                        "WHERE tk.status = 'in_transit' AND t.status = 'completed'")),
                    # số khách trên xe (đặt lại 0 lúc xuất bến) phải bằng số vé đang in_transit lên ở chính chuyến đang chạy
                    ("BUS_STATE.passenger_count lệch số vé in_transit của chuyến", one(
                        f"SELECT COUNT(*) FROM TRIP t JOIN BUS_STATE bs ON bs.bus_id = t.bus_id AND bs.trip_id = t.trip_id "
                        f"WHERE {RUNNING} AND bs.passenger_count <> (SELECT COUNT(*) FROM TICKET tk JOIN TICKET_SCAN s ON "
                        "s.scan_id = (SELECT MAX(scan_id) FROM TICKET_SCAN WHERE ticket_id = tk.ticket_id AND scan_type = 'tap_in' "
                        "AND result = 'VALID') WHERE tk.status = 'in_transit' AND s.trip_id = t.trip_id)"))):
        record(name, f"{n} vi phạm", "0", n == 0)
    # Mỗi lượt VALID phải đã trừ 1 lượt vé: số VALID > rides_used là lỗi. rides_used > số VALID chỉ ghi nhận
    # (vé có thể được cấp sẵn rides_used trong dữ liệu mẫu).
    rows = query(db, """SELECT SUM(v.n > tk.rides_used), SUM(v.n < tk.rides_used) FROM TICKET tk JOIN
        (SELECT ticket_id, COUNT(*) AS n FROM TICKET_SCAN WHERE result = 'VALID' AND scan_type = 'tap_in' AND ticket_id IS NOT NULL
          GROUP BY ticket_id) v USING (ticket_id)""")[0]
    over, under = int(rows[0] or 0), int(rows[1] or 0)
    record("Số lượt tap_in VALID khớp TICKET.rides_used", f"{over} vé thiếu lượt trừ ({under} vé rides_used cấp sẵn)",
           "0 vé thiếu", over == 0)

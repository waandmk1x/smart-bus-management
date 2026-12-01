"""Nghiệm thu pipeline realtime (chỉ ĐỌC): in bảng PASS/FAIL theo phase-06 của kế hoạch.

Chạy khi stack đã chạy >= 30 phút (cần pymysql + confluent_kafka -> dùng image simulator):
  docker compose logs --no-log-prefix streaming > spark.log
  docker compose run --rm -T -v ./tools:/tools -v ./spark.log:/spark.log --entrypoint python \
      simulator /tools/verify-acceptance.py --spark-log /spark.log
RAM/độ ổn định đo ở máy host: docker stats --no-stream (xem README).
"""
import argparse
import json
import os
import statistics
import time
import urllib.request

import pymysql
from confluent_kafka import Consumer, TopicPartition

MAIN_STREETS = ("Đường Xuân Thủy", "Đường Cầu Giấy")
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


def check_traffic(db):
    names = ",".join(["%s"] * len(MAIN_STREETS))
    (speed,) = query(db, f"""
        SELECT SUM(s.avg_speed_kmh * s.vehicles) / NULLIF(SUM(s.vehicles), 0)
          FROM traffic_segment_stats s JOIN road_segment r USING (segment_id)
         WHERE r.street_name IN ({names}) AND s.avg_speed_kmh IS NOT NULL
           AND s.window_start >= NOW() - INTERVAL 15 MINUTE""", MAIN_STREETS)[0]
    record("Tốc độ giờ cao điểm Xuân Thủy + Cầu Giấy", f"{speed or 0:.1f} km/h", "6-16 km/h",
           None if speed is None else 6 <= float(speed) <= 16)

    (dens,) = query(db, """
        SELECT AVG(s.density_per_km_lane) FROM traffic_segment_stats s JOIN road_segment r USING (segment_id)
         WHERE r.street_name = 'Đường Xuân Thủy' AND s.window_start >= NOW() - INTERVAL 15 MINUTE""")[0]
    record("Mật độ Xuân Thủy (tham khảo)", f"{dens or 0:.0f} xe/km/làn", "ghi nhận", None)

    # Lưu lượng ~ số xe khác nhau đi qua đoạn bận nhất mỗi phút x 60 (so với số đếm 2014: ~14.000 xe/h/hướng)
    (flow,) = query(db, """
        SELECT MAX(per_min) * 60 FROM (
          SELECT s.segment_id, AVG(s.veh_moto + s.veh_car + s.veh_truck + s.veh_bus) AS per_min
            FROM traffic_segment_stats s JOIN road_segment r USING (segment_id)
           WHERE r.street_name = 'Đường Xuân Thủy' AND s.window_start >= NOW() - INTERVAL 15 MINUTE
           GROUP BY s.segment_id) t""")[0]
    record("Lưu lượng đoạn bận nhất Xuân Thủy", f"{flow or 0:.0f} xe/h", "14.000 ±25% (số đếm 2014)",
           None if flow is None else 10500 <= float(flow) <= 17500)

    row = query(db, """
        SELECT SUM(veh_moto), SUM(veh_moto + veh_car + veh_truck + veh_bus)
          FROM traffic_segment_stats WHERE window_start >= NOW() - INTERVAL 15 MINUTE""")[0]
    share = float(row[0]) / float(row[1]) * 100 if row[1] else None
    record("Tỉ lệ xe máy", f"{share or 0:.1f} %", "85 ± 3 %", None if share is None else 82 <= share <= 88)


def check_latency(db):
    seg = [float(r[0]) for r in query(db, """
        SELECT TIMESTAMPDIFF(MICROSECOND, last_event_at, updated_at) / 1e6 FROM traffic_segment_live
         WHERE updated_at >= NOW() - INTERVAL 1 MINUTE AND vehicles > 0""")]  # bỏ dòng Spark đã "decay" về 0
    bus = [float(r[0]) for r in query(db, """
        SELECT TIMESTAMPDIFF(SECOND, recorded_at, received_at) FROM bus_live_location
         WHERE received_at >= NOW() - INTERVAL 1 MINUTE""")]
    for label, vals in (("Trễ sự kiện -> DB (đoạn đường)", seg), ("Trễ sự kiện -> DB (GPS buýt)", bus)):
        p50, p95 = p(vals, 50), p(vals, 95)
        record(label, "không có dữ liệu" if p95 is None else f"p50 {p50:.1f} s, p95 {p95:.1f} s",
               "p50 <= 3 s, p95 <= 5 s", None if p95 is None else p50 <= 3 and p95 <= 5)


def check_kafka(db, bootstrap, window_s):
    consumer = Consumer({"bootstrap.servers": bootstrap, "group.id": "verify-acceptance",
                         "enable.auto.commit": False})
    def high_marks():
        total = {}
        for topic in TOPICS:
            parts = consumer.list_topics(topic, timeout=10).topics[topic].partitions
            total[topic] = sum(consumer.get_watermark_offsets(TopicPartition(topic, n), timeout=10)[1]
                               for n in parts)
        return total
    before, t0 = high_marks(), time.time()
    time.sleep(window_s)
    after, dt = high_marks(), time.time() - t0
    consumer.close()
    rates = {t: (after[t] - before[t]) / dt for t in TOPICS}
    (on_road,) = query(db, "SELECT SUM(vehicles) FROM traffic_segment_live "
                           "WHERE updated_at >= NOW() - INTERVAL 1 MINUTE")[0]
    expect = float(on_road or 0)
    record("Thông lượng traffic.vehicle.snapshot", f"{rates[TOPICS[0]]:.0f} msg/s (~{expect:.0f} xe trên đường)",
           ">= 0,95 x số xe/s", None if not expect else rates[TOPICS[0]] >= 0.95 * expect)
    record("Thông lượng bus.gps / bus.ticket.scan",
           f"{rates[TOPICS[1]]:.1f} / {rates[TOPICS[2]]:.2f} msg/s", "> 0", rates[TOPICS[1]] > 0)


def check_spark(log_path, trigger_ms):
    if not log_path:
        record("Thời gian batch Spark", "chưa truyền --spark-log", f"p95 < {trigger_ms} ms", None)
        return
    per_query = {}  # dòng metric của streaming_job.py: {"q": tên query, "trigger_ms": ..., ...}
    with open(log_path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if not line.startswith('{"q"'):
                continue
            try:
                metric = json.loads(line)
            except ValueError:
                continue
            if isinstance(metric.get("trigger_ms"), (int, float)):
                per_query.setdefault(metric["q"], []).append(float(metric["trigger_ms"]))
    if not per_query:
        record("Thời gian batch Spark", "không thấy dòng metric", f"p95 < {trigger_ms} ms", None)
    for name, durations in sorted(per_query.items()):
        p95 = p(durations, 95)
        record(f"Thời gian batch Spark ({name})", f"p95 {p95:.0f} ms ({len(durations)} batch)",
               f"p95 < {trigger_ms} ms", p95 < trigger_ms)


def check_dashboard(url):
    bodies, times = [], []
    for _ in range(3):
        t0 = time.perf_counter()
        with urllib.request.urlopen(url, timeout=5) as resp:
            bodies.append(resp.read())
        times.append((time.perf_counter() - t0) * 1000)
        time.sleep(4)
    changed = len(set(bodies)) > 1
    record("Dashboard cập nhật + thời gian phản hồi", f"đổi dữ liệu: {changed}, max {max(times):.0f} ms",
           "đổi trong <= 4 s, < 100 ms", changed and max(times) < 100)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--spark-log", help="log của service streaming (docker compose logs --no-log-prefix)")
    ap.add_argument("--trigger-ms", type=int, default=int(os.getenv("SPARK_TRIGGER_MS", "2000")))
    ap.add_argument("--dash-url", default=os.getenv("DASH_URL", "http://dashboard:8090/api/traffic"))
    ap.add_argument("--kafka-window", type=int, default=60)
    args = ap.parse_args()
    db = pymysql.connect(host=os.environ["DB_HOST"], port=int(os.getenv("DB_PORT", "3306")),
                         user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"],
                         database=os.environ["DB_NAME"], charset="utf8mb4", autocommit=True)
    checks = (("Giao thông (tốc độ, lưu lượng, cơ cấu)", lambda: check_traffic(db)),
              ("Độ trễ", lambda: check_latency(db)),
              ("Kafka", lambda: check_kafka(db, os.environ["KAFKA_BOOTSTRAP"], args.kafka_window)),
              ("Spark", lambda: check_spark(args.spark_log, args.trigger_ms)),
              ("Dashboard", lambda: check_dashboard(args.dash_url)))
    for name, check in checks:
        try:
            check()
        except Exception as exc:  # 1 nhóm tiêu chí lỗi không làm dừng các nhóm khác
            record(name, f"lỗi: {exc}", "-", False)
    width = max(len(r[0]) for r in results)
    print(f"{'Tiêu chí'.ljust(width)} | Kết quả | Ngưỡng | Trạng thái")
    for name, value, target, status in results:
        print(f"{name.ljust(width)} | {value} | {target} | {status}")
    print(f"\nTổng: {sum(r[3] == 'PASS' for r in results)} PASS, {sum(r[3] == 'FAIL' for r in results)} FAIL, "
          f"{sum(r[3] == 'SKIP' for r in results)} SKIP")


if __name__ == "__main__":
    main()

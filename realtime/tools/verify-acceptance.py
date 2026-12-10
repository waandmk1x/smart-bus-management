"""Nghiệm thu pipeline realtime (chỉ ĐỌC): in bảng PASS/FAIL theo phase-06 của kế hoạch.

Chạy khi stack đã chạy >= 30 phút (cần pymysql + confluent_kafka -> dùng image simulator; thiếu Kafka thì phần Kafka báo SKIP):
  docker compose logs --no-log-prefix streaming > spark.log
  docker compose run --rm -T -v ./tools:/tools -v ./spark.log:/spark.log --entrypoint python \
      simulator /tools/verify-acceptance.py --spark-log /spark.log
Nguồn dữ liệu: TRAFFIC_STATUS (không có bảng lịch sử -> lấy mẫu nhiều lần), BUS_STATE, Kafka, các bảng nghiệp vụ.
RAM/độ ổn định đo ở máy host: docker stats --no-stream (xem README).
"""
import argparse
import importlib
import json
import os
import time
import urllib.request

import pymysql

C = importlib.import_module("verify-common")
DB = importlib.import_module("verify-checks-db")
KF = importlib.import_module("verify-checks-kafka")
record, p, results = C.record, C.p, C.results


def check_spark(log_path, trigger_ms):
    if not log_path:
        record("Thời gian batch Spark", "chưa truyền --spark-log", f"p95 < {trigger_ms} ms", None)
        return
    per_query = {}  # dòng metric của streaming_job.py: {"q": tên query, "trigger_ms": ..., ...}
    with open(log_path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            # docker compose logs qua pct/ssh có thể chèn mã ANSI (ESC[2K) trước mỗi dòng: lấy từ '{"q"' trở đi
            start = line.find('{"q"')
            if start < 0:
                continue
            line = line[start:].strip()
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
    ap.add_argument("--traffic-window", type=int, default=60, help="số giây lấy mẫu TRAFFIC_STATUS")
    args = ap.parse_args()
    db = pymysql.connect(host=os.environ["DB_HOST"], port=int(os.getenv("DB_PORT", "3306")),
                         user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"],
                         database=os.environ["DB_NAME"], charset="utf8mb4", autocommit=True)
    checks = (("Giao thông (tốc độ, mật độ, lưu lượng)", lambda: DB.check_traffic(db, args.traffic_window)),
              ("Độ trễ", lambda: DB.check_latency(db)),
              ("Kafka", lambda: KF.kafka_group(db, args.kafka_window)),
              ("Toàn vẹn dữ liệu", lambda: DB.check_integrity(db)),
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

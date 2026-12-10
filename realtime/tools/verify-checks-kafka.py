"""Tiêu chí nghiệm thu cần Kafka: tỉ lệ xe máy, thông lượng. Thiếu Kafka thì SKIP."""
import importlib
import json
import os
import time

try:
    from confluent_kafka import Consumer, TopicPartition
except ImportError:
    Consumer = None

C = importlib.import_module("verify-common")
record, p, query = C.record, C.p, C.query
RUNNING, FRESH_S, MAIN_STREETS, TOPICS = C.RUNNING, C.FRESH_S, C.MAIN_STREETS, C.TOPICS


def check_moto_share(bootstrap, seconds=12):
    """Tỉ lệ xe máy đo thẳng từ Kafka: đếm xe phân biệt (trường v) theo loại (trường c) trong vài giây."""
    consumer = Consumer({"bootstrap.servers": bootstrap, "group.id": "verify-acceptance-moto",
                         "enable.auto.commit": False, "log_level": 0, "auto.offset.reset": "latest"})
    consumer.subscribe([TOPICS[0]])
    seen, end = {}, time.time() + seconds
    while time.time() < end:
        msg = consumer.poll(0.5)
        if msg is None or msg.error():
            continue
        try:
            d = json.loads(msg.value())
            seen[d["v"]] = d["c"]
        except (ValueError, KeyError, TypeError):
            continue
    consumer.close()
    moto = sum(c == "moto" for c in seen.values())
    share = moto / len(seen) * 100 if seen else None
    record("Tỉ lệ xe máy (Kafka, xe phân biệt)", "không có tin nhắn" if share is None else f"{share:.1f} % ({len(seen)} xe)",
           "85 ± 3 %", None if share is None else 82 <= share <= 88)


def check_kafka(db, bootstrap, window_s):
    consumer = Consumer({"bootstrap.servers": bootstrap, "group.id": "verify-acceptance",
                         "enable.auto.commit": False, "log_level": 0})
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
    (on_road,) = query(db, "SELECT SUM(vehicle_count) FROM TRAFFIC_STATUS "
                           "WHERE measured_at >= NOW() - INTERVAL %s SECOND", (FRESH_S,))[0]
    expect = float(on_road or 0)
    record("Thông lượng traffic.vehicle.snapshot", f"{rates[TOPICS[0]]:.0f} msg/s (~{expect:.0f} xe trên đường)",
           ">= 0,95 x số xe/s", None if not expect else rates[TOPICS[0]] >= 0.95 * expect)
    record("Thông lượng bus.gps / bus.ticket.scan",
           f"{rates[TOPICS[1]]:.1f} / {rates[TOPICS[2]]:.2f} msg/s",
           "bus.gps > 0", rates[TOPICS[1]] > 0)


def kafka_group(db, window_s):
    """Các tiêu chí cần Kafka: thiếu thư viện/broker thì SKIP, không dừng chương trình."""
    bootstrap = os.getenv("KAFKA_BOOTSTRAP")
    if Consumer is None or not bootstrap:
        record("Kafka (thông lượng, tỉ lệ xe máy)", "thiếu confluent_kafka hoặc KAFKA_BOOTSTRAP", "-", None)
        return
    for fn in (lambda: check_moto_share(bootstrap), lambda: check_kafka(db, bootstrap, window_s)):
        try:
            fn()
        except Exception as exc:
            record("Kafka", f"không truy cập được: {exc}", "-", None)
            return

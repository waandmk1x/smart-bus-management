"""Producer Kafka (confluent-kafka): idempotent, lz4, gom batch 20 ms; BufferError -> poll; flush khi thoát."""
import collections
import os
from confluent_kafka import Producer


class KafkaSink:
    def __init__(self):
        self.p = Producer({
            "bootstrap.servers": os.environ.get("KAFKA_BOOTSTRAP", "localhost:9092"),
            "enable.idempotence": True, "acks": "all", "compression.type": "lz4",
            "linger.ms": 20, "batch.size": 262144, "queue.buffering.max.messages": 400000,
            "client.id": "sumo-simulator"})
        self.sent = collections.Counter()    # tổng theo topic (để log msg/s)
        self.errors = 0

    def _on_delivery(self, err, _msg):
        if err is not None:
            self.errors += 1

    def send(self, topic, key, value):
        """key/value là str; hàng đợi đầy thì poll chờ giải phóng rồi thử lại."""
        while True:
            try:
                self.p.produce(topic, key=key.encode(), value=value.encode(), on_delivery=self._on_delivery)
                break
            except BufferError:
                self.p.poll(0.1)
        self.sent[topic] += 1

    def poll(self):
        self.p.poll(0)

    def flush(self, timeout=15):
        return self.p.flush(timeout)

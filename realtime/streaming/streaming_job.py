"""Spark Structured Streaming: Kafka -> MariaDB (schema 20 bảng).
3 query, mỗi query 1 foreachBatch ghi DB bằng pymysql trên driver (dữ liệu sau gộp nhỏ):
  traffic: traffic.vehicle.snapshot -> TRAFFIC_STATUS (upsert mọi đoạn)
  gps / scan: bus.gps, bus.ticket.scan (tap_in/tap_out) -> gọi thủ tục sp_* (idempotent)."""
import json
import os
import sys
import time

from pyspark.sql import SparkSession, functions as F
from pyspark.sql.streaming import StreamingQueryListener

from streaming_bus_writers import write_gps, write_scan
from streaming_catalog import Catalog
from streaming_traffic_state import BIN_MS, TrafficState
from streaming_traffic_writers import write_traffic

E = os.environ.get
TOPIC_SNAPSHOT = E("TOPIC_SNAPSHOT", "traffic.vehicle.snapshot")
TOPIC_GPS = E("TOPIC_GPS", "bus.gps")
TOPIC_SCAN = E("TOPIC_SCAN", "bus.ticket.scan")
CKPT = E("CHECKPOINT_DIR", "/opt/spark/work-dir/checkpoints")
TRIGGER = E("TRIGGER", "2 seconds")
MAX_OFFSETS = int(E("MAX_OFFSETS_PER_TRIGGER", "100000"))

SNAP_SCHEMA = "v STRING, e STRING, p DOUBLE, s DOUBLE, c STRING, ts LONG"
GPS_SCHEMA = ("bus_id INT, trip_id INT, segment_id INT, next_stop_id INT, lat DOUBLE, lon DOUBLE, "
              "speed_kmh DOUBLE, heading INT, eta_seconds INT, ts LONG")
SCAN_SCHEMA = "code STRING, bus_id INT, trip_id INT, stop_id INT, type STRING, ts LONG"

cat = Catalog()
state = TrafficState()
EXTRA = {}  # số liệu do writer trả về, listener gộp vào dòng metric của batch


def read(spark, topic, schema, limit=None):
    r = (spark.readStream.format("kafka").option("kafka.bootstrap.servers", E("KAFKA_BOOTSTRAP", "kafka:19092"))
         .option("subscribe", topic).option("startingOffsets", E("STARTING_OFFSETS", "latest"))
         .option("failOnDataLoss", "false"))
    if limit:
        r = r.option("maxOffsetsPerTrigger", limit)
    # from_json trả NULL cho JSON hỏng / sai kiểu -> writer đếm là bad_msg, không làm job lỗi
    return r.load().select(F.from_json(F.col("value").cast("string"), schema).alias("j"))


def batch(name, fn):
    def run(df, batch_id):
        t0 = time.time()
        try:
            extra = fn(df) or {}
        except Exception as e:
            print(f"{name}: lỗi batch {batch_id}: {type(e).__name__} {e.args}", file=sys.stderr, flush=True)
            if name != "traffic":
                # gps/scan: mọi lỗi không phải lỗi dữ liệu dòng làm query chết (không commit offset);
                # awaitAnyTermination ném lỗi, tiến trình thoát, `restart: unless-stopped` dựng lại từ checkpoint
                # và phát lại lô này (thủ tục idempotent).
                raise
            # traffic: bỏ lô, số liệu được ghi đè ở lô sau từ state trên driver
            extra = {"error": 1}
        EXTRA[name] = {"batch_ms": int((time.time() - t0) * 1000), **extra}
    return run


def collect_rows(df):
    """Mỗi message -> dict các trường; None nếu JSON hỏng."""
    return [r.j.asDict() if r.j is not None else None for r in df.collect()]


def traffic_batch(df):
    """Spark gộp micro-batch thành thùng 2 s theo đoạn (số bản ghi, tổng tốc độ, ts mới nhất, số bản ghi lớp bus);
    driver ghép cửa sổ 10 s và upsert mọi đoạn. ts quá xa giờ hiện tại bị loại, nếu không 1 ts tương lai
    sẽ đẩy cửa sổ đi trước và làm rơi mọi dữ liệu thật. Lọc đó làm ở driver SAU khi gộp: đưa giờ hiện tại vào
    plan Spark thì mỗi lô có 1 hằng số khác -> Spark biên dịch class codegen mới mỗi lô -> tràn Metaspace."""
    df = df.select("j.*").persist()
    try:
        total = df.count()
        bins = (df.where(F.col("e").isNotNull() & F.col("ts").isNotNull() & (F.col("s") >= 0) & (F.col("s") < 100))
                .groupBy("e", (F.floor(F.col("ts") / BIN_MS) * BIN_MS).alias("b"))
                .agg(F.count("*"), F.sum("s"), F.max("ts"), F.sum(F.when(F.col("c") == "bus", 1).otherwise(0)))
                .collect())
    finally:
        df.unpersist()
    now_ms = time.time() * 1000
    bins = [tuple(r) for r in bins if now_ms - 600_000 <= r[1] <= now_ms + 60_000]  # [-10 phút, +1 phút]
    if not bins:  # micro-batch rỗng: không ghi lại dữ liệu cũ
        return {"segments": 0, "bad_msg": total}
    state.add_bins(bins)
    return {**write_traffic(state.live(), state.max_ts, cat), "bad_msg": total - sum(r[2] for r in bins)}


class Progress(StreamingQueryListener):
    def onQueryStarted(self, event):
        pass

    def onQueryIdle(self, event):
        pass

    def onQueryProgress(self, event):
        p = event.progress
        print(json.dumps({"q": p.name, "batch": p.batchId, "rows": p.numInputRows,
                          "in_rps": round(p.inputRowsPerSecond or 0), "proc_rps": round(p.processedRowsPerSecond or 0),
                          "trigger_ms": p.durationMs.get("triggerExecution"), **EXTRA.pop(p.name, {})}), flush=True)

    def onQueryTerminated(self, event):
        print(json.dumps({"terminated": str(event.id), "error": event.exception}), file=sys.stderr, flush=True)


def main():
    spark = SparkSession.builder.appName("smart-bus-streaming").getOrCreate()
    spark.sparkContext.setLogLevel("WARN")
    spark.streams.addListener(Progress())

    def start(name, df, fn):  # mỗi query 1 checkpoint riêng
        return (df.writeStream.queryName(name).outputMode("append").trigger(processingTime=TRIGGER)
                .option("checkpointLocation", f"{CKPT}/{name}").foreachBatch(batch(name, fn)).start())

    start("traffic", read(spark, TOPIC_SNAPSHOT, SNAP_SCHEMA, MAX_OFFSETS), traffic_batch)
    for name, topic, schema, writer in (("gps", TOPIC_GPS, GPS_SCHEMA, write_gps),
                                        ("scan", TOPIC_SCAN, SCAN_SCHEMA, write_scan)):
        start(name, read(spark, topic, schema), lambda df, w=writer: w(collect_rows(df)))
    spark.streams.awaitAnyTermination()  # query nào chết (lỗi) -> ném StreamingQueryException -> thoát mã != 0 -> container restart


if __name__ == "__main__":
    main()

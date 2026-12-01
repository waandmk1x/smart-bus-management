"""Spark Structured Streaming: Kafka -> (mật độ/tốc độ/LOS theo đoạn, GPS buýt, quẹt vé) -> MariaDB.
3 query (traffic, gps, scan), mỗi query 1 foreachBatch ghi DB bằng pymysql trên driver (dữ liệu sau gộp nhỏ)."""
import json
import os
import sys
import time

from pyspark.sql import SparkSession, functions as F
from pyspark.sql.streaming import StreamingQueryListener

from streaming_bus_writers import write_gps, write_scan
from streaming_catalog import Catalog
from streaming_traffic_state import MIN_MS, BIN_MS, TrafficState
from streaming_traffic_writers import write_live, write_stats

E = os.environ.get
TOPIC_SNAPSHOT = E("TOPIC_SNAPSHOT", "traffic.vehicle.snapshot")
TOPIC_GPS = E("TOPIC_GPS", "bus.gps")
TOPIC_SCAN = E("TOPIC_SCAN", "bus.ticket.scan")
CKPT = E("CHECKPOINT_DIR", "/opt/spark/work-dir/checkpoints")
TRIGGER = E("TRIGGER", "2 seconds")
MAX_OFFSETS = int(E("MAX_OFFSETS_PER_TRIGGER", "100000"))

SNAP_SCHEMA = "v STRING, e STRING, p DOUBLE, s DOUBLE, c STRING, ts LONG"
GPS_SCHEMA = "bus_id INT, trip_id INT, ts LONG, lat DOUBLE, lon DOUBLE, speed_kmh DOUBLE, heading INT"
SCAN_SCHEMA = "code STRING, bus_id INT, trip_id INT, route_id INT, stop_id INT, ts LONG"

cat = Catalog()
EXTRA = {}  # số liệu do writer trả về, listener gộp vào dòng metric của batch


def read(spark, topic, schema, limit=None):
    r = (spark.readStream.format("kafka").option("kafka.bootstrap.servers", E("KAFKA_BOOTSTRAP", "kafka:19092"))
         .option("subscribe", topic).option("startingOffsets", E("STARTING_OFFSETS", "latest"))
         .option("failOnDataLoss", "false"))
    if limit:
        r = r.option("maxOffsetsPerTrigger", limit)
    # from_json trả NULL cho JSON hỏng / sai kiểu -> bị lọc ở bước sau, không làm job lỗi
    return (r.load().select(F.from_json(F.col("value").cast("string"), schema).alias("j")).select("j.*")
            .withColumn("event_ts", F.timestamp_millis("ts")))


def sane_ts():
    """ts quá xa giờ hiện tại bị loại, nếu không 1 ts tương lai sẽ đẩy watermark và làm rơi mọi dữ liệu thật."""
    now = F.current_timestamp()
    return F.col("event_ts").between(now - F.expr("INTERVAL 10 MINUTES"), now + F.expr("INTERVAL 1 MINUTE"))


def batch(name, fn):
    def run(df, batch_id):
        t0 = time.time()
        try:
            extra = fn(df) or {}
        except Exception as e:  # DB lỗi: bỏ lô này (số liệu giao thông được ghi đè ở lô sau), job vẫn sống
            print(f"{name}: lỗi batch {batch_id}: {type(e).__name__} {e.args}", file=sys.stderr, flush=True)
            extra = {"error": 1}
        EXTRA[name] = {"batch_ms": int((time.time() - t0) * 1000), **extra}
    return run


state = TrafficState()


def traffic_batch(df):
    """Spark gộp micro-batch (thùng 2 s theo đoạn + tập xe khác nhau theo lớp); driver ghép cửa sổ và ghi DB."""
    df.persist()  # 2 job gộp dùng chung 1 lần đọc Kafka
    try:
        bins = (df.groupBy("e", (F.floor(F.col("ts") / BIN_MS) * BIN_MS).alias("b"))
                .agg(F.count("*"), F.sum("s"), F.max("ts")).collect())
        ids = (df.where(F.col("c").isin("moto", "car", "truck", "bus") & F.col("v").isNotNull())
               .select("e", (F.floor(F.col("ts") / MIN_MS) * MIN_MS).alias("m"), "c", "v").distinct().collect())
    finally:
        df.unpersist()
    if not bins:  # micro-batch rỗng: không ghi lại dữ liệu cũ với updated_at mới
        return {"live": 0}
    state.add_bins([tuple(r) for r in bins])
    state.add_ids([tuple(r) for r in ids])
    return {**write_live(state.live(), cat), **write_stats(state.stats(), cat)}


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

    snap = (read(spark, TOPIC_SNAPSHOT, SNAP_SCHEMA, MAX_OFFSETS)
            .where(F.col("e").isNotNull() & (F.col("s") >= 0) & (F.col("s") < 100) & sane_ts()))

    gps = (read(spark, TOPIC_GPS, GPS_SCHEMA)
           .where(F.col("bus_id").isNotNull() & F.col("lat").isNotNull() & F.col("lon").isNotNull() & sane_ts())
           .select("bus_id", "trip_id", "ts", "lat", "lon", "speed_kmh", "heading"))
    scan = (read(spark, TOPIC_SCAN, SCAN_SCHEMA)
            .where(F.col("code").isNotNull() & F.col("bus_id").isNotNull() & sane_ts())
            .select("code", "bus_id", "route_id", "stop_id", "ts"))

    def start(name, df, fn):
        return (df.writeStream.queryName(name).outputMode("append").trigger(processingTime=TRIGGER)
                .option("checkpointLocation", f"{CKPT}/{name}").foreachBatch(batch(name, fn)).start())

    start("traffic", snap, traffic_batch)
    start("gps", gps, lambda df: write_gps([r.asDict() for r in df.collect()], cat))
    start("scan", scan, lambda df: write_scan([r.asDict() for r in df.collect()], cat))
    spark.streams.awaitAnyTermination()


if __name__ == "__main__":
    main()

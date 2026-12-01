# Xác minh stack SUMO 1.28 → Kafka 3.9.2 → Spark 4.0.5 → MariaDB 10.4 (OrbStack, arm64)

Ký hiệu: [V] = đã xác minh (URL hoặc chạy thử), [U] = chưa xác minh, cần test.

## 0. Tóm tắt
- Đủ bản arm64: `eclipse-sumo`+`libsumo` 1.28.0 (cp311), `apache/kafka:3.9.2`, `apache/spark:4.0.5-python3`, `confluent-kafka==2.16.2` [V]. Wheel SUMO không kèm `libsumo` và cần lib hệ thống; image Spark không có jar Kafka/MariaDB, `HOME=/nonexistent` [V].
- Ghi MariaDB: staging + `INSERT ... SELECT ... ON DUPLICATE KEY UPDATE gps_id = gps_id` mỗi batch. Lọc trước các dòng làm trigger `SIGNAL` [V schema].
- Chưa đo throughput. Mọi con số tải là ước lượng.

## 1. SUMO 1.28
### 1.1 Cài đặt [V]
- Wheel `eclipse-sumo 1.28.0` (08/10/2026) có `manylinux_2_28_aarch64`. Chứa `bin/netconvert`, `bin/sumo`, `libsumocpp.so`, `tools/{randomTrips,ptlines2flows,osmGet,routeSampler}.py`, `traci`, `sumolib`. Không chứa `libsumo`: cài `libsumo==1.28.0` (cp311 aarch64) riêng. `sumo-data` phụ thuộc, hay timeout.
- Binary cần `libexpat1 libx11-6 libxext6 libxrender1 libgl1`. Sau khi cài, `netconvert --version` và `sumo --version` in `1.28.0`.
```dockerfile
FROM python:3.11-slim
RUN apt-get update && apt-get install -y --no-install-recommends libexpat1 libx11-6 libxext6 libxrender1 libgl1 \
 && pip install --no-cache-dir --default-timeout=600 --retries 5 eclipse-sumo==1.28.0 libsumo==1.28.0 confluent-kafka==2.16.2
ENV SUMO_HOME=/usr/local/lib/python3.11/site-packages/sumo
```

### 1.2 OSM và netconvert
- `python $SUMO_HOME/tools/osmGet.py -b minlon,minlat,maxlon,maxlat -p hanoi -u oapi` [V option; thứ tự bbox kiểm tra `--help`].
```bash
netconvert --osm-files hanoi.osm.xml -o hanoi.net.xml \
  --geometry.remove --junctions.join --tls.guess-signals --tls.discard-simple \
  --keep-edges.by-vclass passenger,bus,motorcycle --osm.stop-output.length 20 \
  --ptstop-output stops.add.xml --ptline-output ptlines.xml
```
- Đi bên phải là mặc định [V]. `--keep-edges.by-vclass` loại đường chỉ đi bộ/đạp. Lọc đường nhỏ theo highway: chưa có option đã xác minh [U]. `--tls.guess-signals` đoán đèn từ biển trước giao lộ [V], hiệu quả ở VN [U].

### 1.3 Trạm, tuyến buýt, nhu cầu xe [V]
```bash
python $SUMO_HOME/tools/ptlines2flows.py -n hanoi.net.xml -s stops.add.xml \
  -l ptlines.xml -o bus_flows.rou.xml -p 600 --use-osm-routes
python $SUMO_HOME/tools/randomTrips.py -n hanoi.net.xml --route-file moto_routes.rou.xml \
  -e 3600 --fringe-factor 5 --insertion-rate 1800 --vehicle-class motorcycle \
  --trip-attributes 'departLane="best"' --prefix moto
```
- `-p` là chu kỳ timetable (giây). Headway OSM thường thiếu, phải tự đặt [U].
- `randomTrips`: `--fringe-factor max` ép xe vào/ra từ biên; `-p/--period` hoặc `--insertion-rate` (xe/giờ).
- Khớp đếm: `routeSampler.py` (`-r`, `-d` edgedata) [V]. Sublane xe máy: `--lateral-resolution 0.8` (lane 3.2 m → 4 sublane); nhỏ hơn tốn CPU, test FPS [U].

### 1.4 Chạy realtime, tọa độ [V]
- libsumo chạy trong tiến trình, không socket; subscription không có đối số (trừ `getLeader`); dùng `start`, không `traci.init`.
- `traci.simulation.convertGeo` là RPC từng lần, chậm với nhiều xe. Dùng `sumolib` đọc net một lần: `net.convertXY2LonLat(x, y)` (có trong wheel).
```python
import os, sys
sys.path.append(os.path.join(os.environ["SUMO_HOME"], "tools"))
import libsumo as traci, sumolib
from libsumo import constants as tc        # [U] nếu lỗi: import traci.constants as tc
net = sumolib.net.readNet("hanoi.net.xml")
traci.start(["sumo", "-c", "hanoi.sumocfg", "--step-length", "1",
             "--lateral-resolution", "0.8", "--no-step-log"])
while traci.simulation.getMinExpectedNumber() > 0:
    for vid in traci.simulation.getDepartedIDList():
        traci.vehicle.subscribe(vid, (tc.VAR_POSITION, tc.VAR_SPEED, tc.VAR_ROAD_ID))
    traci.simulationStep()
    for vid, r in traci.vehicle.getAllSubscriptionResults().items():   # [U] trong libsumo
        lon, lat = net.convertXY2LonLat(*r[tc.VAR_POSITION])
    for vid in traci.simulation.getArrivedIDList():
        traci.vehicle.unsubscribe(vid)
```

## 2. Kafka 3.9.2 KRaft 1 node
- Kafka 3.9.2 (21/02/2026), manifest `arm64` [V]. `/opt/kafka/bin/kafka-topics.sh` có sẵn [V chạy].
```yaml
services:
  broker:
    image: apache/kafka:3.9.2
    ports: ["9092:9092"]
    environment:
      KAFKA_NODE_ID: 1
      KAFKA_PROCESS_ROLES: broker,controller
      KAFKA_LISTENERS: PLAINTEXT://broker:19092,CONTROLLER://broker:29093,PLAINTEXT_HOST://0.0.0.0:9092
      KAFKA_ADVERTISED_LISTENERS: PLAINTEXT://broker:19092,PLAINTEXT_HOST://localhost:9092
      KAFKA_LISTENER_SECURITY_PROTOCOL_MAP: CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT,PLAINTEXT_HOST:PLAINTEXT
      KAFKA_CONTROLLER_LISTENER_NAMES: CONTROLLER
      KAFKA_CONTROLLER_QUORUM_VOTERS: 1@broker:29093
      KAFKA_INTER_BROKER_LISTENER_NAME: PLAINTEXT
      KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR: 1
      KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR: 1
      KAFKA_TRANSACTION_STATE_LOG_MIN_ISR: 1
      CLUSTER_ID: 4L6g3nShT-eMCtK--X86sw        # đổi thì xóa volume
```
- Nội bộ `broker:19092`, host `localhost:9092` [V compose mẫu]. Tạo topic sau khi broker lên: `kafka-topics.sh --bootstrap-server broker:19092 --create --if-not-exists --topic bus.gps.raw --partitions 6 --replication-factor 1` [V binary có; lệnh chưa chạy].

## 3. Producer Python
- `confluent-kafka==2.16.2`: wheel `cp311-manylinux_2_28_aarch64`, cần glibc ≥ 2.28; không có manylinux2014_aarch64. Đã cài được trong container arm64 [V]. Dự phòng thuần Python: `kafka-python==3.0.13`.
```python
from confluent_kafka import Producer
p = Producer({"bootstrap.servers": "broker:19092", "enable.idempotence": True, "acks": "all",
              "linger.ms": 20, "batch.size": 262144, "compression.type": "lz4"})
def send(vehicle_id: str, payload: bytes):
    while True:
        try:
            p.produce("bus.gps.raw", key=vehicle_id.encode(), value=payload); break
        except BufferError:
            p.poll(0.1)
    p.poll(0)
```
- Khóa theo ID xe giữ thứ tự theo xe trong một partition [V]. Gọi `p.flush()` khi kết thúc.

## 4. Spark 4.0.5 Structured Streaming
### 4.1 Image (đã kiểm tra) [V]
- Spark 4.0.5 (27/10/2026), manifest arm64. Trong image: uid `spark`=185; `HOME=/nonexistent`; Java 17.0.20; Python **3.10.12**; `pyspark` ở `/opt/spark/python`; 277 jar, không có Kafka/MariaDB; không có pandas, numpy, pyarrow, pymysql.
- Spark 4.0 yêu cầu Java 17/21, Scala 2.13, Python ≥3.9 [V].
- `spark-sql-kafka-0-10_2.13:4.0.5` có trên Maven, kéo `kafka-clients:3.9.1`. Driver: `mariadb-java-client:3.5.11` (Java 8+, tương thích mọi server MariaDB/MySQL).

### 4.3 spark-submit
```bash
docker run --rm --platform linux/arm64 --network <mạng-compose> \
  -e HOME=/opt/spark/work-dir -v spark-ivy:/opt/spark/work-dir/ivy \
  -v "$PWD/spark:/opt/spark/work-dir/app" -v "$PWD/checkpoints:/opt/spark/work-dir/checkpoints" \
  apache/spark:4.0.5-python3 /opt/spark/bin/spark-submit \
    --packages org.apache.spark:spark-sql-kafka-0-10_2.13:4.0.5,org.mariadb.jdbc:mariadb-java-client:3.5.11 \
    --conf spark.jars.ivy=/opt/spark/work-dir/ivy --master 'local[4]' --driver-memory 2g \
    --conf spark.sql.session.timeZone=Asia/Ho_Chi_Minh --conf spark.driver.extraJavaOptions=-Duser.timezone=Asia/Ho_Chi_Minh \
    --conf spark.sql.ansi.enabled=true --conf spark.sql.shuffle.partitions=8 \
    /opt/spark/work-dir/app/stream_job.py
```
- Named volume có thể thuộc root. Nếu `Permission denied`, chown 185:185 một lần [U].

### 4.4 Đọc, parse, cửa sổ
```python
from pyspark.sql import SparkSession, functions as F, types as T
spark = SparkSession.builder.appName("bus-gps").getOrCreate()
schema = "bus_id INT, trip_id INT, edge_id STRING, ts TIMESTAMP, lat DOUBLE, lon DOUBLE, speed_kmh DOUBLE, heading INT"
raw = (spark.readStream.format("kafka").option("kafka.bootstrap.servers", "broker:19092")
       .option("subscribe", "bus.gps.raw").option("startingOffsets", "latest")
       .option("maxOffsetsPerTrigger", 300000).option("failOnDataLoss", "false").load())
pts = (raw.select(F.from_json(F.col("value").cast("string"), schema).alias("p"))
          .select("p.*").withWatermark("ts", "30 seconds"))
edge_stats = (pts.groupBy(F.window("ts", "10 seconds"), "edge_id")   # "1 minute" cho cửa sổ phút
              .agg(F.count("*").alias("n_points"), F.avg("speed_kmh").alias("avg_speed_kmh")))
```
- Schema hiện không có bảng thống kê theo edge. Cần quyết định: thêm bảng hoặc ghi topic `traffic.edge.stats` [V schema].

### 4.5 Upsert MariaDB
- `DataFrameWriter` JDBC chỉ có append/overwrite. Append thẳng vào `gps_record` gây Duplicate entry trên PK `(bus_id, recorded_at)` [V].
```python
JDBC = ("jdbc:mariadb://host.docker.internal:3306/smart_bus_db"   # [U] thử host.orb.internal
        "?sessionVariables=time_zone='+07:00'&rewriteBatchedStatements=true")  # [U] tên tham số
UPSERT = """INSERT INTO gps_record (bus_id, trip_id, recorded_at, latitude, longitude, speed_kmh, heading)
SELECT bus_id, trip_id, recorded_at, latitude, longitude, speed_kmh, heading FROM gps_stage s
WHERE EXISTS (SELECT 1 FROM bus b WHERE b.bus_id = s.bus_id) AND s.recorded_at <= NOW() + INTERVAL 5 MINUTE
  AND (s.trip_id IS NULL OR EXISTS (SELECT 1 FROM trip t WHERE t.trip_id = s.trip_id AND t.bus_id = s.bus_id))
ON DUPLICATE KEY UPDATE gps_id = gps_id"""

def write_gps(df, batch_id):
    valid = (F.col("ts").isNotNull() & F.col("bus_id").isNotNull()
             & F.col("lat").between(-90, 90) & F.col("lon").between(-180, 180)
             & (F.col("lat") != 0) & (F.col("lon") != 0)
             & F.col("speed_kmh").between(0, 200) & F.col("heading").between(0, 359))
    ok = (df.where(valid)
            .select("bus_id", "trip_id", F.date_trunc("second", "ts").alias("recorded_at"),
                    F.round("lat", 6).alias("latitude"), F.round("lon", 6).alias("longitude"),
                    F.round("speed_kmh", 1).alias("speed_kmh"), "heading"))
    (ok.write.format("jdbc").option("url", JDBC).option("dbtable", "gps_stage")
       .option("user", DB_USER).option("password", DB_PASS)
       .option("driver", "org.mariadb.jdbc.Driver").option("batchsize", 5000)
       .mode("append").save())
    import pymysql   # cài trong image dẫn xuất (4.6)
    conn = pymysql.connect(host="host.docker.internal", user=DB_USER, password=DB_PASS, database="smart_bus_db",
                           init_command="SET time_zone='+07:00'")
    with conn.cursor() as c:
        c.execute(UPSERT); c.execute("DELETE FROM gps_stage")  # gps_stage: không PK, không trigger
    conn.commit(); conn.close()

(pts.writeStream.foreachBatch(write_gps)
    .option("checkpointLocation", "/opt/spark/work-dir/checkpoints/gps")
    .trigger(processingTime="5 seconds").start())
```
- Lọc trước vì `trg_gps_record_before_insert` gọi `SIGNAL` khi bus lạ, trip sai xe, giờ vượt 5 phút hoặc thiếu tọa độ; một dòng lỗi hủy cả câu INSERT [V schema].
- Trigger `BEFORE INSERT` chạy cả với dòng trùng; `AFTER INSERT` (cập nhật `bus_live_location`) không chạy cho dòng bị cập nhật [V chung; U trên 10.4]. ODKU: 1 dòng chèn, 2 dòng cập nhật [V MariaDB KB]; 0 khi không đổi [U].
- `DATETIME` không có giây thập phân: `date_trunc('second')` bắt buộc để khớp PK. Múi giờ: session `+07:00`, JVM và Spark cùng `Asia/Ho_Chi_Minh`.

- Image dẫn xuất: `FROM apache/spark:4.0.5-python3` + `USER root`, `RUN pip3 install pymysql==1.2.4`, `USER spark` (`pip3` 22.0.2 có sẵn; chưa thử [U]). `mariadb` Python connector: không có wheel Linux arm64, chỉ sdist [V].
- Checkpoint trên volume bền; đổi query làm checkpoint không tương thích. Driver 2g, `local[4]`: VM 8 GB chia với Kafka, SUMO, DB [U đo].

## 5. Bẫy phiên bản và arm64
1. `eclipse-sumo` thiếu `libsumo`; thiếu lib X11/GL/expat thì binary SUMO không chạy; `sumo-data` hay timeout [V].
2. `confluent-kafka` aarch64 chỉ có `manylinux_2_28`; `mariadb` Python không có wheel arm64 Linux [V].
3. Spark: `HOME=/nonexistent` làm Ivy lỗi; image là Python 3.10; ANSI bật mặc định làm ép kiểu lỗi fail job [V].
4. Spark 4.3.0 đã phát hành (30/10/2026), giữ 4.0.5 [V tin tức]. MariaDB 10.4 EOL theo kiến thức của tôi (06/2024) [U].

## 6. Chưa xác minh / câu hỏi mở
1. `libsumo.constants`, `getAllSubscriptionResults` trong libsumo: chưa chạy được (pip trong container timeout, đã thôi).
2. Quyền ghi Ivy trên named volume (uid 185); `sessionVariables`, `rewriteBatchedStatements` của Connector/J 3.5.x; số dòng ảnh hưởng ODKU và trigger trên MariaDB 10.4: cần test.
3. Host container gọi XAMPP trên Mac: `host.docker.internal` hay `host.orb.internal`; XAMPP bind địa chỉ nào.
4. Lọc đường nhỏ theo highway; hiệu quả `--tls.guess-signals` ở VN; throughput MariaDB 10.4 (chạy `database/realtime-load-test.sql`, chưa đọc).
5. Bảng thống kê theo edge: thêm bảng hay chỉ ghi Kafka.
6. Container `sh -c pip install` (python:3.11-slim) lần thử đầu có thể còn chạy nền. Tôi không được dừng nó. Bạn kiểm tra `docker ps` rồi `docker stop` nếu cần.

## Nguồn [V]
- SUMO: https://sumo.dlr.de/docs/Libsumo.html | https://sumo.dlr.de/docs/TraCI/Interfacing_TraCI_from_Python.html | https://sumo.dlr.de/docs/Tutorials/PT_from_OpenStreetMap.html | https://sumo.dlr.de/docs/Tools/Trip.html | https://sumo.dlr.de/docs/Networks/Import/OpenStreetMap.html | https://sumo.dlr.de/docs/Simulation/SublaneModel.html
- PyPI/Maven: https://pypi.org/project/eclipse-sumo/1.28.0/#files | https://pypi.org/pypi/libsumo/json | https://pypi.org/pypi/confluent-kafka/json | https://repo1.maven.org/maven2/org/apache/spark/spark-sql-kafka-0-10_2.13/4.0.5/spark-sql-kafka-0-10_2.13-4.0.5.pom
- Kafka: https://kafka.apache.org/blog/2026/02/21/apache-kafka-3.9.2-release-announcement/ | https://raw.githubusercontent.com/apache/kafka/3.9.2/docker/examples/docker-compose-files/single-node/plaintext/docker-compose.yml
- Spark: https://release-catalog.apache.org/spark/4.0.5/index.html | https://spark.apache.org/docs/4.0.0/ | https://spark.apache.org/docs/4.0.0/sql-migration-guide.html
- MariaDB: https://mariadb.com/docs/connectors/mariadb-connector-j/about-mariadb-connector-j | https://mariadb.com/docs/server/reference/sql-statements/data-manipulation/inserting-loading-data/insert-on-duplicate-key-update

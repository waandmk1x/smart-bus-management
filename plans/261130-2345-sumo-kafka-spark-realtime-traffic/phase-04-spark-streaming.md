# Phase 04 - Spark Structured Streaming

## Context Links
- researcher-sumo-kafka-spark-stack.md mục 4 (image, spark-submit, cửa sổ, upsert)
- phase-01 (bảng), phase-03 (hợp đồng message)

## Overview
Priority P1. Status pending. 1 SparkSession, 4 query, ghi DB bằng pymysql trong foreachBatch.

## Key Insights
- Image apache/spark:4.0.5-python3: uid 185, HOME=/nonexistent, Python 3.10, không có jar Kafka -> Dockerfile tải 4 jar từ Maven vào /opt/spark/jars: spark-sql-kafka-0-10_2.13:4.0.5, spark-token-provider-kafka-0-10_2.13:4.0.5, kafka-clients:3.9.1, commons-pool2:2.12.0; `pip install pymysql`. Chạy `spark-submit` không `--packages` (khỏi Ivy).
- Bỏ JDBC (phản biện kiến trúc cũ): dữ liệu sau gộp nhỏ, pymysql đơn giản hơn, không cần bảng staging và jar MariaDB.
- Mỗi xe phát 1 snapshot/s nên trong cửa sổ 10 s: `vehicles = count/10` = số xe TB trên đoạn; `avg_speed` = TB tốc độ các snapshot = tốc độ không gian. Quy ước này phụ thuộc simulator đúng 1 Hz.
- Ghi DB at-least-once: gps ODKU idempotent; live/stats ghi đè theo khóa; ridership có thể đếm trùng khi replay (`ponytail`: thêm bảng batch_id nếu cần exactly-once).

## Requirements
Trigger 2 s cho mọi query. Watermark 10 s (snapshot), output mode update.
1. `edge10`: groupBy window 10 s + edge_id, agg count, avg(speed km/h) -> tính density = vehicles/(length_km x lanes), LOS theo v/free_flow (A>=0,85; B>=0,67; C>=0,50; D>=0,40; E>=0,30; F) bằng dict road_segment nạp lúc khởi động -> upsert traffic_segment_live (chỉ khi window_start mới hơn).
2. `edge60`: window 1 phút + count có điều kiện theo lớp xe -> upsert traffic_segment_stats (ghi đè theo PK); mỗi 5 phút DELETE stats > 6 giờ.
3. `gps`: parse, lọc hợp lệ (bus_id, tọa độ khác 0, speed 0-200, heading 0-359, ts không > 5 phút tương lai), làm tròn giây (`date_trunc`), executemany ODKU `gps_id = gps_id` vào gps_record; nếu lô lỗi -> tách đôi tìm dòng sai, log và bỏ.
4. `scan`: foreachBatch collect, gọi `CALL sp_scan_ticket` từng dòng (autocommit, kết quả đọc bằng cursor), cộng boardings theo (phút, route, stop) cho kết quả accepted -> upsert cộng dồn ridership_stats. Lệch giờ >5 phút/ lỗi SQL: log, bỏ.
- Mỗi batch in 1 dòng JSON metric (batch_id, rows, durationMs.triggerExecution, input rows/s) để script nghiệm thu đọc.

## Architecture
Kafka (3 topic) -> `spark.readStream` (maxOffsetsPerTrigger 100000, failOnDataLoss=false, startingOffsets latest) -> parse from_json -> 4 query -> `foreachBatch` -> kết nối pymysql mở lại mỗi batch (hoặc giữ, reconnect khi lỗi), session `time_zone='+07:00'`. Checkpoint ở volume `spark-checkpoints` (chown 185). Cấu hình: `local[3]`, driver 1,5g, shuffle.partitions 6, timezone Asia/Ho_Chi_Minh, ansi bật (từ chối ép kiểu sai).

## Related Code Files
Tạo: `realtime/streaming/Dockerfile`, `streaming-job.py` (khởi tạo + 4 query), `streaming-parsers.py`, `streaming-db-writers.py`, `streaming-los.py`. compose: service `spark-streaming` (mem_limit 2,5g, depends_on kafka, db, kafka-init).

## Implementation Steps
1. Build image; chạy smoke đọc topic rỗng.
2. Query gps trước (đơn giản nhất), kiểm tra gps_record/bus_live_location.
3. edge10 + LOS; kiểm tra traffic_segment_live.
4. edge60 + purge.
5. scan + ridership.
6. Đo triggerExecution; chỉnh shuffle partitions/driver heap.

## Todo List
- [ ] Dockerfile (4 jar + pymysql), chạy được uid 185
- [ ] gps (lọc + tách lô lỗi)
- [ ] edge10 + LOS
- [ ] edge60 + purge
- [ ] scan + ridership
- [ ] Dòng metric mỗi batch

## Success Criteria
- Với tải peak-am: triggerExecution p95 < 2.000 ms (nhỏ hơn trigger) trong 30 phút, không có batch tích lũy trễ.
- Trễ DB: p95 (traffic_segment_live.updated_at - last_event_at) <= 5 s; gps: p95 (bus_live_location.received_at - recorded_at) <= 5 s.
- Restart job từ checkpoint không lỗi, gps_record không trùng.

## Risk Assessment
- Update mode + watermark phát bản ghi một phần: chỉ upsert đè -> an toàn.
- Cold start JVM chậm (~20-30 s): chấp nhận, dashboard hiển thị "đang khởi động".
- RAM: nếu OOM, giảm snapshot Hz cho xe thường (vẫn 1 Hz cho buýt) hoặc scale.
- Spark local mode không cần cluster; ghi nhận giới hạn: không scale ngang (`ponytail`).

## Security Considerations
- Dùng sim_writer; truy vấn tham số hóa (không ghép chuỗi); lọc dữ liệu từ Kafka trước khi ghi.

## Next Steps
Phase 05 đọc live/stats/ridership.

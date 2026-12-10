# Phase 01 - Hạ tầng compose và bảng mới

## Context Links
- plan.md; `database/schema.sql` (gps_record, bus_live_location, sp_scan_ticket)
- plans/reports/researcher-sumo-kafka-spark-stack.md (mục 2 Kafka, 4.1 image Spark)

## Overview
Priority P1. Status pending. Dựng nền chạy 1 lệnh: Kafka KRaft, MariaDB 10.4 tự nạp schema, 4 bảng mới.

## Key Insights
- Image mariadb:10.4 là arm64 (đã thấy trên sbm-mariadb104). Script trong /docker-entrypoint-initdb.d chạy trên MARIADB_DATABASE [cần xác nhận khi chạy].
- schema.sql tự DROP bảng khi chạy lại: chỉ nạp ở lần init volume trống.
- Kafka: listener nội bộ `kafka:19092`, host `localhost:9092`; heap giới hạn bằng KAFKA_HEAP_OPTS.
- Topic retention 1 giờ để khỏi đầy đĩa.

## Requirements
- Chức năng: `docker compose up -d` lên kafka + db + tạo topic; phpmyadmin ở profile `tools`.
- Phi chức năng: cả stack <= 8 GB; healthcheck cho kafka và db; TZ=Asia/Ho_Chi_Minh, DB `--default-time-zone=+07:00`.
- Tương thích: bảng mới chạy được MariaDB 10.4 và MySQL 8, import được qua phpMyAdmin (không có SELECT trả result set trong file .sql).

## Architecture
Bảng mới (thêm vào cuối mục 1-2 của schema.sql, thêm DROP ở đầu):
- `road_segment(segment_id PK, edge_id UNIQUE, street_name, road_type, length_m, lanes, free_flow_kmh, geometry_json TEXT [[lat,lon],...])`
- `traffic_segment_live(segment_id PK FK, window_start, vehicles, density_per_km_lane, avg_speed_kmh, los CHAR(1), last_event_at, updated_at)` - 1 dòng/đoạn, upsert.
- `traffic_segment_stats(segment_id, window_start, vehicles, avg_speed_kmh, density_per_km_lane, los, veh_moto, veh_car, veh_truck, veh_bus, PK(segment_id, window_start))` - cửa sổ 1 phút, Spark xóa dòng > 6 giờ.
- `ridership_stats(window_start, route_id, stop_id, boardings, PK(window_start, route_id, stop_id))`.
- Users: `sim_writer` (ALL trên DB) cho simulator/spark, `dash_reader` (SELECT) cho dashboard; tạo trong `realtime/db/init-users.sql`.
- Không phân vùng các bảng mới (YAGNI); `ponytail`: nếu stats vượt ~50 triệu dòng thì phân vùng theo ngày như gps_record.

## Related Code Files
Sửa: `database/schema.sql` (thêm 4 bảng + DROP). Tạo: `realtime/docker-compose.yml`, `realtime/.env.example`, `realtime/db/init-users.sql`, `realtime/kafka/create-topics.sh` (dịch vụ one-shot `kafka-init`). Xóa: không.
Topic: `traffic.vehicle.snapshot` 3 partition, `bus.gps` 1, `bus.ticket.scan` 1; replication 1; retention.ms=3600000.

## Implementation Steps
1. Thêm 4 bảng vào schema.sql, chạy lại 2 engine (sbm-mariadb104, sbm-mysql80) kiểm tra lỗi.
2. Chạy `database/realtime-load-test.sql` lại: vẫn 48/48.
3. Viết compose: kafka (CLUSTER_ID cố định), kafka-init, db (volume, my.cnf nhỏ: innodb_buffer_pool_size=256M, event_scheduler=ON), phpmyadmin profile tools.
4. Mount schema.sql + init-users.sql vào initdb theo tên 01-, 02-.
5. `docker compose up -d`, kiểm tra `kafka-topics.sh --list` và `SHOW TABLES`.

## Todo List
- [ ] 4 bảng + DROP trong schema.sql
- [ ] Test 2 engine + phpMyAdmin import
- [ ] compose + topics + users
- [ ] Đo RAM `docker stats` khi chỉ có kafka+db

## Success Criteria
- Lệnh up chạy lần đầu không lỗi; `docker compose ps` 100% healthy trong 60 s.
- realtime-load-test 48/48 trên cả 2 engine sau khi sửa schema.
- kafka + db dùng < 1,8 GB RSS.

## Risk Assessment
- initdb không chạy trên DB đúng: fallback `mysql < schema.sql` trong service init. 
- Trùng cổng 3306/8080: dùng 3307, phpmyadmin 8081.
- Kafka CLUSTER_ID đổi -> lỗi volume: ghi chú xóa volume.

## Security Considerations
- Mật khẩu qua `.env` (không commit; commit `.env.example`). Kafka chỉ bind localhost. dash_reader chỉ SELECT.

## Next Steps
Phase 02 cần db + users để seed.

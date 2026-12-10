# Báo cáo phần Spark Structured Streaming (schema 21 bảng)

## File đã đổi (realtime/streaming/)
- `streaming_job.py` (128 dòng): 4 query `traffic`, `gps`, `scan`, `pax`, mỗi query có checkpoint riêng `${CKPT}/<tên>`. Thêm topic `bus.passenger.count` (biến `TOPIC_PAX`). Message hỏng không làm chết query.
- `streaming_catalog.py`: nạp `SEGMENT JOIN ROAD` (external_ref -> segment_id, length_m, speed_limit NULL = 50, lanes_count). Làm mới mỗi 30 s hoặc sớm (>= 10 s) khi gặp edge lạ. Bỏ cache bus/route/stop.
- `streaming_traffic_state.py`: chỉ còn cửa sổ trượt 10 s (thùng 2 s). Bỏ cửa sổ 1 phút và tập id xe (chỉ phục vụ bảng stats cũ). Thêm đếm bản ghi lớp `bus` trong thùng.
- `streaming_traffic_writers.py`: `write_traffic` upsert MỌI đoạn vào TRAFFIC_STATUS. Bỏ write_stats, decay, purge.
- `streaming_bus_writers.py`: `write_gps`, `write_scan`, `write_pax`; kiểm từng dòng rồi CALL thủ tục.
- `streaming_los.py`: `congestion_level(avg_kmh, speed_limit)` theo r.
- `streaming_db.py`: `fmt()` cắt giây (bỏ tham số frac); giữ `conn`, `is_conn_error`, `retry`, `multi_insert`.
- `Dockerfile`, `log4j2.properties`: không đổi (giữ local[3], driver 1g, MaxMetaspace 160m, MaxDirectMemory 128m).
- Không có file nào bị xóa; code bảng cũ (traffic_segment_live/stats, bus_live_location, gps_record, ridership_stats, road_segment, sp_scan_ticket) đã bỏ hết, grep sạch.

## Định nghĩa chỉ số
- Cửa sổ: trượt 10 s, thùng 2 s, trigger 2 s (như cũ). Mỗi xe phát 1 bản ghi/giây.
- `vehicle_count` = round(số bản ghi trong cửa sổ / 10), INT.
- `active_buses` = round(số bản ghi lớp `bus` / 10), cùng cách tính.
- `avg_speed` (km/h) = tốc độ TB các bản ghi trong cửa sổ x 3,6, làm tròn 1 chữ số, tối đa 999,9.
- `congestion_level`: r = avg_speed (đã làm tròn) / speed_limit; >= 0,5 smooth; >= 0,3 moderate; >= 0,15 heavy; còn lại blocked.
- Đoạn không có xe: avg_speed = speed_limit, smooth, active_buses 0, vehicle_count 0.
- `measured_at`: đoạn có xe = ts mới nhất của đoạn trong cửa sổ; đoạn rỗng = ts mới nhất toàn cục (kẹp <= giờ thật). DATETIME +07:00, cắt giây.
- Upsert: `col = IF(VALUES(measured_at) >= measured_at, VALUES(col), col)`, `measured_at` gán cuối bằng GREATEST. Chạy trên MariaDB 10.4.
- Dòng metric JSON `{"q": <tên query>, "trigger_ms": ...}` giữ nguyên; thêm trường: traffic: segments, with_vehicles, unknown_edge, bad_msg; gps/scan/pax: ok, bad_msg, sql_error, (scan) result_<KẾT QUẢ>.
- Message hỏng: JSON hỏng, thiếu trường bắt buộc, sai kiểu, ts > giờ thật + 1 phút, lat/lon ngoài miền, boarded/alighted < 0, code rỗng/> 32 ký tự -> bỏ và đếm `bad_msg`. Traffic còn lọc e NULL, s ngoài [0,100), ts cách giờ thật > 10 phút trước.
- Lỗi dữ liệu 1 dòng (FK 1452, CHECK 3819/4025, ngoài miền, NULL, SIGNAL): log + đếm `sql_error`, đi tiếp. Lỗi khác (mất DB, deadlock hết lượt thử): raise, query gps/scan/pax chết, container restart, phát lại từ checkpoint (thủ tục idempotent). Traffic vẫn bỏ lô lỗi như cũ (lô sau ghi đè).
- GPS/scan/pax không lọc ts quá cũ (phát lại sau restart hợp lệ); thủ tục tự chống trùng.

## Kiểm thử thật (mariadb:10.4, --lower-case-table-names=1, +07:00, buffer pool 64M; image sbm-t-streaming)
A. Gọi trực tiếp writer, 6 đoạn trong catalog (5 đoạn road 50 km/h + 1 road speed_limit NULL):
- Catalog nạp 6 đoạn (đoạn external_ref NULL bị loại). Mức: 25,0 -> smooth (biên r = 0,5); 24,5 -> moderate; 14,9 -> heavy; 7,4 -> blocked; 40 (limit NULL=50) -> smooth. Đoạn rỗng: 50 / smooth / 0 / 0.
- measured_at từ ts có phần lẻ .900: lưu đúng giây (cắt, không làm tròn lên).
- Phát lại lô cũ hơn 5 s với giá trị khác: e1 vẫn 25,0 smooth 5 xe (không ghi đè). Lô mới hơn 5 s: e1 đổi thành 5,0 blocked, measured_at tiến. Số dòng TRAFFIC_STATUS luôn 6.
- GPS (9 message: 4 hỏng, 2 lỗi FK trip/bus, 3 hợp lệ): GPS_LOG 3 dòng; gửi lại cả lô vẫn 3. Dòng FK chỉ log, các dòng khác vẫn vào. speed < 0 -> NULL.
- Scan (8 message): TK1 (max 1 lượt) quẹt 2 lần cùng ts -> rides_used = 1; gửi lại cả lô vẫn 1; kết quả VALID x3 (gồm trả lại kết quả cũ), TICKET_INACTIVE, INVALID_CODE; TICKET_SCAN 4 dòng, không nhân đôi; trip 999 -> sql_error, đi tiếp.
- Pax (6 message): PASSENGER_LOG 2 dòng; BUS_STATE.passenger_count 6 = (5-1)+2, gửi lại vẫn 6.
B. Job thật (sbm-t-spark-kafka apache/kafka:3.9.2 heap 256m, container job giới hạn 1800m), đẩy bằng kafka-console-producer:
- Snapshot 153 dòng (e1 6 xe gồm 2 bus ở 24,98 km/h; e3 3 moto 10,8 km/h; e4 1 xe 1,8 km/h): e1 25 smooth bus 2 / 6 xe; e3 10,8 heavy / 3 xe; e4 1,8 blocked / 1 xe; e2, e5, eN: 50 smooth 0/0. bad_msg = 3 (không phải JSON, s sai kiểu, ts quá cũ). Metric: `{"q": "traffic", ..., "trigger_ms": 1933}`.
- GPS 7 msg -> ok 3, bad_msg 3, sql_error 1 (FK); GPS_LOG 3, BUS_STATE.speed 30. Scan 6 msg -> VALID 2, INACTIVE 1, INVALID_CODE 1, bad 1, sql_error 1. Pax 5 msg -> ok 2, bad 2, sql_error 1; passenger_count 7 (4+3).
- RAM: job ~502 MiB, kafka ~286 MiB, db 64 MiB. Trigger 2 s: batch 0 gps/scan/pax ~2,3 s (khởi động, có cảnh báo "falling behind" 1 lần), các lô sau 0,6-0,75 s; traffic 153 dòng ~1,9 s (lô đầu có JIT, chưa đo tải 1.500 msg/s).
- Container sbm-t-spark-*, network và image test đã xóa.

## Lưu ý / đề nghị đổi hợp đồng
1. Micro-batch snapshot rỗng thì KHÔNG ghi TRAFFIC_STATUS (không có giờ sự kiện mới). Hệ quả: nếu mô phỏng dừng hẳn, đoạn có xe giữ nguyên số liệu cuối. Dashboard nên dựa vào `measured_at` cũ để coi là stale. Muốn ghi cả khi rỗng thì cần chốt measured_at lấy gì; chưa làm.
2. `realtime/tools/verify-acceptance.py` (phần dashboard/nghiệm thu) vẫn đọc traffic_segment_stats/road_segment trong SQL; chỉ phần đọc log Spark ({"q","trigger_ms"}) còn hợp lệ. Query tên `gps`, `scan` giữ nguyên, có thêm `pax`.
3. Mô phỏng cần truyền đúng `trip_id` có trong TRIP (FK); ngược lại dòng bị bỏ + log. segment_id/next_stop_id null được.
4. sim_writer cần EXECUTE trên 3 thủ tục + SELECT/INSERT/UPDATE trên TRAFFIC_STATUS (theo plan là đủ). Chưa kiểm với user đó (test dùng user toàn quyền trên smart_bus_db).
5. Chưa chạy kiểm restart-replay từ checkpoint Kafka; tính idempotent được kiểm bằng gửi lại cả lô qua writer.

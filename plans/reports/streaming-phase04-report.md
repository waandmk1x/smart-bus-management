# Phase 04 - Spark Streaming: báo cáo

## File (realtime/streaming/)
Dockerfile, log4j2.properties, streaming_job.py (3 query + metric), streaming_traffic_state.py (ghép cửa sổ trên driver),
streaming_traffic_writers.py (live/stats), streaming_bus_writers.py (gps/scan), streaming_catalog.py (cache road_segment/bus/route/stop),
streaming_db.py (pymysql, retry 1213/1205, multi-insert), streaming_los.py, tools/dev-load-generator.py (phát tải giả cho topic dev.*).
Tên module dùng gạch dưới (Python không import được tên có gạch ngang).

## Chạy
`cd realtime && docker compose up -d --build streaming` (CMD trong Dockerfile: spark-submit local[3], driver 1536m, shuffle 6, ANSI mặc định).
Biến tùy chọn: TOPIC_SNAPSHOT/TOPIC_GPS/TOPIC_SCAN, TRIGGER (mặc định "2 seconds"), MAX_OFFSETS_PER_TRIGGER (100000),
STARTING_OFFSETS (latest), CHECKPOINT_DIR. Metric: `docker compose logs -f streaming | grep '^{"q"'`.

## Đo thật (DB/topic dev, host quá tải: load average 15-30 trên 8 CPU do agent khác)
- 10.000 snapshot/s + gps 20 xe/5 s + 10 lượt quẹt/s, 80 s, JVM đã ấm: traffic query nhận ~8,9k msg/s (xử lý được ~12,5k msg/s),
  triggerExecution p50 1,49 s, p95 3,29 s (KHÔNG đạt p95 < 2 s lúc host tranh CPU). gps p95 2,0 s, scan p95 1,76 s.
- Độ trễ (updated_at - last_event_at, traffic_segment_live, 146.000 mẫu): p50 2,32 s, p95 4,19 s, max 4,63 s (đạt <= 5 s).
- GPS (bus_live_location.received_at - recorded_at, độ phân giải 1 s): p95 3 s, max 3 s.
- 3.000 msg/s: trigger p50 ~1,1 s. Cold start JVM + tải cao cùng lúc: batch đầu 4-30 s (nên chạy job trước khi simulator tăng tải).
- Đúng số: 10.000 xe / 2.000 đoạn = 5,0 xe/đoạn ở mọi đoạn; stats veh_moto khớp. GPS 4.053 dòng = 4.053 (bus, giây) khác nhau.
- Restart (docker restart) tiếp tục từ checkpoint (batch 89 -> 90), gps_record không trùng.
- RAM container ~1,6-1,9 GiB / 2,44 GiB.

## Xử lý dòng lỗi
- Spark: from_json hỏng -> NULL -> bị lọc; ts ngoài [-10 phút, +1 phút] bị loại (tránh ts tương lai).
- gps: bus lạ, ts lệch > ±5 phút giờ DB, tọa độ 0/ngoài biên bị bỏ (đếm trong metric drop_*); speed/heading ngoài miền -> NULL;
  trip_id không thuộc xe -> NULL (trigger tự gán). Khử trùng (bus, giây). Chèn lô <= 500 dòng, ODKU gps_id = gps_id, sắp theo bus_id,
  retry 1213/1205; lô vẫn lỗi (SIGNAL/FK/CHECK) thì tách đôi đến dòng đơn, log + bỏ (đã test với bus 9999 chen giữa: 5/6 dòng vào).
- scan: lọc bus/ts/độ dài mã; CALL sp_scan_ticket từng lượt + nextset; lỗi SQL log + bỏ; chỉ 'accepted' cộng ridership (route/stop phải tồn tại).
- Lỗi DB cả batch: log, bỏ batch, job sống (số liệu traffic ghi đè ở batch sau).

## Lệch so với plan
1. 3 query thay vì 4: edge10 + edge60 gộp thành 1 query `traffic` KHÔNG state store. Spark chỉ gộp theo micro-batch (thùng 2 s theo đoạn + tập xe khác nhau theo lớp);
   driver ghép cửa sổ trượt 10 s và cửa sổ 1 phút (TrafficState). Lý do đo được: bản 2 query window+watermark (update mode) chậm hơn, ~1,5-2 s/batch
   và p95 2,3-2,9 s ở 10k msg/s; bản hiện tại 1 lần đọc Kafka, không state store. Hệ quả: state mất khi restart (phút đang chạy ghi thiếu, live hồi sau 10 s);
   không watermark; replay làm đếm trùng bản ghi trong thùng (at-least-once).
2. Cửa sổ live là trượt 10 s (bước 2 s), chốt thùng khi dữ liệu cuối vừa tới: có thể thiếu <= ~1 s dữ liệu (~5% số xe), tốc độ không lệch.
3. veh_* trong stats là số xe khác nhau chính xác (set trên driver), không HLL; không "count có điều kiện".
4. Thêm "decay": mỗi 10 s đặt vehicles=0, density=0, speed NULL, los='A' cho đoạn không cập nhật > 15 s (updated_at/last_event_at giữ nguyên)
   để dashboard không hiện xe ma. Script đo trễ nên lọc vehicles > 0.
5. Checkpoint nằm trong filesystem container (/opt/spark/work-dir/checkpoints): sống qua `docker restart`, mất khi `compose up --force-recreate`
   (startingOffsets=latest nên chấp nhận). Không dùng named volume.
6. pymysql 1.1.1 (plan ghi 1.2.4 theo nghiên cứu; chưa kiểm tra 1.2.4 tồn tại).

## Việc còn mở
- Chưa chạy tích hợp với simulator thật và DB `smart_bus_db` (agent khác seed). Cần: ts của simulator đúng giờ thật, 1 Hz/xe, road_segment.edge_id khớp edge SUMO.
- Mục tiêu p95 trigger < 2 s ở 10k msg/s chưa chứng minh được do host tranh CPU; cần đo lại khi máy rảnh. Nếu vẫn thiếu: TRIGGER=3 seconds (đổi biến môi trường, thêm ~1 s trễ) hoặc giảm tần số snapshot xe thường.
- Success criteria 30 phút chưa chạy (chỉ 60-80 s mỗi lần).
- Không cần đổi compose/schema. Gợi ý: thêm `restart: unless-stopped` cho service streaming; dashboard nên coi row có updated_at cũ > 15 s là "không có xe".
- Dev DB/topic dev.* đã xóa, grant tạm cho sim_writer/dash_reader trên DB dev đã REVOKE.

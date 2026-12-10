# Báo cáo review độc lập: pipeline realtime (SUMO → Kafka → Spark → MariaDB → dashboard)

Phạm vi: `realtime/` (compose, db, kafka, simulation, streaming, dashboard, tools) và 4 bảng thêm vào `database/schema.sql`. Không sửa file nào.
Kiểm chứng: đọc code, `py_compile` (OK, không lỗi cú pháp), `docker logs`/`docker stats`/`docker exec` chỉ đọc, vài SELECT nhẹ bằng root trong container DB. Không restart/ghi DB.
Quan sát lúc review (stack chạy ~4 phút): simulator bước 58-71 ms, lag 0, ~1.380 snapshot/s, 16-18 gps/s, 1-3 scan/s; Spark batch traffic ~1.040 ms / trigger 2.000 ms; 4 kết nối `sim_writer`; không OOM, không restart.

## Tổng quan
Không có lỗi critical. Toán cửa sổ 10 s/1 phút, LOS, upsert theo `window_start`, lọc dòng lỗi trước trigger, `sp_scan_ticket` 1 result set, XSS (toàn bộ qua `textContent`), SQL tham số hóa, cổng chỉ 127.0.0.1 đều đúng. Điểm yếu tập trung ở độ bền khi DB/Kafka chập chờn và vài chỗ cấu hình làm lời hứa trong comment không đúng thực tế.

## CRITICAL
Không có.

## IMPORTANT

### I1. Retention Kafka 1 giờ thực tế không có hiệu lực, đĩa tăng vô hạn
- `realtime/kafka/create-topics.sh:10`, `realtime/docker-compose.yml:31`.
- Đã kiểm chứng trên broker đang chạy: topic `traffic.vehicle.snapshot` có `retention.ms=3600000` nhưng `segment.ms=604800000` (7 ngày), `segment.bytes=1 GiB`. Kafka chỉ xóa segment đã đóng; segment đang ghi không bao giờ bị xóa, mà nó chỉ đóng sau 7 ngày hoặc 1 GiB. Với ~1.400 msg/s dữ liệu tích đến hàng GB trong layer container (không có volume) rồi mới được dọn.
- Hệ quả phụ: backlog replay của Spark sau restart không giới hạn 1 giờ như comment.
- Sửa: thêm `--config segment.ms=600000` vào `create()` (hoặc `KAFKA_LOG_ROLL_MS: 600000` + `KAFKA_LOG_RETENTION_CHECK_INTERVAL_MS: 60000` ở broker). Lưu ý `--if-not-exists` không cập nhật topic đã có, cần `kafka-configs --alter` một lần.

### I2. Mất kết nối DB lúc `arrive` làm trip kẹt `running`, bus bị "nhiễm" trong pool
- `realtime/simulation/sim-bus-lifecycle.py:67-72` (cùng `:101-102`, `:104-106`).
- Kịch bản: UPDATE trip lỗi (DB restart/timeout) → chỉ in log, vẫn `pool.append(bus_id)`. Trip còn `running` nên unique `uq_trip_running_bus` làm mọi INSERT trip sau cho bus đó lỗi (`depart_db_error`, `:55-59`) → xe buýt SUMO lần đó bị `dropped` (không GPS, không vé), bus lại bị trả pool và lần xoay vòng sau lặp lại. Mỗi lần blip DB làm hỏng vĩnh viễn (đến khi restart simulator) 1 bus trong pool 300.
- Sửa: nếu UPDATE lỗi thì giữ `(trip_id, bus_id)` trong danh sách `pending_close`, thử lại ở `reap_missing()` (mỗi 60 s) rồi mới trả bus về pool; hoặc đơn giản hơn: không trả bus nếu UPDATE lỗi.

### I3. DB tạm mất làm vòng mô phỏng thời gian thực bị chặn theo từng sự kiện
- `realtime/simulation/sim-db.py:16,19`, gọi từ `sim-bus-lifecycle.py:51,68` trong vòng chính `run-simulation.py:98,102,119`.
- Mỗi `depart`/`arrive` khi DB không phản hồi chờ `connect_timeout=10 s` (ping reconnect) hoặc `read_timeout=30 s`. Với ~80 bus và vài sự kiện/phút, vòng chính (cũng là luồng phát snapshot) đứng hàng chục giây đến vài phút; lag tích lũy, bảng live ngừng cập nhật dù Kafka/Spark khỏe.
- Sửa: ngắt mạch đơn giản trong `Db`: sau 1 lỗi kết nối, bỏ qua mọi lệnh DB trong 30 s (`self.down_until`), hoặc hạ `connect_timeout` xuống 2 s và `read/write_timeout` 5 s.

### I4. Simulator không có `restart` và không retry khi khởi động
- `realtime/docker-compose.yml` (service `simulator`, không có `restart:`), `run-simulation.py:70`, `sim-db.py:11`.
- `depends_on: service_healthy` chỉ bảo đảm lúc khởi động. Lỗi `pymysql` ở `Db()`/`ensure_seeded`/`BusFleet.__init__`, lỗi fatal của producer idempotent (`KafkaException` từ `produce`, không bắt ở `sim-kafka-producer.py:25`), hay SUMO chết đều dừng container vĩnh viễn; dashboard sẽ báo "Dữ liệu cũ" mãi. `streaming` và `dashboard` đã có `restart: unless-stopped`, simulator thì không.
- Sửa: `restart: unless-stopped` (warm-up chạy lại ~vài chục giây là chấp nhận được); `close_stale()` đã dọn trip dở nên restart an toàn.

### I5. `_insert_gps` coi lỗi kết nối là "dòng lỗi", chia đôi đệ quy rồi bỏ dữ liệu
- `realtime/streaming/streaming_bus_writers.py:23-34`.
- `except pymysql.MySQLError` bắt cả `OperationalError` 2003/2006/2013 (DB restart, mất kết nối). Mỗi nhánh đệ quy lại gọi `conn()`; nếu DB treo/không với tới được (không phải refused) mỗi lần chờ `connect_timeout=10 s`, N dòng → ~2N-1 lần thử → batch gps đứng nhiều phút. Nếu DB bị refused nhanh thì toàn bộ lô bị log "bỏ dòng lỗi" và mất.
- Sửa: chỉ cô lập khi lỗi do dòng dữ liệu (`e.args[0]` ∈ {1644 SIGNAL, 4025 CHECK, 1452 FK, 1264/1265/1366/1292}); các lỗi còn lại `raise` để `batch()` xử lý.

### I6. foreachBatch nuốt exception nên gps/scan mất vĩnh viễn khi DB lỗi
- `realtime/streaming/streaming_job.py:49-58`.
- Comment "số liệu giao thông được ghi đè ở lô sau" đúng cho `traffic` nhưng sai cho `gps` và `scan`: batch lỗi vẫn được Spark commit offset (không ném lại), nên điểm GPS và lượt quẹt của lô đó biến mất, `ridership_stats` thiếu theo. Chấp nhận được cho đồ án nhưng nên ghi rõ "at-most-once khi DB lỗi" trong README (hiện README ghi at-least-once, `README.md:82`).
- Sửa nhẹ: với `gps`/`scan`, nếu lỗi là lỗi kết nối thì `raise` (query chết → container tự restart từ checkpoint, replay lại lô); hoặc giữ nguyên và sửa tài liệu.

### I7. Xử lý 1213/1205 chỉ phủ `multi_insert`
- `realtime/streaming/streaming_db.py:37-46` (retry) so với `streaming_bus_writers.py:86` (`CALL sp_scan_ticket`), `:102` (upsert `ridership_stats`), `streaming_traffic_writers.py:35` (decay UPDATE), `:56` (purge DELETE), `:58` (SELECT trip).
- `sp_scan_ticket` có `SELECT ... FOR UPDATE` trên `ticket` và UPDATE; deadlock/lock wait ở đây chỉ tăng `sql_error` rồi mất lượt quẹt (`:90-93`), không retry. Xác suất thấp vì chỉ 1 writer, nhưng yêu cầu của bạn nhắm đúng chỗ này.
- Sửa: bọc `retry(lambda: cur.execute("CALL ..."))` (lưu ý `fetchone`/`nextset` đặt trong hàm retry) và 2 câu UPDATE/DELETE bằng `retry`.

### I8. Bias mật độ khi simulator không theo kịp thời gian thực hoặc `SIM_SPEED != 1`
- `realtime/simulation/run-simulation.py:111,128-132,141-142`; `streaming/streaming_los.py:18` (`vehicles = count / window_s`).
- `ts` là giờ thật lúc phát, còn số bản ghi/xe/giây thật = số bước mô phỏng/giây thật. Nếu bước > 1 s (máy yếu, governor chưa kịp hạ scale) mỗi xe phát < 1 bản ghi/s → `vehicles`, `density` thấp hơn thực (bước 1,5 s ⇒ -33%). Ngược lại catch-up (lag 0-10 s) phát dồn nhiều bước cùng 1 giây thật ⇒ vượt. `SIM_SPEED=2` nhân đôi số bản ghi/giây thật ⇒ `vehicles` gấp đôi. Hiện tại (bước ~60 ms, lag 0) không xảy ra, nên chỉ đúng với "máy thật ổn định".
- Sửa gọn: gắn `ts = t_anchor + (sim_t - warmup) * 1000 / speed` (đặt lại `t_anchor` khi `lag_resync`) để mỗi bước mô phỏng chiếm đúng 1 s (hoặc `1/speed` s) trên trục `ts`, khi đó đếm/10 luôn đúng bất kể nhịp; hoặc tối thiểu ghi cảnh báo trong README rằng `SIM_SPEED` phải = 1.

### I9. Checkpoint Spark cũ + tạo lại Kafka có thể làm job im lặng không đọc gì (CHƯA kiểm chứng)
- `realtime/streaming/Dockerfile:16` (checkpoint trong layer container), `README.md:69` (hướng dẫn `rm -sf kafka` + `up -d`).
- Kafka không có volume nên recreate đưa offset về 0, trong khi checkpoint của `streaming` (container vẫn giữ nguyên) còn offset lớn. Với `failOnDataLoss=false`, Spark chỉ cảnh báo; theo logic `KafkaOffsetRange` đoạn `until < from` bị bỏ qua cho tới khi offset mới vượt offset cũ ⇒ có thể không có dữ liệu hàng giờ. Tôi chưa chạy thử (bị cấm restart).
- Sửa: hướng dẫn README thêm `docker compose rm -sf streaming` (xóa checkpoint) khi tạo lại Kafka; hoặc đặt `CHECKPOINT_DIR` trong `/tmp` và để container recreate mỗi khi `up --force-recreate`.

### I10. Dashboard không tải lại hình học nếu lần đầu lỗi
- `realtime/dashboard/dashboard.js:32-34,125`.
- Chỉ nhánh "danh sách rỗng" có retry. Nếu `/api/segments` trả 503 (DB đang restart khi mở trang) thì `getJson` ném lỗi → `.catch(console.warn)`, không retry: bản đồ trống vĩnh viễn (số liệu vẫn chạy, nhưng `lines` rỗng) cho tới khi F5.
- Sửa: đưa retry vào `catch`: `.catch(() => setTimeout(() => loadSegments()..., 5000))`.

### I11. RAM Spark còn sát trần
- `realtime/docker-compose.yml:68` (mem_limit 1600m), `streaming/Dockerfile:18` (`--driver-memory 1g`).
- Đo: 862 MiB lúc ~3 phút → 899 MiB lúc ~5 phút (anon 890 MB, `memory.peak` 970 MB), đang tăng ~35 MB/phút. Heap tối đa 1 GiB + metaspace/code cache/direct buffer (Kafka client) ~250-350 MB + tiến trình Python driver ~100-150 MB ⇒ đỉnh ước tính 1,45-1,55 GiB trên trần 1,56 GiB: nguy cơ OOMKilled (exit 137) khi chạy nhiều giờ hoặc khi SIM_SCALE tăng; `restart: unless-stopped` sẽ che lỗi này bằng các lần restart (mất cửa sổ đang tính).
- Sửa: thêm `-XX:MaxMetaspaceSize=160m -XX:MaxDirectMemorySize=128m` vào `spark.driver.extraJavaOptions` (hiện `Dockerfile:21` chỉ có timezone), hoặc hạ heap xuống `768m` (batch chỉ collect vài nghìn dòng); sau ≥30 phút kiểm `docker inspect -f '{{.State.OOMKilled}} {{.RestartCount}}'` và `memory.peak`. Các service khác an toàn: Kafka 380-430/768 MiB, simulator 110/1024 MiB, DB 99/512 MiB, dashboard 12/128 MiB. Kafka dùng ~120-135% CPU liên tục ở 1.400 msg/s (heap 384m làm GC dày): đáng lưu ý trên laptop 4 nhân.

## MINOR

1. Pacing dùng `time.time()`: đồng hồ lùi (NTP sau khi VM thức dậy) làm `lag` âm lớn, `time.sleep(-lag)` ngủ cả lượng lùi (`run-simulation.py:129-142`). Dùng `time.monotonic()` cho pacing (giữ `time.time()` cho `ts`) và chặn `sleep(min(-lag, 1.0))`.
2. `TrafficState.max_ts` không bị kẹp theo giờ hiện tại (`streaming_traffic_state.py:30`): `sane_ts` cho phép ts tới +1 phút; 1 bản ghi như vậy đẩy cửa sổ live tiến 60 s, xóa mọi thùng thật (`:44`) và làm guard `window_start` trong `_LIVE_TAIL` từ chối cập nhật tới ~1 phút. Cùng host nên khó xảy ra; sửa 1 dòng: `self.max_ts = max(self.max_ts, min(last, now_ms))`.
3. `vehicles` có dao động ±1 nhịp (~10%): cửa sổ gồm 5 thùng 2 s, nhưng nếu jitter đẩy tick qua ranh thùng thì cửa sổ chứa 9 hoặc 11 nhịp (`streaming_traffic_state.py:38-52`). Chia cho số giây `ts//1000` khác nhau trong cửa sổ thay vì hằng 10 nếu muốn mượt; chấp nhận được nếu giữ nguyên.
4. Dòng phút hiện tại trong `traffic_segment_stats` ghi dở dang (n tăng dần, `streaming_traffic_state.py:54-60`), nên điểm cuối của `/api/history` thấp giả (`dashboard-queries.py:110-113`) và `verify-acceptance.py:49,63,70` trung bình lẫn 1 phút thiếu (lệch ≤ ~1/15). Loại phút hiện tại: `AND window_start < DATE_FORMAT(NOW(), '%Y-%m-%d %H:%i:00')`. Cũng lưu ý `vehicles` (trung bình đồng thời) và `veh_*` (xe khác nhau) khác ngữ nghĩa, schema đã ghi chú, UI/báo cáo đừng cộng chúng.
5. Simulator chạy root (`simulation/Dockerfile`, không có `USER`); thêm `useradd` + `USER` (cần quyền đọc `/app`). `phpmyadmin:latest` (không ghim bản) với `PMA_USER=root` + `PMA_PASSWORD` tự đăng nhập root cho bất kỳ ai/tiến trình nào chạm `127.0.0.1:8081` (`docker-compose.yml`, profile tools): bỏ `PMA_USER/PMA_PASSWORD` để dùng form đăng nhập và ghim phiên bản.
6. `dashboard/index.html:7,29` tải Leaflet từ unpkg không có SRI và không có CSP; thêm `integrity`+`crossorigin` hoặc đóng gói vào image. `streaming/Dockerfile:6-9` `ADD` jar Maven không kiểm checksum (`ADD --checksum=sha256:...`).
7. `db/init-users.sh:10-13` nội suy mật khẩu vào SQL: mật khẩu chứa `'` hoặc `\` làm hỏng/đổi câu lệnh (chỉ ảnh hưởng người cấu hình, không phải đầu vào ngoài). Hạn chế ký tự trong `.env.example` hoặc dùng `SET PASSWORD` qua biến phiên. `.env.example` mật khẩu mẫu dễ đoán nhưng compose chỉ chặn rỗng; chấp nhận nếu README đã nhắc đổi.
8. `ensure_seeded` chỉ kiểm `road_segment` rỗng (`seed-database.py:69-72`): seed hỏng giữa chừng (sau bước 1) không bao giờ chạy lại, rồi `TicketGen` có thể `IndexError` do `good` rỗng (`sim-ticket-generator.py:29`). Kiểm thêm `COUNT(*) FROM bus WHERE bus_code LIKE 'SIM-%'` và vé `paid`, hoặc gọi thẳng `seed_all` (đã idempotent).
9. `scenario-config.py:46` `--end 86400`: mô phỏng kết thúc sau 24 h giả lập (≈23,75 h thật sau warm-up). Hành vi `libsumo.simulationStep()` sau `--end` chưa kiểm chứng; nếu cần chạy dài, đặt `--end -1` hoặc để cron restart.
10. `gps` có 8 lần `drop_coord` trong 99 batch quan sát (`streaming_bus_writers.py:51`): có xe phát lat/lon không hợp lệ (nguyên nhân chưa rõ, nghi vị trí bus ngay bước depart/arrive). Vô hại vì bị lọc trước DB, nhưng nên lọc tại nguồn (`sim-bus-lifecycle.py:79`: bỏ qua nếu `getPosition` là sentinel, tức tọa độ < -1e8).
11. Dashboard mở ~8 kết nối MariaDB mỗi lần poll (`/api/kpi` gọi `_q` 7 lần, mỗi lần connect + `SET SESSION`; `dashboard-queries.py:25-32,76-107`); `max_connections` đo được là 100. Dùng 1 kết nối cho cả request, và 1 snapshot nhất quán.
12. Code chết/trùng lặp (YAGNI): tập `dropped` chỉ add/discard không đọc (`sim-bus-lifecycle.py:31,45,58,63`); giá trị trả về của `close_stale` (`:35-39`) không dùng; `/api/history` + `Q.history` không có nơi gọi trong `dashboard.js` (`dashboard-server.py:51-56`, `dashboard-queries.py:110-116`); `Catalog.get` trả `self` không dùng (`streaming_catalog.py:36`); comment `esc()` ở `dashboard.js:2` nhắc hàm không tồn tại. Trùng: ánh xạ `stoppingPlaceID→stop_id` ở `sim-bus-lifecycle.py:29` và `seed-database.py:25`; ngưỡng 5 phút ở `streaming_bus_writers.py:11` và 2 chỗ SQL (cố ý, nhưng cần comment liên kết).
13. `sim-bus-lifecycle.py:25` truy vấn `LIKE 'SIM-%%'` không truyền `args` nên `%%` không được pymysql đổi thành `%`; chạy đúng nhờ `LIKE` coi `%%` = `%`. Đổi thành `%` đơn.
14. Phụ: `Bus.phase = hash(vid) % 5` không tái lập giữa các lần chạy do hash ngẫu nhiên của Python (`sim-bus-lifecycle.py:18`); dùng `zlib.crc32` nếu cần kết quả lặp lại.

## Điểm tốt
- Lọc trước DB đủ các luật của trigger (bus lạ, lệch giờ, tọa độ, speed/heading, trip sai xe), có chia đôi lô cô lập dòng lỗi, sắp xếp theo `bus_id` tránh deadlock giữa lô (`streaming_bus_writers.py:46-68`).
- Upsert live có bảo vệ `window_start` đúng thứ tự gán MariaDB; stats ghi đè theo khóa nên restart/replay idempotent về mặt số liệu; `ridership_stats` cộng dồn nhưng được bảo vệ bởi `duplicate` của `sp_scan_ticket`.
- Toán: bin 2 s + `COMPLETE_SLACK_MS` chốt đúng thùng đầy (đã suy luận từ tick 1 Hz: chỉ dùng thùng đủ 2 nhịp), tốc độ trung bình trên bản ghi = trung bình không gian, LOS theo v/v_free, kẹp giá trị chống tràn DECIMAL.
- Bảo mật: không có mật khẩu trong log/image (lỗi pymysql chỉ in `args` không có mật khẩu), SQL tham số hóa (các chỗ nối chuỗi chỉ dùng số nguyên từ DB hoặc hằng), dashboard chỉ `textContent`, static whitelist chống path traversal, `dash_reader` chỉ SELECT, mọi cổng 127.0.0.1, dashboard `nobody`, Spark user 185.
- Mọi file < 200 dòng (trừ `demand-profile.json` là dữ liệu), comment tiếng Việt, tách module gọn.

## Câu hỏi chưa giải quyết
1. I9 cần thử trên môi trường riêng: Spark 4.0.5 xử lý thế nào khi offset checkpoint > latest offset với `failOnDataLoss=false`?
2. Có muốn đổi lời hứa "at-least-once" thành "at-most-once khi DB lỗi" (I6) hay nâng lên at-least-once thật bằng cách ném lỗi?
3. Thời gian chạy mục tiêu của buổi nghiệm thu/demo là bao lâu (I1, I11 phụ thuộc vào đó)?

# Báo cáo review độc lập: schema.sql, data.sql, realtime-load-test.sql

Phạm vi: database/schema.sql (519 dòng), data.sql (179), realtime-load-test.sql (233). Không sửa file nguồn.
Kiểm chứng trên sbm-mariadb104 (10.4.34) và sbm-mysql80 (8.0.46); DB tạm smart_bus_test, smart_bus_u đã xóa (user tạm `sbu` cũng đã xóa).
Ghi chú: các lựa chọn "có chủ ý" (ODKU, từ chối cả lô, RANGE COLUMNS không FK, NOW()/+07:00, vé lượt+tháng, scan chưa phân vùng) không bị báo lại.
Kiểm chứng bổ sung: 6 phiên song song x 120 lô 200 dòng trùng khóa, sắp theo bus_id: không deadlock trên cả hai máy. Hash bcrypt trong data.sql khớp "123456".

## CRITICAL

### C1. XAMPP mặc định là sql_mode không strict -> "từ chối cả lô" và "không đổi NULL thành 0" sụp đổ
- File: schema.sql:19-20 (lời hứa), 250-253 (cột NOT NULL), 256-259 (CHECK); realtime-load-test.sql:110, 117-119 (test chỉ chạy với strict nên không bắt được).
- XAMPP my.ini mặc định: `sql_mode=NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION` (không có STRICT_TRANS_TABLES). Container Docker lại mặc định strict nên 40/40 assert không phản ánh máy nhóm.
- Đã chạy lại cả 3 file trên mariadb 10.4 với sql_mode đó: schema/data/test vẫn "đạt", nhưng:
  - `INSERT INTO gps_record (bus_id,recorded_at,latitude,longitude) VALUES (3, ..., NULL, 105.8), (3, ..., 21, 105.8)` -> thành công, dòng 1 lưu `latitude = 0.000000, longitude = 105.8`. CHECK (0,0) không bắt vì chỉ lat=0. Lô có dòng hỏng KHÔNG bị từ chối, điểm GPS sai vào lịch sử và (nếu mới nhất) vào bus_live_location -> xe nhảy xuống xích đạo.
  - `heading = -5` (cột UNSIGNED) -> lưu 0 im lặng; heading NULL ở lô nhiều dòng cũng bị thay thế bằng 0 trong trường hợp NOT NULL.
  - `recorded_at` NULL trong lô nhiều dòng -> '0000-00-00' lọt vào phân vùng đầu (NO_ZERO_IN_DATE không chặn zero-date đầy đủ).
  - sp_scan_ticket: p_code NULL/dài quá 32 ký tự bị cắt im lặng thay vì lỗi (strict báo 1406, non-strict cắt).
- Cách sửa: (1) đầu schema.sql đặt `SET SESSION sql_mode = CONCAT_WS(',', @@sql_mode, 'STRICT_TRANS_TABLES')` không đủ cho kết nối backend, nên (2) bắt buộc backend: `SET SESSION sql_mode='STRICT_ALL_TABLES,NO_ENGINE_SUBSTITUTION,...'` ở mỗi kết nối pool (mysql2 `pool.on('connection')`), và hướng dẫn nhóm sửa my.ini XAMPP. (3) Phòng thủ thêm trong trigger BEFORE INSERT: `IF NEW.latitude IS NULL OR NEW.longitude IS NULL OR NEW.recorded_at IS NULL THEN SIGNAL ...` (chưa kiểm chứng: cần thử NEW còn NULL ở trigger trên cả hai máy trước khi tin cậy; (2) vẫn là cách chặn chính, và không chặn được heading âm bị cắt thành 0). (4) Thêm 1 lượt chạy realtime-load-test.sql với sql_mode XAMPP và 1 assert theo sql_mode hiện tại.

## IMPORTANT

### I1. wrong_route bị bỏ qua khi xe không có chuyến đang chạy (NULL logic)
- File: schema.sql:480. `v_t_route <> v_route_id` với v_route_id NULL -> NULL -> không khớp -> vé tháng gắn tuyến vẫn 'accepted'. Trong khi dòng 479 dùng `<=>` (từ chối đúng).
- Tái hiện (cả hai máy): vé tháng `route_id=1`, xe 5 không chạy chuyến nào: `CALL sp_scan_ticket('M-R01', 5, NULL)` -> `accepted`, rides_used tăng. Vé tháng "tuyến R01" dùng được trên mọi xe đang đỗ/chưa bấm bắt đầu chuyến.
- Sửa: `WHEN v_t_route IS NOT NULL AND NOT (v_t_route <=> v_route_id) THEN 'wrong_route'` (đồng bộ dòng 479). Thêm test: quẹt vé tháng R01 trên xe 5.

### I2. p_scanned_at do thiết bị gửi không được kiểm tra -> vé hết hạn "accepted"; vé hợp lệ vô hạn
- File: schema.sql:449 (`v_at DEFAULT IFNULL(p_scanned_at, NOW())`), 478, 483-484. GPS có chặn tương lai 5 phút (dòng 341) nhưng quẹt vé không có chặn tương đương.
- Tái hiện: vé EXP-1 hết hạn hôm qua; `CALL sp_scan_ticket('EXP-1', 1, NOW() - INTERVAL 2 DAY)` -> `accepted`. Máy lỗi/giả mạo cũng né được cửa sổ duplicate bằng cách đổi scanned_at.
- Sửa: bỏ hoặc kẹp p_scanned_at: `IF p_scanned_at IS NOT NULL AND ABS(TIMESTAMPDIFF(SECOND, p_scanned_at, NOW())) > 300 THEN SIGNAL ...` (hoặc nếu cần quẹt offline thì dùng cột `received_at` riêng và quy tắc rõ ràng). Nếu giữ offline: hạn dùng phải so với NOW() chứ không so với giờ máy.

### I3. Thủ tục bảo trì phân vùng giữ khóa metadata -> chặn toàn bộ ghi GPS sau 1 transaction đọc dài
- File: schema.sql:406-410 (REORGANIZE), 418-420 (DROP), 390 (không đặt lock_wait_timeout). Mặc định lock_wait_timeout = 86400 (MariaDB) / 31536000 (MySQL 8).
- Đã đo trên MySQL 8: phiên A `START TRANSACTION; SELECT ... FROM gps_record; SLEEP(12)`; phiên B `CALL sp_maintain_gps_partitions(2,3)` chờ MDL; phiên C `INSERT INTO gps_record` bị chặn 9,0 giây (xếp hàng sau ALTER). Với backend đang nhận 40-2000 dòng/s, mọi thiết bị đứng hàng đợi; pool kết nối cạn.
- Sửa: đầu thủ tục `SET SESSION lock_wait_timeout = 5;` rồi bắt lỗi 1205 để thử lại lần sau (event chạy hằng ngày, thất bại 1 lần không sao). Đồng thời khôi phục group_concat_max_len (dòng 390 đang đổi biến phiên của người gọi, làm rò rỉ cấu hình sang kết nối pool), hoặc bỏ GROUP_CONCAT bằng vòng lặp.

### I4. Môi trường MySQL 8 có binlog + user không SUPER: 3 trigger lỗi 1419
- File: schema.sql:333, 353, 371 (CREATE TRIGGER). MySQL 8 bật log_bin mặc định, `log_bin_trust_function_creators=0`.
- Tái hiện (mysql:8.0.46, user có ALL trên DB + EVENT nhưng không SUPER): `ERROR 1419 ... You do not have the SUPER privilege and binary logging is enabled` tại dòng 333, 353, 371. Import `mysql -f` vẫn chạy tiếp và thiếu trigger -> gps_record mất kiểm tra FK tự làm và bus_live_location không cập nhật mà không báo lỗi lớn. phpMyAdmin dừng tại lỗi.
- XAMPP (root, có SUPER) và MariaDB không binlog không bị. Dùng hosting/máy nhóm khác thì bị.
- Sửa: ghi chú đầu schema.sql (cần SUPER, hoặc `SET GLOBAL log_bin_trust_function_creators=1`); cuối schema.sql thêm kiểm tra `SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE()` = 3 để thất bại to tiếng.

### I5. Quy ước chuyến/thời điểm dùng giờ nhận (ingest) thay vì giờ đo -> gán sai chuyến cho dữ liệu đến trễ
- File: schema.sql:344-345 (GPS tự gán trip_id = chuyến đang chạy HIỆN TẠI), 461-462 (quẹt vé lấy chuyến đang chạy HIỆN TẠI dù v_at là giờ quá khứ).
- Kịch bản: xe mất mạng 20 phút, chuyến A kết thúc, chuyến B bắt đầu; bộ đệm GPS gửi lại -> mọi điểm cũ của chuyến A bị gắn trip_id của chuyến B và vé đặt cho chuyến A quẹt trễ bị `wrong_trip`. Quỹ đạo theo chuyến sai.
- Sửa: tìm chuyến theo thời điểm: `WHERE bus_id = ? AND actual_departure_at <= @t AND (actual_arrival_at IS NULL OR actual_arrival_at >= @t)` (cần index (bus_id, actual_departure_at) hoặc dùng idx_trip_bus_departure với cận trên). Hoặc ghi rõ giới hạn trong header nếu thiết bị luôn online.

### I6. Lệch hành vi MariaDB 10.4 và MySQL 8 với phần giây
- File: schema.sql:446 (p_scanned_at DATETIME), 249-253 (recorded_at DATETIME).
- Đã chạy: chuỗi `'2026-11-30 10:00:00.600'` ép vào DATETIME -> MariaDB `10:00:00` (cắt), MySQL `10:00:01` (làm tròn). Backend mysql2 gửi Date có mili giây (`...00.600`): 2 điểm 10:00:00.4 và 10:00:00.6 là 2 giây khác nhau trên MySQL (2 dòng) nhưng cùng giây trên MariaDB (bị coi trùng, 1 dòng); cửa sổ duplicate 10s lệch 1s giữa hai máy; điểm làm tròn lên có thể vượt "+5 phút".
- Sửa: backend cắt về giây trước khi gửi (hoặc `DATE_FORMAT`). Ghi vào quy ước đầu schema.sql. Thêm cũng: mysql2 phải đặt `timezone: '+07:00'` (mặc định 'local'); nếu Node chạy UTC thì Date bị đổi 7 giờ lệch so với DB +07:00 và p_scanned_at/recorded_at lệch -> 'expired' hàng loạt. Header mới chỉ nhắc `SET time_zone`.

## MINOR

- M1. ticket_code so sánh không phân biệt hoa thường (utf8mb4_unicode_ci): schema.sql:192, 210. Đã chạy: vé `M-R01` quẹt bằng `'m-r01'` -> accepted. Mã "backend sinh ngẫu nhiên" mất entropy và 'ß'='ss', dấu cách cuối bị bỏ qua. Sửa: `ticket_code VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin` (cũng thu nhỏ index); `scanned_code` tương tự.
- M2. UNIQUE (trip_id, seat_number) vẫn giữ ghế khi vé `cancelled`: schema.sql:211. Hủy vé xong không bán lại được ghế đó (lỗi 1062). Sửa: cột sinh `active_seat = IF(status<>'cancelled', seat_number, NULL)` rồi UNIQUE trên (trip_id, active_seat), hoặc xóa seat_number khi hủy.
- M3. trigger trip chỉ BEFORE UPDATE: schema.sql:371-380. INSERT trực tiếp chuyến `status='running'`/`completed` (như data.sql:96-100) không tự ghi actual_departure_at/arrival; backend insert thẳng sẽ thiếu giờ thực tế -> delay_minutes NULL. Sửa: thêm trigger BEFORE INSERT cùng logic, hoặc ghi rõ "luôn tạo 'scheduled' rồi UPDATE".
- M4. sp_generate_trips không lọc xe/tài xế `status <> 'active'` và không dò chuyến chồng giờ cùng xe: schema.sql:428-438. Gán xe `maintenance` vào schedule vẫn sinh chuyến. Sửa: JOIN bus b ON b.status='active' (và driver) hoặc cảnh báo. ROW_COUNT() (dòng 439): mysql2 bật CLIENT_FOUND_ROWS mặc định nên dòng trùng "không đổi" có thể được tính 1, `trips_created` đếm quá (chưa kiểm chứng bằng mysql2, kiểm chứng bằng cách so COUNT trước/sau như test dòng 133-135).
- M5. 2 lời gọi sp_maintain_gps_partitions song song (event + backend khởi động) có thể cùng đọc v_next rồi cùng REORGANIZE, lần 2 lỗi 1517/1493 (schema.sql:385-423). Sửa: `IF GET_LOCK('sbm_gps_partitions', 0) = 0 THEN LEAVE ...`.
- M6. event_scheduler mặc định OFF trên XAMPP/MariaDB 10.4 (xác nhận trên container: OFF). Nếu backend chỉ gọi thủ tục "lúc khởi động" (schema.sql:512-514) và chạy liên tục > 3 ngày, dữ liệu đổ vào pmax, lần REORGANIZE sau phải ghi lại toàn bộ pmax dưới khóa độc quyền (cùng cơ chế I3). Sửa: backend gọi định kỳ (setInterval hằng giờ) chứ không chỉ khi khởi động; có thể tăng p_future_days lên 7.
- M7. Backlog quá khứ vào phân vùng đầu tiên: điểm GPS cũ hơn p(hôm nay-7) rơi vào phân vùng ngày cũ nhất và bị xóa cùng nó (đúng ý) nhưng trong lúc tồn tại làm lệch thống kê "7 ngày". Chỉ ghi chú.
- M8. Hướng dẫn cho backend chưa nói lô GPS phải sắp theo bus_id (chỉ có ở comment realtime-load-test.sql:62-63). Đã kiểm chứng 6 phiên song song với lô sắp xếp: không deadlock; thiếu hướng dẫn thì gateway tự do dễ gặp 1213. Thêm 2 dòng vào header schema.sql và nói backend phải thử lại 1213/1205 (sp_scan_ticket ROLLBACK + RESIGNAL, dòng 455).
- M9. Frontend (index.html:208-320) dùng tên trường khác cột DB: `capacity` vs `seating_capacity`, `start_point/end_point` vs `starting_point/ending_point`, `phone` vs `phone_number`, `license_number` vs `driving_license_number`, trip `departure_time` vs `scheduled_departure_at`, ticket `price` vs `original_price` (+ `final_price` cột sinh), gps `speed` vs `speed_kmh`. Header schema.sql:18 chỉ nhắc alias `id`. Backend phải ánh xạ đủ các tên này; ticket form còn thiếu 'cancelled' và bắt buộc trip_id trong khi DB cho phép NULL.
- M10. data.sql hằng số ngày cố định: bus 2 `registration_expiry_date` 2026-12-31 (data.sql:33), tài xế 6 hết hạn 2026-12-31 (dòng 28), bus 6 2026-08-31 (dòng 37) đã quá hạn so với hôm nay (2026-11-30). Dữ liệu mẫu sẽ "cũ" dần; dùng `CURDATE() + INTERVAL ... DAY`.
- M11. data.sql mật khẩu mẫu "123456" cho admin (dòng 5, 11-13): cần cảnh báo "đổi trước khi triển khai"; không có cơ chế buộc đổi.
- M12. Dữ liệu mẫu quanh giờ chạy: chuyến theo lịch hôm nay có giờ chạy chồng lên 3 chuyến 'running' chèn tay (data.sql:96-100) nếu nạp lúc 06:05 (xe 1 có chuyến 'scheduled' 06:00 và 'running' bắt đầu 05:40). Không vỡ ràng buộc (UNIQUE chỉ xét 'running'), chỉ hiển thị trùng. Gần nửa đêm, mọi mốc NOW() - X lùi sang ngày hôm qua nhưng phân vùng -7 ngày có sẵn nên không lỗi (đã xác nhận logic; phiên thử chạy lúc 23:0x). Đầu tháng: không có phép tính theo tháng, không ảnh hưởng.

## Đã xem xét, không có lỗi
- Thứ tự điều kiện CASE (schema.sql:474-487) và NULL của valid_to/max_rides đúng; v_at NULL không xảy ra vì IFNULL.
- RR trong sp_scan_ticket: snapshot được lập ở lần đọc không khóa đầu tiên (EXISTS dòng 481), tức SAU khi giành khóa FOR UPDATE nên thấy lượt accepted vừa commit của phiên trước. Không race.
- Upsert bus_live_location: thứ tự gán trái-phải đúng (recorded_at cuối); điểm trễ không ghi đè; điểm bằng nhau không xảy ra do PK.
- sp_maintain_gps_partitions: biên ngày (p<D> < D+1), keep=7 giữ 8 ngày, chạy lại qua nửa đêm +1 tạo p+4 và bỏ p-7 (số phân vùng không đổi nên assert `@parts` dòng 210 không vỡ khi qua nửa đêm), pmax luôn còn nên không bao giờ drop hết.
- sp_generate_trips: DAYOFWEEK/ELT đúng, chuyến qua đêm đúng, chạy lại không trùng.
- Index: không thấy index thừa đáng kể; idx_gps_id tốn 1 index phụ + tra cứu theo gps_id quét tất cả phân vùng (~11), chấp nhận được.

## Câu hỏi chưa giải quyết
- Máy nhóm có thực sự dùng my.ini mặc định XAMPP (không strict)? Nếu có, C1 là việc phải làm trước khi chạy backend.
- Có cần quẹt vé offline (p_scanned_at quá khứ)? Quyết định này chi phối cách sửa I2 và I5.
- Backend có chạy chung máy Windows XAMPP với DB không (ảnh hưởng timezone của Node, I6)?

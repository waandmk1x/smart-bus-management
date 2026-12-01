# Phase 01 - Viết lại database/schema.sql

## Context Links
- Schema cũ: `database/schema.sql`; hợp đồng frontend: `frontend/index.html` (`tabConfig`, dòng ~203-367); `frontend/login.html`.

## Overview
- Priority: P1. Status: pending. Effort: 6h.
- Một file schema.sql import được bằng phpMyAdmin/mysql client, chạy trên MariaDB 10.4 và MySQL 8.0.

## Key Insights
- Phân vùng RANGE yêu cầu cột phân vùng nằm trong MỌI khóa UNIQUE/PK -> PK (bus_id, recorded_at) thỏa; `gps_id` chỉ là KEY thường (AUTO_INCREMENT chỉ cần là cột đầu của một index).
- Bảng phân vùng không có FK (cả chiều đi lẫn đến) -> kiểm tra bằng trigger.
- Cột nền của cột sinh (trip.bus_id, driver_id, status) cấm FK `SET NULL/CASCADE` -> dùng RESTRICT, tài xế/xe "xóa mềm" bằng status.
- INSERT IGNORE biến mọi lỗi (CHECK, ENUM, SIGNAL) thành warning và bỏ dòng im lặng; không dùng làm dedup.
- Không CREATE FUNCTION: MySQL 8 bật binlog mặc định đòi DETERMINISTIC/SUPER. Trigger/event/procedure thì ổn khi import bằng root.
- MEMORY engine cho bus_live_location bị loại (mất dữ liệu khi restart, khóa cả bảng); InnoDB 1 dòng/xe là đủ.

## Requirements
- Chức năng: 16 bảng (giữ 13 bảng cũ + app_user, schedule, bus_live_location); PK `<entity>_id` AUTO_INCREMENT; ENUM theo frontend, mở rộng thêm giá trị nội bộ (trip `completed`, ticket `used`/`cancelled`).
- Phi chức năng: tương thích 10.4 + 8.0, utf8mb4_unicode_ci khai báo tường minh ở DATABASE và từng bảng, chạy lại nhiều lần không lỗi (DROP ... IF EXISTS, tắt FK_CHECKS khi drop).

## Architecture
Luồng GPS: thiết bị -> backend gom lô -> `INSERT ... ON DUPLICATE KEY UPDATE bus_id=bus_id` vào gps_record
-> BEFORE INSERT trigger: (a) bus tồn tại và không `inactive`, nếu không SIGNAL; (b) `recorded_at` <= giờ VN + 5 phút và >= giờ VN - 1 ngày, nếu không SIGNAL; (c) trip_id NULL thì gán chuyến đang chạy của xe (tra `running_bus_id`)
-> AFTER INSERT trigger: upsert bus_live_location, chỉ cập nhật khi `recorded_at` mới >= cũ; mọi cột gán trước, `recorded_at` gán CUỐI; `received_at` = giờ VN lúc nhận.
Online = `received_at` trong 60 s (đồng hồ server, không tin đồng hồ thiết bị).

Chi tiết từng bảng (khác/đáng chú ý):
- app_user: username UNIQUE, password_hash VARCHAR(255) (bcrypt), role ENUM(admin,moderator,passenger). passenger.user_id UNIQUE NULL FK.
- bus: UNIQUE bus_code, license_plate; CHECK capacity > 0. driver: UNIQUE phone, license_number.
- route: UNIQUE route_code; CHECK distance_km >= 0. bus_stop: CHECK lat -90..90, lng -180..180.
- route_stop: PK (route_id, direction, stop_order), KEY(stop_id); KHÔNG unique theo stop (tuyến vòng đi qua 1 trạm 2 lần).
- schedule: route_id, bus_id NULL, driver_id NULL, departure_time TIME, arrival_time TIME, status active/inactive. Chuyến qua đêm: arrival < departure -> cộng 1 ngày khi sinh chuyến.
- trip: scheduled/actual departure+arrival (DATETIME), status ENUM(scheduled,running,completed,cancelled), bus_id NOT NULL, `running_bus_id`/`running_driver_id` STORED + UNIQUE, `delay_minutes` VIRTUAL, UNIQUE(schedule_id, scheduled_departure_at).
- ticket: ticket_code UNIQUE, seat_number, ticket_type, original_price, discount_rate, final_price (frontend `price`), payment_method, payment_time, status ENUM(unpaid,paid,used,cancelled); UNIQUE(trip_id, seat_number) (hủy vé -> đặt seat NULL).
- ticket_scan_record: ticket_id NULL (mã không tồn tại), scanned_code, bus_id, trip_id, scanned_at, result ENUM(ok,duplicate,already_used,not_found,unpaid,cancelled,wrong_trip,no_active_trip); KEY(ticket_id, scanned_at).
- gps_record: PK (bus_id, recorded_at DATETIME(0)), gps_id BIGINT AUTO_INCREMENT + KEY, trip_id NULL, latitude/longitude DECIMAL(9,6), speed DECIMAL(5,1); CHECK tọa độ, speed 0..150. Không cột received_at (đã có ở live). Không index trip_id (quỹ đạo tra theo bus + khoảng thời gian của chuyến).
- gps_record khởi tạo CHỈ với 1 partition `p_max VALUES LESS THAN MAXVALUE`; mọi ngày do sp_maintain_gps_partitions tạo bằng REORGANIZE PARTITION p_max (tên partition `pYYYYMMDD`).
- sp_maintain_gps_partitions(keep_days, future_days): dùng PREPARE/EXECUTE; chỉ thêm ngày còn thiếu; DROP PARTITION ngày < hôm nay - keep_days. EVENT ev_gps_maintain chạy hằng ngày; schema.sql gọi 1 lần ở cuối. Nếu event_scheduler tắt dữ liệu vẫn vào p_max (không mất), backend gọi procedure khi khởi động.
- sp_generate_trips(date): INSERT ... SELECT từ schedule active có bus_id, ON DUPLICATE KEY no-op.
- sp_scan_ticket(code, bus_id, scanned_at): START TRANSACTION; SELECT ... FOR UPDATE theo ticket_code; xác định kết quả (chuyến đang chạy của bus = ticket.trip_id; status=paid -> đổi thành used; used + cùng xe + trong N=10 s -> duplicate, ngược lại already_used); INSERT log; COMMIT; kết thúc bằng SELECT result. Từ chối KHÔNG rollback. EXIT HANDLER cho SQLEXCEPTION: ROLLBACK + RESIGNAL.
- v_bus_realtime: `SQL SECURITY INVOKER`, JOIN live + bus + trip + route, cột `is_online`.

## Related Code Files
- Sửa: `database/schema.sql` (viết lại hoàn toàn). Tạo/xóa khác: không.

## Implementation Steps
1. Dựng Docker mariadb:10.4 (+ mysql:8.0) rỗng; tạo DB utf8mb4_unicode_ci.
2. Viết bảng theo thứ tự phụ thuộc, FK bằng RESTRICT mặc định; thêm CHECK/UNIQUE như trên.
3. Viết gps_record + trigger; chạy thử 3 insert tay (hợp lệ, trùng, xe lạ).
4. Viết procedure/event/view; bọc DELIMITER; không DEFINER.
5. Import thử bằng phpMyAdmin (giao diện XAMPP thật) ít nhất một lần.
6. Import lần 2 liên tiếp để xác nhận idempotent.

## Todo List
- [ ] 16 bảng + khóa + CHECK
- [ ] 2 trigger GPS (kiểm tra, upsert live)
- [ ] sp_maintain_gps_partitions + event + lời gọi cuối file
- [ ] sp_generate_trips, sp_scan_ticket
- [ ] v_bus_realtime
- [ ] Import sạch trên 10.4 và 8.0, import 2 lần

## Success Criteria
- Import không lỗi/không warning nghiêm trọng trên cả hai engine, và qua phpMyAdmin.
- `SHOW CREATE TABLE gps_record` có phân vùng ngày + p_max; `information_schema.PARTITIONS` có (future_days + keep_days + 1) partition.
- Phase 3 pass.

## Risk Assessment
- Cú pháp STORED/VIRTUAL, CHECK trong bảng phân vùng, SIGNAL trong trigger dưới INSERT ON DUPLICATE: phải verify thực tế trên 10.4 (đây là chỗ dễ vỡ nhất) -> làm bước 3 sớm.
- REORGANIZE/DROP PARTITION cần metadata lock; chạy khi tải thấp (event 03:00), bắt buộc không giữ transaction dài.
- Trip kẹt `running` làm chuyến sau của xe không bật được (UNIQUE): backend phải đóng chuyến cũ trong cùng transaction khi start.
- Tải ghi lô theo thứ tự bus_id lộn xộn có thể gây deadlock 1213 trên bus_live_location -> backend sắp xếp lô theo bus_id và retry.

## Security Considerations
- password_hash chỉ bcrypt; không lưu mật khẩu rõ. Tài khoản app dùng user MySQL riêng chỉ có SELECT/INSERT/UPDATE/DELETE + EXECUTE (không DDL/EVENT).
- Mọi giá trị vào qua tham số `?` của mysql2; tên bảng/cột lấy từ whitelist.

## Next Steps
- Phase 2 cần schema; phase 3 cần cả hai.

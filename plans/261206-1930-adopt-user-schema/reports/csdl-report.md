# Báo cáo phần CSDL (schema 21 bảng của người dùng)

## Việc cần lead làm (chặn 100% PASS)
**Áp [SỬA 11] vào `database/schema.sql`.** Tôi tìm ra lỗi thật trong chính `csdl.sql` của người dùng (lệnh UPDATE trong `sp_validate_and_scan_ticket`):
MariaDB/MySQL gán cột từ trái sang phải nên `status = IF(... (rides_used + 1) >= max_rides ...)` đứng sau `rides_used = rides_used + 1` bị cộng 2 lần; vé N lượt (N>=2) bị khóa sau N-1 lượt.
Bằng chứng: 4 lần quẹt vé 3 lượt cho `VALID, VALID, TICKET_INACTIVE, TICKET_INACTIVE` (gốc) trên cả MariaDB 10.4 và MySQL 8.0.
Tôi KHÔNG tự sửa `schema.sql` (lỗi này nằm ngoài 10 chỗ sửa của lead, và lệnh sửa bị hệ thống chặn). Vá đúng 2 dòng (hiện ở dòng 590-591), đổi thứ tự:
```sql
        UPDATE TICKET
        SET status = IF(max_rides IS NOT NULL AND (rides_used + 1) >= max_rides, 'inactive', status),
            rides_used = rides_used + 1
        WHERE ticket_id = v_ticket_id;
```
(thêm chú thích `-- [SỬA 11] ...` phía trên; câu chữ gợi ý nằm trong `ghi-chu-thay-doi-schema.md`). Ghi chú đã viết sẵn mục [SỬA 11] như thể đã áp. Chưa áp thì bộ test báo đúng 1 FAIL ("cùng giờ nhưng KHÁC xe... 2|inactive, mong đợi 3|inactive"); áp rồi thì 74/74 PASS.
Bản đã vá thử nằm ở scratchpad `csdl/schema-patched.sql` (diff chỉ 2 dòng).

## File đã đổi
- `database/data.sql` (viết lại, 675 dòng, 47 KB): 21 bảng đều có dữ liệu; Cầu Giấy - Xuân Thủy, tuyến 32 (8 trạm/chiều) và 34 (4 trạm/chiều), 22 trạm, 10 đoạn, biển 29B-xxx.xx, SĐT 09...; lịch sử 10 ngày (60 chuyến, 364 dòng PASSENGER_LOG) + 6 chuyến hôm nay + 2 chuyến đang chạy (GPS, BUS_STATE, quẹt vé khớp nhau). Ngày giờ theo CURDATE()/NOW(). Cuối file `CALL sp_generate_crowd_predictions(CURDATE())` -> 96 dòng dự báo, 40 dòng khác 0. Không SELECT, chỉ 1 CALL không trả result set. `external_ref` để NULL.
- `database/realtime-load-test.sql` (viết lại, ~380 dòng): 74 test; 2 hàm, 4 thủ tục, từng [SỬA], CHECK/UNIQUE, tải 20.000 GPS + 5.000 quẹt; tự tạo/tự xóa dữ liệu mã >= 9000; dọn helper cuối file; có FAIL thì kết thúc bằng lỗi (mã thoát != 0).
- `database/ghi-chu-thay-doi-schema.md` (mới, bắt buộc): 11 chỗ sửa, thay đổi không đụng nội dung, cách hiểu đã chọn, phần chỉ có ở realtime, 15 khuyến nghị không sửa, kết quả kiểm thử, cách import.
- `realtime/db/init-users.sh`: dash_reader thêm EXECUTE ON FUNCTION 2 hàm; SỬA LỖI: `set -euo pipefail` bị entrypoint `source` nên `set -u` rò ra và entrypoint chết ("$1: unbound variable") khi có file init thứ 03. Đổi thành `set -eo pipefail` + kiểm tra mật khẩu tường minh.
- `realtime/db/realtime-events.sql` (mới): `ev_bus_signal_status` (10 s, chỉ UPDATE dòng cần đổi, có chiều về online), `ev_crowd_forecast` (10 phút). DROP+CREATE nên chạy lại an toàn. Có `SET time_zone='+07:00'` (xem ghi chú dưới).
- `realtime/docker-compose.yml` (chỉ service `db`): thêm `--lower-case-table-names=1`, mount `realtime-events.sql` thành `/docker-entrypoint-initdb.d/03-realtime-events.sql`.
- `database/schema.sql`: KHÔNG sửa.

## Kết quả test (số thật đã chạy)
- Import `schema.sql` + `data.sql`: OK ở cả 8 tổ hợp (MariaDB 10.4.34 / MySQL 8.0.46) x (lctn 0, 1) x (sql_mode XAMPP `NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION`, strict mặc định). 21 bảng, 6 routine.
- `realtime-load-test.sql` với schema đã vá [SỬA 11]: **74 PASS, 0 FAIL x 8 tổ hợp**. Cũng 74 PASS khi DB đã nạp `data.sql` (dữ liệu mẫu còn nguyên). Với `schema.sql` chưa vá: 73 PASS, 1 FAIL.
- Tải (1 kết nối, autocommit, chạy tuần tự, buffer pool 64M, ổ Docker Mac): ingest GPS 20.000 lần: MariaDB 43-44,5 s (450-465 lần/s); MySQL 96-104 s (193-208 lần/s). Quẹt vé 5.000 lần: MariaDB 8,1-12,0 s (416-615 lần/s); MySQL 17,0-18,2 s (275-294 lần/s). Tải thật dự kiến ~40 gói GPS/s nên dư.
- Tranh chấp FOR UPDATE (10 phiên mysql thật song song x 40 vòng, mỗi phiên 1 scanned_at khác nhau):
  - Bản đã sửa, max_rides=1 và 3, cả 2 engine: 40/40 vòng đúng (VALID = max_rides, rides_used = max_rides), 0 lỗi SQL.
  - Bản GỐC max_rides=1: số VALID mỗi vòng = 1 (CHECK cứu, không cấp quá lượt) NHƯNG phiên đến sau bị lỗi SQL 4025/3819 thay vì kết quả sạch và không ghi TICKET_SCAN: 24 phiên lỗi (MariaDB), 344 (MySQL) trong 400 phiên.
  - Bản GỐC max_rides=3 MariaDB: chỉ 14/40 vòng đúng (tổng VALID 94/120) do lỗi [SỬA 11]; MySQL 3 VALID/vòng nhưng 280 phiên lỗi.
  - Lưu ý trung thực: bản gốc KHÔNG cho double-VALID, vì CHECK `rides_used <= max_rides` chặn. "Sai" của bản gốc là lỗi SQL + mất dòng quẹt + [SỬA 11], không phải cấp thừa lượt.
  - Chi tiết lệnh và bảng kết quả: mục 6.3 của `database/ghi-chu-thay-doi-schema.md`.
- Môi trường realtime (container `mariadb:10.4` riêng, đúng 3 file init, mật khẩu thử): đăng nhập 2 user OK; dash_reader gọi được fn_get_crowd_level và fn_calc_final_ticket_price, INSERT/UPDATE bị 1142, CALL sp_* bị 1370; SHOW EVENTS thấy 2 event ENABLED; BUS_STATE cũ 30 s -> estimated, cũ 5 phút -> offline, mới lại -> online (mỗi lần sau 11 s). Chạy lại realtime-events.sql 2 lần OK.
- Đã xóa mọi container `sbm-t-db-*`. Script tạm ở scratchpad `csdl/` (imp.sh, runtest.sh, race-inner.sh, gen_data.py sinh data.sql), không thêm file nào vào repo ngoài danh sách.

## Phát hiện cho các phần khác / đề nghị đổi hợp đồng
1. **[SỬA 11]** như trên (bổ sung hợp đồng: `sp_validate_and_scan_ticket` đổi thứ tự gán, chữ ký giữ nguyên). Không ảnh hưởng mô phỏng/Spark.
2. **Múi giờ event:** event ghi nhớ múi giờ của phiên tạo. Server tạm của entrypoint chạy `--default-time-zone=SYSTEM` (UTC nếu service db thiếu `TZ`) nên NOW() trong event lệch 7 giờ so với updated_at (+07:00) và signal_status không bao giờ đổi. Đã chặn bằng `SET time_zone='+07:00'` trong realtime-events.sql; compose vẫn nên giữ `TZ: Asia/Ho_Chi_Minh` cho service db (đang có).
3. **Mô phỏng/Spark:** `sp_record_passenger_count` chỉ cộng vào BUS_STATE.passenger_count nếu xe đã có dòng BUS_STATE (cần gói GPS đầu tiên trước). Gửi `bus.gps` trước `bus.passenger.count` của xe.
4. **Dự báo tự trộn dữ liệu hôm nay:** `sp_generate_crowd_predictions(CURDATE())` đọc PASSENGER_LOG không có cận trên, nên số khách đang đếm hôm nay lọt vào trung bình (khuyến nghị 11 trong ghi chú, chưa sửa). Với mô phỏng chạy liên tục, dự báo sẽ dần bám số thực tế của chính ngày đó. Cần biết nếu dashboard so sánh dự báo với thực tế.
5. **Event chạy lần đầu ngay khi tạo** (EVERY không STARTS), nên lúc init forecast chạy trên DB trống: vô hại. Dự báo thật chỉ có sau khi simulator tạo TRIP và sau chu kỳ 10 phút kế.
6. **Sự khác biệt lctn:** với lctn=0 (Linux mặc định) tên bảng phân biệt hoa/thường; data.sql và test đều dùng tên HOA nên chạy cả 2. Code Spark/dashboard nếu viết thường chỉ chạy được khi compose giữ `--lower-case-table-names=1`.

## Câu hỏi chưa có đáp
- Lead có muốn [SỬA 11] vào schema.sql không? (khuyến nghị: có; nếu không thì phải sửa test và bỏ mục [SỬA 11] trong ghi chú.)

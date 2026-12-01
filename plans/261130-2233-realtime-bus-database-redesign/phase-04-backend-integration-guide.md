# Phase 04 - Hướng dẫn tích hợp backend/frontend

## Context Links
- `backend/package.json`, `backend/.env.example` (PORT=8888, DB_NAME=smart_bus_db), `frontend/index.html`, `frontend/login.html`.

## Overview
- Priority: P2. Status: pending. Effort: 2h. Tài liệu ngắn cho người viết server.js; không sửa mã trong plan này.

## Key Insights
- DB không tự đẩy dữ liệu realtime: backend poll `v_bus_realtime` 1-2 s rồi phát SSE/WebSocket cho bản đồ; 200 dòng nên không cần index thêm.
- Dùng `mysql2` pool với `dateStrings: true` và chạy `SET time_zone = '+07:00'` khi mở mỗi kết nối: trigger/thủ tục và `DEFAULT CURRENT_TIMESTAMP` đều dùng NOW() theo giờ phiên (quyết định khi cài đặt: một quy ước duy nhất thay cho `UTC_TIMESTAMP()+7h`).
- Backend thiếu bcrypt: cần thêm `bcryptjs` cho /api/login. Hash mẫu trong data.sql là bcrypt `$2b$`, mật khẩu `123456`.

## Requirements
- Bảng ánh xạ tab -> bảng (whitelist cột; đọc thì alias về tên frontend, ghi thì map ngược):

| Tab / API | Bảng | Frontend -> DB |
|---|---|---|
| buses | bus | id->bus_id, capacity->seating_capacity; bus_code, license_plate, status giữ nguyên |
| routes | route | id->route_id, start_point->starting_point, end_point->ending_point; route_code, route_name, distance_km giữ nguyên |
| stops | bus_stop | id->stop_id; stop_name, address, latitude, longitude giữ nguyên |
| drivers | driver | id->driver_id, phone->phone_number, license_number->driving_license_number; full_name, status giữ nguyên |
| schedules | schedule | id->schedule_id; route_id, bus_id, driver_id, departure_time, arrival_time giữ nguyên |
| trips | trip | id->trip_id, departure_time->scheduled_departure_at, arrival_time->scheduled_arrival_at; status có thêm `completed` |
| tickets | ticket | id->ticket_id, price->original_price (hiển thị final_price); backend tự sinh ticket_code ngẫu nhiên (crypto) |
| gps | gps_record | id->gps_id, speed->speed_kmh; recorded_at mặc định NOW() nếu form không gửi |
| reviews | review | id->review_id; passenger_id, trip_id, rating, comment giữ nguyên |
| login | app_user | so khớp bcrypt với password_hash; trả {id: user_id, username, full_name, role} |

- Bản đồ realtime: `SELECT * FROM v_bus_realtime` (1 dòng/xe, có cờ is_online), không đọc lịch sử gps_record.
- Ingest GPS: POST /api/gps (1 điểm, frontend dùng) và /api/gps/batch (thiết bị); gom lô trong bộ nhớ 200-500 ms, sắp theo bus_id, câu lệnh `INSERT ... ON DUPLICATE KEY UPDATE gps_id = gps_id`; retry khi lỗi 1213/1205; lỗi 1644/CHECK/1048 là dữ liệu sai: trả 422, lô lỗi thì tách đôi và thử lại để cô lập dòng hỏng.
- Quẹt vé: `CALL sp_scan_ticket(?,?,?)` đọc result set đầu tiên.
- Truy vấn GPS luôn có CẢ cận dưới và cận trên `recorded_at` (chỉ có cận dưới thì vẫn quét thêm các phân vùng tương lai rỗng + pmax); /api/gps mặc định 1 giờ gần nhất, LIMIT 200; xóa/sửa GPS không hỗ trợ hoặc theo gps_id có cảnh báo chậm.
- Mỗi kết nối pool chạy `SET time_zone = '+07:00', sql_mode = 'STRICT_ALL_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ZERO_DATE,NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION'` (XAMPP mặc định không strict).
- Quẹt vé: thiết bị gửi giờ lệch > 5 phút bị từ chối (lỗi 1644); máy quẹt dùng giờ server hoặc đồng bộ NTP.
- Đóng chuyến cũ của xe/tài xế trong cùng transaction khi bắt đầu chuyến mới (UNIQUE running_*).
- Khởi động: `CALL sp_maintain_gps_partitions(7, 3)` + cron ngày (dự phòng nếu event_scheduler tắt). XAMPP: thêm `event_scheduler=ON` vào my.ini.

## Architecture
Thiết bị -> Express (validate, gom lô) -> gps_record -> trigger -> bus_live_location -> poll -> SSE -> bản đồ.
Frontend đọc `id` chung nhờ alias; login trả `{success, user:{id, username, full_name, role}}` từ app_user.

## Related Code Files
- Chỉ tài liệu (nằm trong plan này); mã server.js do người khác viết.

## Implementation Steps
1. Chốt bảng ánh xạ và danh sách whitelist cột.
2. Viết ví dụ câu SQL ingest, quẹt vé, bản đồ, quỹ đạo (câu mẫu ngắn trong ghi chú code).
3. Ghi hướng dẫn my.ini cho XAMPP từ kết quả phase 3.

## Todo List
- [ ] Bảng ánh xạ tab/cột
- [ ] Quy tắc ingest + retry
- [ ] Hướng dẫn event_scheduler + my.ini

## Success Criteria
- Người viết backend không phải đoán tên cột/PK; ingest lô chạm throughput phase 3.

## Risk Assessment
- Lô có 1 dòng sai làm hỏng cả câu INSERT -> cơ chế tách đôi, hoặc validate ở backend trước.
- Đồng hồ thiết bị lệch > 5 phút bị từ chối -> cần thông báo rõ cho bên làm thiết bị.

## Security Considerations
- JWT/phiên cho API quản trị; endpoint ingest cần API key riêng cho thiết bị; rate limit; user MySQL quyền tối thiểu; không log mật khẩu/hash.

## Next Steps
- Sau khi phase 1-3 xong: review mã bằng code-reviewer, cập nhật `docs/` nếu nhóm tạo.

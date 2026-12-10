# Phase 02 - Dữ liệu mẫu database/data.sql

## Context Links
- [phase-01](phase-01-schema.md); `frontend/index.html` placeholder (BUS-03, R03, "Trạm Ngã Tư Sở", 21.0021/105.8194...).

## Overview
- Priority: P1. Status: pending. Effort: 2h. Điền data.sql chạy sau schema.sql, đủ để mọi tab frontend có dữ liệu và demo bản đồ.

## Key Insights
- Ngày/giờ mẫu phải tương đối (`CURDATE()`, `UTC_TIMESTAMP() + INTERVAL 7 HOUR`) vì GPS mẫu phải nằm trong các partition hiện có và trong cửa sổ kiểm tra [-1 ngày, +5 phút] của trigger.
- password_hash phải là bcrypt thật (tạo bằng script ngoài, dán hằng số); không để placeholder.

## Requirements
- 3 user (admin, moderator, passenger), 5 xe (1 xe `maintenance`), 5 tài xế, 3 tuyến thật ở Hà Nội, ~12 trạm có tọa độ thật, route_stop 2 chiều, 6 schedule, vài trip hôm nay (1 `running` / xe), ~10 vé (paid/unpaid/used), 5 review, 2 maintenance, 2 incident, GPS 20-30 điểm cho 2 xe đang chạy.
- ID khai báo tường minh để FK ổn định; chạy lại được (TRUNCATE/DELETE theo thứ tự hoặc dùng sau khi import schema mới).

## Architecture
Thứ tự: app_user -> passenger, driver, bus, route, bus_stop -> route_stop, schedule -> trip -> ticket -> review... -> GPS (qua INSERT thường để trigger tự điền bus_live_location và trip_id).

## Related Code Files
- Sửa: `database/data.sql`.

## Implementation Steps
1. Sinh hash bcrypt bằng Node một lần; ghi mật khẩu demo vào readme (không phải mật khẩu thật).
2. Viết INSERT theo thứ tự trên; GPS dùng `recorded_at` = giờ VN hiện tại trừ i phút.
3. Chạy sau schema.sql trên 10.4; kiểm `bus_live_location` có 2 dòng và `v_bus_realtime` ra dữ liệu.

## Todo List
- [ ] Danh mục + user
- [ ] Trip/ticket/review/log
- [ ] GPS mẫu qua trigger
- [ ] Kiểm tra từng tab frontend có >= 1 dòng

## Success Criteria
- Import schema + data liên tiếp không lỗi; `SELECT COUNT(*)` mỗi bảng > 0 (trừ route_stop đủ 2 chiều).

## Risk Assessment
- Quên bật trip `running` trước khi chèn GPS -> trip_id NULL; sắp xếp đúng thứ tự trong file.

## Security Considerations
- Chỉ dữ liệu giả; không số điện thoại/CCCD thật.

## Next Steps
- Phase 3 dùng cùng dữ liệu nền.

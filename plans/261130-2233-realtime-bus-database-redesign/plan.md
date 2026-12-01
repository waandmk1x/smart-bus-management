---
title: "Thiết kế lại CSDL Smart Bus chịu tải realtime"
description: "Viết lại schema MariaDB 10.4/MySQL 8 với GPS phân vùng, vị trí hiện tại, quẹt vé an toàn đồng thời, kèm dữ liệu mẫu và bộ test tải."
status: pending
priority: P1
effort: 14h
branch: khoi
tags: [database, mariadb, realtime, gps, partitioning]
created: 2026-11-30
---

# Thiết kế lại CSDL Smart Bus (realtime)

Yêu cầu gốc: "bộ CSDL thật sự chạy được tải, xử lí được nguồn input realtime".
Không viết SQL hoàn chỉnh trong plan; người khác code theo các phase.

## Mục tiêu đo được (định nghĩa "chạy được tải")
- Quy mô: 200 xe, 1 điểm GPS / 5 giây = ~40 dòng/s trung bình. Mục tiêu kiểm tra: >= 2.000 dòng/s (50 lần) khi ghi theo lô 100 dòng.
- Giữ GPS 7 ngày (~24 triệu dòng, ~2 GB). Xóa cũ bằng DROP PARTITION.
- Quẹt vé: 20 máy quẹt đồng thời cùng 1 vé -> đúng 1 kết quả `ok`.
- Truy vấn bản đồ (v_bus_realtime) < 50 ms; quỹ đạo 1 xe/1 ngày < 100 ms.

## Phase
| # | Phase | File | Trạng thái |
|---|-------|------|-----------|
| 1 | Viết lại schema (16 bảng, trigger, procedure, event, view) | [phase-01](phase-01-schema.md) | done |
| 2 | Dữ liệu mẫu data.sql | [phase-02](phase-02-seed-data.md) | done |
| 3 | Test realtime + tải (Docker mariadb:10.4, mysql:8.0) | [phase-03](phase-03-realtime-load-test.md) | done: 48/48 PASS cả 2 engine (sau review) |
| 4 | Hướng dẫn tích hợp backend/frontend | [phase-04](phase-04-backend-integration-guide.md) | done (tài liệu) |

## Kết quả đo (Docker trong VM OrbStack, chỉ tham khảo; chi tiết: reports/tester-report.md)
| | MariaDB 10.4 | MySQL 8.0 |
|---|---|---|
| Ghi lô 200 dòng/lệnh (mục tiêu >= 2.000 dòng/s) | ~16.000 dòng/s | ~10.000 dòng/s |
| 20 client ghi lẻ, flush=1 / flush=2 | ~3.900 / ~27.500 dòng/s | ~2.400 / ~3.600 dòng/s |
| Bản đồ realtime / quỹ đạo 1 xe | 0,4-0,6 ms / 0,2 ms | 0,6-0,7 ms / 0,2 ms |
| 20 máy quẹt cùng 1 vé lượt | đúng 1 accepted | đúng 1 accepted |

## Quyết định khi cài đặt (khác plan gốc)
- Phân vùng `RANGE COLUMNS(recorded_at)` thay `TO_DAYS()`: đo trên Docker thấy TO_DAYS luôn quét thêm phân vùng đầu.
- Thời gian dùng NOW() + quy ước time_zone phiên = +07:00 (một quy ước cho cả DEFAULT CURRENT_TIMESTAMP), không dùng UTC_TIMESTAMP()+7h.
- Có vé tháng (ticket_type, route_id, max_rides, rides_used): discount theo passenger_type của schema cũ là mô hình vé tháng ưu tiên.
- schema.sql/data.sql không CALL thủ tục trả result set: phpMyAdmin import không đọc hết kết quả của CALL
  (đã tái hiện lỗi #2014 bằng chính BufferedQuery + mysqli::query của phpMyAdmin 5.2.3; bản cuối import sạch).

## Sửa sau code review (reports/code-reviewer-report.md)
- C1 XAMPP không strict: trigger GPS chặn NULL (trigger thấy NULL gốc), CHECK tọa độ <> 0, heading có dấu + CHECK;
  schema/data tự SET sql_mode strict; test lỗi chạy dưới sql_mode mặc định XAMPP.
- I1 wrong_route dùng <=>; I2 giờ quẹt lệch > 5 phút bị từ chối; I5 hàm fn_trip_at tìm chuyến theo giờ đo
  (+ index idx_trip_bus_actual, trigger trip BEFORE INSERT); I3 + M5 bảo trì phân vùng: GET_LOCK,
  lock_wait_timeout = 5, trả biến phiên; M2 vé hủy trả ghế (cột sinh active_seat).
- I4, I6, M8, M11: ghi chú ở đầu schema.sql/data.sql. Bỏ qua M1 (mã vé là hex nên không phụ thuộc hoa/thường).

Phụ thuộc: 1 -> 2 -> 3 (3 cần cả schema và seed); 4 chạy song song sau khi chốt phase 1.

## File code sẽ đụng tới
- Viết lại `database/schema.sql`; điền `database/data.sql`; thêm mới duy nhất `database/realtime-load-test.sql`.
- Không sửa frontend. Backend chỉ theo hướng dẫn phase 4 (người khác làm).

## Các thay đổi quan trọng so với đề xuất ban đầu (chi tiết trong từng phase)
1. gps_record: thêm phân vùng `p_max` (MAXVALUE) bắt giữ; bảo trì bằng REORGANIZE, không phải ADD PARTITION.
2. Chặn `recorded_at` quá xa tương lai (clock lỗi) trước khi vào bảng, vì quy tắc "không lùi" sẽ làm đóng băng vị trí xe.
3. Upsert bus_live_location: `recorded_at` phải đặt CUỐI danh sách SET (MySQL/MariaDB gán trái sang phải).
4. Dedup bằng `ON DUPLICATE KEY UPDATE bus_id=bus_id` thay `INSERT IGNORE` (IGNORE nuốt cả dữ liệu sai).
5. Chặn bus_id không tồn tại bằng kiểm tra tường minh trong trigger, không dựa FK gián tiếp.
6. FK của trip trên bus_id/driver_id chỉ RESTRICT (cột nền của cột sinh bị cấm SET NULL/CASCADE).
7. sp_scan_ticket trả kết quả bằng SELECT (không OUT) và KHÔNG rollback khi từ chối, để log luôn được lưu.
8. Bổ sung UNIQUE(trip_id, seat_number) chống bán trùng ghế; UNIQUE(passenger_id, trip_id) cho review.
9. Không dùng CREATE FUNCTION/DEFINER (binlog MySQL 8 + import phpMyAdmin); giờ VN = `UTC_TIMESTAMP() + INTERVAL 7 HOUR`.
10. Gộp 3 cột trạng thái vé cũ (validity_status, payment_status, payment_amount) thành `status` + `final_price`.

## Câu hỏi đã chốt
- Tài khoản tài xế: không (frontend chỉ có admin|moderator|passenger).
- Vé tháng/nhiều lượt: có (xem mục Quyết định khi cài đặt); vé đặt chỗ theo chuyến vẫn dùng được qua trip_id + seat_number.

-- ============================================================================
-- Smart Bus Management - dữ liệu mẫu cho schema 20 bảng (khu vực Cầu Giấy - Xuân Thủy, Hà Nội)
-- Chạy SAU schema.sql:   mysql -uroot < database/schema.sql  &&  mysql -uroot < database/data.sql
-- phpMyAdmin: import schema.sql trước, data.sql sau (file này không có SELECT trả kết quả, chỉ có 1 lệnh CALL ghi dữ liệu).
-- Lượt lên/xuống là từng lượt quẹt vé (TICKET_SCAN tap_in/tap_out) sinh bằng công thức tất định từ 2 bảng phụ
-- seed_digit, seed_ride (xóa ở cuối file).
-- Tên đường, trạm là có thật; tọa độ GẦN ĐÚNG, tuyến 32 và 34 chỉ mô phỏng theo khu vực, KHÔNG phải lộ trình chính thức.
-- Ngày giờ tính tương đối theo CURDATE()/NOW() lúc import: lịch sử 10 ngày gần nhất + chuyến hôm nay,
-- nên sp_generate_crowd_predictions(CURDATE()) luôn cho số khác 0 (các chuyến dự kiến xuất bến lúc 07:00, 12:00, 17:00).
-- external_ref của SEGMENT/STOP để NULL (dữ liệu này không gắn với mạng SUMO; simulator tự seed bộ riêng khi chạy realtime).
-- password_hash là chuỗi giả cho đủ cột, KHÔNG phải mật khẩu thật của ai.
-- ============================================================================
SET NAMES utf8mb4;
USE smart_bus_db;

SET @d1 = CURDATE() - INTERVAL 1 DAY;
SET @d2 = CURDATE() - INTERVAL 2 DAY;
SET @d3 = CURDATE() - INTERVAL 3 DAY;
SET @d4 = CURDATE() - INTERVAL 4 DAY;
SET @d5 = CURDATE() - INTERVAL 5 DAY;
SET @d6 = CURDATE() - INTERVAL 6 DAY;
SET @d7 = CURDATE() - INTERVAL 7 DAY;
SET @d8 = CURDATE() - INTERVAL 8 DAY;
SET @d9 = CURDATE() - INTERVAL 9 DAY;
SET @d10 = CURDATE() - INTERVAL 10 DAY;
SET @t0 = NOW();

-- 1) APP_USER
INSERT INTO APP_USER (user_id, username, password_hash, full_name, role, is_active, last_login_at) VALUES
  (1, 'admin', '$2b$10$mau.khong.phai.mat.khau.that.0000000000000000000000000000', 'Nguyễn Quốc Huy', 'admin', 1, NOW() - INTERVAL 1 HOUR),
  (2, 'dieuhanh01', '$2b$10$mau.khong.phai.mat.khau.that.0000000000000000000000000000', 'Trần Thị Thu Hà', 'moderator', 1, NOW() - INTERVAL 3 HOUR),
  (3, 'lan.pham', '$2b$10$mau.khong.phai.mat.khau.that.0000000000000000000000000000', 'Phạm Ngọc Lan', 'passenger', 1, NOW() - INTERVAL 1 DAY),
  (4, 'minh.dang', '$2b$10$mau.khong.phai.mat.khau.that.0000000000000000000000000000', 'Đặng Quang Minh', 'passenger', 1, NOW() - INTERVAL 2 DAY),
  (5, 'thao.vu', '$2b$10$mau.khong.phai.mat.khau.that.0000000000000000000000000000', 'Vũ Phương Thảo', 'passenger', 1, NULL),
  (6, 'khach.cu', '$2b$10$mau.khong.phai.mat.khau.that.0000000000000000000000000000', 'Lê Văn Cường', 'passenger', 0, NULL);

-- 2) PASSENGER (user_id NULL = khách vãng lai)
INSERT INTO PASSENGER (passenger_id, user_id, phone, email, passenger_type) VALUES
  (1, 3, '0912345601', 'lan.pham@example.com', 'Sinh viên'),
  (2, 4, '0912345602', 'minh.dang@example.com', 'Thường'),
  (3, 5, '0912345603', 'thao.vu@example.com', 'Học sinh'),
  (4, 6, '0912345604', NULL, 'Người cao tuổi'),
  (5, NULL, '0912345605', NULL, 'Thường'),
  (6, NULL, NULL, NULL, 'Thường');

-- 3) DRIVER
INSERT INTO DRIVER (driver_id, full_name, phone, license_number, license_expiry, status) VALUES
  (1, 'Nguyễn Văn Dũng', '0983100001', 'D-01-0012345', CURDATE() + INTERVAL 3 YEAR, 'active'),
  (2, 'Trần Đức Thắng', '0983100002', 'D-01-0012346', CURDATE() + INTERVAL 2 YEAR, 'active'),
  (3, 'Lê Minh Tuấn', '0983100003', 'D-01-0023457', CURDATE() + INTERVAL 1 YEAR, 'active'),
  (4, 'Phạm Hoàng Nam', '0983100004', 'D-01-0034568', CURDATE() + INTERVAL 4 YEAR, 'active'),
  (5, 'Hoàng Văn Sơn', '0983100005', 'D-01-0045679', CURDATE() + INTERVAL 2 YEAR, 'active'),
  (6, 'Đỗ Quốc Bảo', '0983100006', 'D-01-0056780', CURDATE() - INTERVAL 30 DAY, 'inactive');

-- 4) BUS (xe 6 đang bảo dưỡng: inactive)
INSERT INTO BUS (bus_id, license_plate, bus_type, seating_capacity, standing_capacity, manufacturer, manufacture_year, fuel_type, reg_expiry, status, validator_id) VALUES
  (1, '29B-123.45', 'Buýt lớn', 32, 48, 'Hyundai', 2019, 'Dầu', CURDATE() + INTERVAL 120 DAY, 'active', 'VAL-001'),
  (2, '29B-123.46', 'Buýt lớn', 32, 48, 'Hyundai', 2019, 'Dầu', CURDATE() + INTERVAL 160 DAY, 'active', 'VAL-002'),
  (3, '29B-234.56', 'Xe điện', 30, 45, 'VinFast', 2022, 'Điện', CURDATE() + INTERVAL 200 DAY, 'active', 'VAL-003'),
  (4, '29B-345.67', 'Xe điện', 30, 45, 'VinFast', 2022, 'Điện', CURDATE() + INTERVAL 240 DAY, 'active', 'VAL-004'),
  (5, '29B-456.78', 'Buýt trung', 24, 36, 'Thaco', 2020, 'CNG', CURDATE() + INTERVAL 280 DAY, 'active', 'VAL-005'),
  (6, '29B-567.89', 'Buýt trung', 24, 36, 'Thaco', 2018, 'Dầu', CURDATE() + INTERVAL 320 DAY, 'inactive', 'VAL-006');

-- 5) ROAD
INSERT INTO ROAD (road_id, road_name, road_type, speed_limit, lanes_count, status) VALUES
  (1, 'Cầu Giấy', 'Nội đô', 50, 4, 'active'),
  (2, 'Xuân Thủy', 'Nội đô', 50, 4, 'active'),
  (3, 'Hồ Tùng Mậu', 'Nội đô', 50, 4, 'active'),
  (4, 'Trần Thái Tông', 'Nội đô', 50, 4, 'active'),
  (5, 'Phạm Hùng', 'Trục chính', 60, 6, 'active');

-- 6) SEGMENT (length_m tính từ tọa độ 2 đầu mút)
INSERT INTO SEGMENT (segment_id, road_id, segment_name, start_lat, start_lng, end_lat, end_lng, length_m) VALUES
  (1, 1, 'Cầu Giấy: ngã tư Cầu Giấy - công viên Cầu Giấy', 21.0345000, 105.7944000, 21.0369000, 105.7886000, 658.5),
  (2, 2, 'Xuân Thủy: công viên Cầu Giấy - ĐH Sư phạm', 21.0369000, 105.7886000, 21.0373000, 105.7842000, 458.8),
  (3, 2, 'Xuân Thủy: ĐH Sư phạm - ĐH Quốc gia', 21.0373000, 105.7842000, 21.0377000, 105.7825000, 182.0),
  (4, 2, 'Xuân Thủy: ĐH Quốc gia - ngã ba Nguyễn Khánh Toàn', 21.0377000, 105.7825000, 21.0392000, 105.7798000, 326.1),
  (5, 2, 'Xuân Thủy: ngã ba Nguyễn Khánh Toàn - ngã tư Hồ Tùng Mậu', 21.0392000, 105.7798000, 21.0420000, 105.7765000, 462.8),
  (6, 3, 'Hồ Tùng Mậu: ngã tư Xuân Thủy - ĐH Thương mại', 21.0420000, 105.7765000, 21.0463000, 105.7740000, 544.0),
  (7, 3, 'Hồ Tùng Mậu: ĐH Thương mại - công viên Hòa Bình', 21.0463000, 105.7740000, 21.0512000, 105.7712000, 617.5),
  (8, 4, 'Trần Thái Tông: ngã tư Cầu Giấy - phố Trần Thái Tông', 21.0345000, 105.7944000, 21.0318000, 105.7898000, 564.0),
  (9, 5, 'Phạm Hùng: Trần Thái Tông - bến xe Mỹ Đình', 21.0318000, 105.7898000, 21.0288000, 105.7785000, 1219.3),
  (10, 5, 'Phạm Hùng: bến xe Mỹ Đình - Keangnam', 21.0288000, 105.7785000, 21.0177000, 105.7834000, 1334.9);

-- 7) STOP
INSERT INTO STOP (stop_id, segment_id, stop_name, address, lat, lng) VALUES
  (1, 1, 'Ngã tư Cầu Giấy', 'Khu vực Ngã tư Cầu Giấy, Cầu Giấy, Hà Nội', 21.0345000, 105.7944000),
  (2, 2, 'Công viên Cầu Giấy', 'Khu vực Công viên Cầu Giấy, Cầu Giấy, Hà Nội', 21.0369000, 105.7886000),
  (3, 3, 'Đại học Sư phạm Hà Nội', 'Số 136 Xuân Thủy, Cầu Giấy, Hà Nội', 21.0373000, 105.7842000),
  (4, 4, 'Đại học Quốc gia Hà Nội', 'Số 144 Xuân Thủy, Cầu Giấy, Hà Nội', 21.0377000, 105.7825000),
  (5, 5, 'Ngã ba Xuân Thủy – Nguyễn Khánh Toàn', 'Khu vực Ngã ba Xuân Thủy – Nguyễn Khánh Toàn, Cầu Giấy, Hà Nội', 21.0392000, 105.7798000),
  (6, 6, 'Ngã tư Xuân Thủy – Hồ Tùng Mậu', 'Khu vực Ngã tư Xuân Thủy – Hồ Tùng Mậu, Cầu Giấy, Hà Nội', 21.0420000, 105.7765000),
  (7, 7, 'Đại học Thương mại', 'Khu vực Đại học Thương mại, Cầu Giấy, Hà Nội', 21.0463000, 105.7740000),
  (8, 7, 'Công viên Hòa Bình', 'Khu vực Công viên Hòa Bình, Cầu Giấy, Hà Nội', 21.0512000, 105.7712000),
  (9, 7, 'Công viên Hòa Bình (chiều về)', 'Đối diện Công viên Hòa Bình, Hà Nội', 21.0512800, 105.7712800),
  (10, 7, 'Đại học Thương mại (chiều về)', 'Đối diện Đại học Thương mại, Hà Nội', 21.0463800, 105.7740800),
  (11, 6, 'Ngã tư Xuân Thủy – Hồ Tùng Mậu (chiều về)', 'Đối diện Ngã tư Xuân Thủy – Hồ Tùng Mậu, Hà Nội', 21.0420800, 105.7765800),
  (12, 5, 'Ngã ba Xuân Thủy – Nguyễn Khánh Toàn (chiều về)', 'Đối diện Ngã ba Xuân Thủy – Nguyễn Khánh Toàn, Hà Nội', 21.0392800, 105.7798800),
  (13, 4, 'Đại học Quốc gia Hà Nội (chiều về)', 'Đối diện Đại học Quốc gia Hà Nội, Hà Nội', 21.0377800, 105.7825800),
  (14, 3, 'Đại học Sư phạm Hà Nội (chiều về)', 'Đối diện Đại học Sư phạm Hà Nội, Hà Nội', 21.0373800, 105.7842800),
  (15, 2, 'Công viên Cầu Giấy (chiều về)', 'Đối diện Công viên Cầu Giấy, Hà Nội', 21.0369800, 105.7886800),
  (16, 1, 'Ngã tư Cầu Giấy (chiều về)', 'Đối diện Ngã tư Cầu Giấy, Hà Nội', 21.0345800, 105.7944800),
  (17, 9, 'Phố Trần Thái Tông', 'Phố Trần Thái Tông, Cầu Giấy, Hà Nội', 21.0318000, 105.7898000),
  (18, 10, 'Bến xe Mỹ Đình', 'Số 20 Phạm Hùng, Nam Từ Liêm, Hà Nội', 21.0288000, 105.7785000),
  (19, 10, 'Keangnam Landmark Tower', 'Phạm Hùng, Nam Từ Liêm, Hà Nội', 21.0177000, 105.7834000),
  (20, 10, 'Keangnam Landmark Tower (chiều về)', 'Đối diện Keangnam, Hà Nội', 21.0177800, 105.7834800),
  (21, 10, 'Bến xe Mỹ Đình (chiều về)', 'Đối diện bến xe Mỹ Đình, Hà Nội', 21.0288800, 105.7785800),
  (22, 9, 'Phố Trần Thái Tông (chiều về)', 'Đối diện phố Trần Thái Tông, Hà Nội', 21.0318800, 105.7898800);

-- 8) ROUTE
INSERT INTO ROUTE (route_id, route_name, start_point, end_point, distance_km, status) VALUES
  (1, 'Tuyến 32', 'Ngã tư Cầu Giấy', 'Công viên Hòa Bình', 3.25, 'active'),
  (2, 'Tuyến 34', 'Ngã tư Cầu Giấy', 'Keangnam Landmark Tower', 3.12, 'active');

-- 9) ROUTE_STOP (chiều về dùng trạm đối diện, tránh 1 trạm nằm ở cả 2 chiều)
INSERT INTO ROUTE_STOP (route_id, direction, stop_id, stop_order) VALUES
  (1, 'outbound', 1, 1),
  (1, 'outbound', 2, 2),
  (1, 'outbound', 3, 3),
  (1, 'outbound', 4, 4),
  (1, 'outbound', 5, 5),
  (1, 'outbound', 6, 6),
  (1, 'outbound', 7, 7),
  (1, 'outbound', 8, 8),
  (1, 'inbound', 9, 1),
  (1, 'inbound', 10, 2),
  (1, 'inbound', 11, 3),
  (1, 'inbound', 12, 4),
  (1, 'inbound', 13, 5),
  (1, 'inbound', 14, 6),
  (1, 'inbound', 15, 7),
  (1, 'inbound', 16, 8),
  (2, 'outbound', 1, 1),
  (2, 'outbound', 17, 2),
  (2, 'outbound', 18, 3),
  (2, 'outbound', 19, 4),
  (2, 'inbound', 20, 1),
  (2, 'inbound', 21, 2),
  (2, 'inbound', 22, 3),
  (2, 'inbound', 16, 4);

-- 10) SCHEDULE
INSERT INTO SCHEDULE (schedule_id, route_id, direction, departure_time, arrival_time, days_of_week, bus_id, driver_id, is_active) VALUES
  (1, 1, 'outbound', '07:00:00', '07:40:00', 'Daily', 1, 1, 1),
  (2, 1, 'inbound', '07:45:00', '08:25:00', 'Daily', 1, 1, 1),
  (3, 1, 'outbound', '12:00:00', '12:40:00', 'Daily', 2, 2, 1),
  (4, 1, 'outbound', '17:00:00', '17:40:00', 'Mon-Fri', 3, 3, 1),
  (5, 2, 'outbound', '07:00:00', '07:30:00', 'Daily', 4, 4, 1),
  (6, 2, 'outbound', '17:00:00', '17:30:00', 'Mon-Fri', 5, 5, 1);

-- 11) TRIP: 60 chuyến lịch sử đã hoàn thành (10 ngày x 2 tuyến x 3 giờ), 6 chuyến hôm nay chưa chạy, 2 chuyến đang chạy
INSERT INTO TRIP (trip_id, route_id, bus_id, driver_id, sched_dep_time, sched_arr_time, actual_dep_time, actual_arr_time, status) VALUES
  (1, 1, 2, 2, TIMESTAMP(@d10, '07:00:00'), TIMESTAMP(@d10, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d10, '07:00:00'), TIMESTAMP(@d10, '07:00:00') + INTERVAL 42 MINUTE, 'completed'),
  (2, 1, 3, 3, TIMESTAMP(@d10, '12:00:00'), TIMESTAMP(@d10, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d10, '12:03:00'), TIMESTAMP(@d10, '12:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (3, 1, 4, 4, TIMESTAMP(@d10, '17:00:00'), TIMESTAMP(@d10, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d10, '17:00:00'), TIMESTAMP(@d10, '17:00:00') + INTERVAL 45 MINUTE, 'completed'),
  (4, 2, 5, 5, TIMESTAMP(@d10, '07:00:00'), TIMESTAMP(@d10, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d10, '07:02:00'), TIMESTAMP(@d10, '07:00:00') + INTERVAL 34 MINUTE, 'completed'),
  (5, 2, 1, 1, TIMESTAMP(@d10, '12:00:00'), TIMESTAMP(@d10, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d10, '12:02:00'), TIMESTAMP(@d10, '12:00:00') + INTERVAL 35 MINUTE, 'completed'),
  (6, 2, 2, 2, TIMESTAMP(@d10, '17:00:00'), TIMESTAMP(@d10, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d10, '17:00:00'), TIMESTAMP(@d10, '17:00:00') + INTERVAL 34 MINUTE, 'completed'),
  (7, 1, 3, 3, TIMESTAMP(@d9, '07:00:00'), TIMESTAMP(@d9, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d9, '07:02:00'), TIMESTAMP(@d9, '07:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (8, 1, 4, 4, TIMESTAMP(@d9, '12:00:00'), TIMESTAMP(@d9, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d9, '12:00:00'), TIMESTAMP(@d9, '12:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (9, 1, 5, 5, TIMESTAMP(@d9, '17:00:00'), TIMESTAMP(@d9, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d9, '17:03:00'), TIMESTAMP(@d9, '17:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (10, 2, 1, 1, TIMESTAMP(@d9, '07:00:00'), TIMESTAMP(@d9, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d9, '07:01:00'), TIMESTAMP(@d9, '07:00:00') + INTERVAL 32 MINUTE, 'completed'),
  (11, 2, 2, 2, TIMESTAMP(@d9, '12:00:00'), TIMESTAMP(@d9, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d9, '12:03:00'), TIMESTAMP(@d9, '12:00:00') + INTERVAL 34 MINUTE, 'completed'),
  (12, 2, 3, 3, TIMESTAMP(@d9, '17:00:00'), TIMESTAMP(@d9, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d9, '17:01:00'), TIMESTAMP(@d9, '17:00:00') + INTERVAL 34 MINUTE, 'completed'),
  (13, 1, 4, 4, TIMESTAMP(@d8, '07:00:00'), TIMESTAMP(@d8, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d8, '07:01:00'), TIMESTAMP(@d8, '07:00:00') + INTERVAL 40 MINUTE, 'completed'),
  (14, 1, 5, 5, TIMESTAMP(@d8, '12:00:00'), TIMESTAMP(@d8, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d8, '12:03:00'), TIMESTAMP(@d8, '12:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (15, 1, 1, 1, TIMESTAMP(@d8, '17:00:00'), TIMESTAMP(@d8, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d8, '17:02:00'), TIMESTAMP(@d8, '17:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (16, 2, 2, 2, TIMESTAMP(@d8, '07:00:00'), TIMESTAMP(@d8, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d8, '07:03:00'), TIMESTAMP(@d8, '07:00:00') + INTERVAL 33 MINUTE, 'completed'),
  (17, 2, 3, 3, TIMESTAMP(@d8, '12:00:00'), TIMESTAMP(@d8, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d8, '12:02:00'), TIMESTAMP(@d8, '12:00:00') + INTERVAL 30 MINUTE, 'completed'),
  (18, 2, 4, 4, TIMESTAMP(@d8, '17:00:00'), TIMESTAMP(@d8, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d8, '17:01:00'), TIMESTAMP(@d8, '17:00:00') + INTERVAL 31 MINUTE, 'completed'),
  (19, 1, 5, 5, TIMESTAMP(@d7, '07:00:00'), TIMESTAMP(@d7, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d7, '07:02:00'), TIMESTAMP(@d7, '07:00:00') + INTERVAL 45 MINUTE, 'completed'),
  (20, 1, 1, 1, TIMESTAMP(@d7, '12:00:00'), TIMESTAMP(@d7, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d7, '12:01:00'), TIMESTAMP(@d7, '12:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (21, 1, 2, 2, TIMESTAMP(@d7, '17:00:00'), TIMESTAMP(@d7, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d7, '17:00:00'), TIMESTAMP(@d7, '17:00:00') + INTERVAL 42 MINUTE, 'completed'),
  (22, 2, 3, 3, TIMESTAMP(@d7, '07:00:00'), TIMESTAMP(@d7, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d7, '07:01:00'), TIMESTAMP(@d7, '07:00:00') + INTERVAL 34 MINUTE, 'completed'),
  (23, 2, 4, 4, TIMESTAMP(@d7, '12:00:00'), TIMESTAMP(@d7, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d7, '12:02:00'), TIMESTAMP(@d7, '12:00:00') + INTERVAL 33 MINUTE, 'completed'),
  (24, 2, 5, 5, TIMESTAMP(@d7, '17:00:00'), TIMESTAMP(@d7, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d7, '17:00:00'), TIMESTAMP(@d7, '17:00:00') + INTERVAL 30 MINUTE, 'completed'),
  (25, 1, 1, 1, TIMESTAMP(@d6, '07:00:00'), TIMESTAMP(@d6, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d6, '07:01:00'), TIMESTAMP(@d6, '07:00:00') + INTERVAL 42 MINUTE, 'completed'),
  (26, 1, 2, 2, TIMESTAMP(@d6, '12:00:00'), TIMESTAMP(@d6, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d6, '12:01:00'), TIMESTAMP(@d6, '12:00:00') + INTERVAL 45 MINUTE, 'completed'),
  (27, 1, 3, 3, TIMESTAMP(@d6, '17:00:00'), TIMESTAMP(@d6, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d6, '17:03:00'), TIMESTAMP(@d6, '17:00:00') + INTERVAL 44 MINUTE, 'completed'),
  (28, 2, 4, 4, TIMESTAMP(@d6, '07:00:00'), TIMESTAMP(@d6, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d6, '07:02:00'), TIMESTAMP(@d6, '07:00:00') + INTERVAL 32 MINUTE, 'completed'),
  (29, 2, 5, 5, TIMESTAMP(@d6, '12:00:00'), TIMESTAMP(@d6, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d6, '12:02:00'), TIMESTAMP(@d6, '12:00:00') + INTERVAL 31 MINUTE, 'completed'),
  (30, 2, 1, 1, TIMESTAMP(@d6, '17:00:00'), TIMESTAMP(@d6, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d6, '17:01:00'), TIMESTAMP(@d6, '17:00:00') + INTERVAL 33 MINUTE, 'completed'),
  (31, 1, 2, 2, TIMESTAMP(@d5, '07:00:00'), TIMESTAMP(@d5, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d5, '07:02:00'), TIMESTAMP(@d5, '07:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (32, 1, 3, 3, TIMESTAMP(@d5, '12:00:00'), TIMESTAMP(@d5, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d5, '12:00:00'), TIMESTAMP(@d5, '12:00:00') + INTERVAL 41 MINUTE, 'completed'),
  (33, 1, 4, 4, TIMESTAMP(@d5, '17:00:00'), TIMESTAMP(@d5, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d5, '17:00:00'), TIMESTAMP(@d5, '17:00:00') + INTERVAL 42 MINUTE, 'completed'),
  (34, 2, 5, 5, TIMESTAMP(@d5, '07:00:00'), TIMESTAMP(@d5, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d5, '07:03:00'), TIMESTAMP(@d5, '07:00:00') + INTERVAL 30 MINUTE, 'completed'),
  (35, 2, 1, 1, TIMESTAMP(@d5, '12:00:00'), TIMESTAMP(@d5, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d5, '12:02:00'), TIMESTAMP(@d5, '12:00:00') + INTERVAL 34 MINUTE, 'completed'),
  (36, 2, 2, 2, TIMESTAMP(@d5, '17:00:00'), TIMESTAMP(@d5, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d5, '17:02:00'), TIMESTAMP(@d5, '17:00:00') + INTERVAL 30 MINUTE, 'completed'),
  (37, 1, 3, 3, TIMESTAMP(@d4, '07:00:00'), TIMESTAMP(@d4, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d4, '07:02:00'), TIMESTAMP(@d4, '07:00:00') + INTERVAL 41 MINUTE, 'completed'),
  (38, 1, 4, 4, TIMESTAMP(@d4, '12:00:00'), TIMESTAMP(@d4, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d4, '12:01:00'), TIMESTAMP(@d4, '12:00:00') + INTERVAL 42 MINUTE, 'completed'),
  (39, 1, 5, 5, TIMESTAMP(@d4, '17:00:00'), TIMESTAMP(@d4, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d4, '17:03:00'), TIMESTAMP(@d4, '17:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (40, 2, 1, 1, TIMESTAMP(@d4, '07:00:00'), TIMESTAMP(@d4, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d4, '07:01:00'), TIMESTAMP(@d4, '07:00:00') + INTERVAL 31 MINUTE, 'completed'),
  (41, 2, 2, 2, TIMESTAMP(@d4, '12:00:00'), TIMESTAMP(@d4, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d4, '12:03:00'), TIMESTAMP(@d4, '12:00:00') + INTERVAL 32 MINUTE, 'completed'),
  (42, 2, 3, 3, TIMESTAMP(@d4, '17:00:00'), TIMESTAMP(@d4, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d4, '17:02:00'), TIMESTAMP(@d4, '17:00:00') + INTERVAL 30 MINUTE, 'completed'),
  (43, 1, 4, 4, TIMESTAMP(@d3, '07:00:00'), TIMESTAMP(@d3, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d3, '07:03:00'), TIMESTAMP(@d3, '07:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (44, 1, 5, 5, TIMESTAMP(@d3, '12:00:00'), TIMESTAMP(@d3, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d3, '12:01:00'), TIMESTAMP(@d3, '12:00:00') + INTERVAL 41 MINUTE, 'completed'),
  (45, 1, 1, 1, TIMESTAMP(@d3, '17:00:00'), TIMESTAMP(@d3, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d3, '17:03:00'), TIMESTAMP(@d3, '17:00:00') + INTERVAL 45 MINUTE, 'completed'),
  (46, 2, 2, 2, TIMESTAMP(@d3, '07:00:00'), TIMESTAMP(@d3, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d3, '07:02:00'), TIMESTAMP(@d3, '07:00:00') + INTERVAL 30 MINUTE, 'completed'),
  (47, 2, 3, 3, TIMESTAMP(@d3, '12:00:00'), TIMESTAMP(@d3, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d3, '12:02:00'), TIMESTAMP(@d3, '12:00:00') + INTERVAL 30 MINUTE, 'completed'),
  (48, 2, 4, 4, TIMESTAMP(@d3, '17:00:00'), TIMESTAMP(@d3, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d3, '17:01:00'), TIMESTAMP(@d3, '17:00:00') + INTERVAL 31 MINUTE, 'completed'),
  (49, 1, 5, 5, TIMESTAMP(@d2, '07:00:00'), TIMESTAMP(@d2, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d2, '07:00:00'), TIMESTAMP(@d2, '07:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (50, 1, 1, 1, TIMESTAMP(@d2, '12:00:00'), TIMESTAMP(@d2, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d2, '12:02:00'), TIMESTAMP(@d2, '12:00:00') + INTERVAL 45 MINUTE, 'completed'),
  (51, 1, 2, 2, TIMESTAMP(@d2, '17:00:00'), TIMESTAMP(@d2, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d2, '17:01:00'), TIMESTAMP(@d2, '17:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (52, 2, 3, 3, TIMESTAMP(@d2, '07:00:00'), TIMESTAMP(@d2, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d2, '07:02:00'), TIMESTAMP(@d2, '07:00:00') + INTERVAL 31 MINUTE, 'completed'),
  (53, 2, 4, 4, TIMESTAMP(@d2, '12:00:00'), TIMESTAMP(@d2, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d2, '12:03:00'), TIMESTAMP(@d2, '12:00:00') + INTERVAL 32 MINUTE, 'completed'),
  (54, 2, 5, 5, TIMESTAMP(@d2, '17:00:00'), TIMESTAMP(@d2, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d2, '17:02:00'), TIMESTAMP(@d2, '17:00:00') + INTERVAL 33 MINUTE, 'completed'),
  (55, 1, 1, 1, TIMESTAMP(@d1, '07:00:00'), TIMESTAMP(@d1, '07:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d1, '07:03:00'), TIMESTAMP(@d1, '07:00:00') + INTERVAL 43 MINUTE, 'completed'),
  (56, 1, 2, 2, TIMESTAMP(@d1, '12:00:00'), TIMESTAMP(@d1, '12:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d1, '12:01:00'), TIMESTAMP(@d1, '12:00:00') + INTERVAL 42 MINUTE, 'completed'),
  (57, 1, 3, 3, TIMESTAMP(@d1, '17:00:00'), TIMESTAMP(@d1, '17:00:00') + INTERVAL 40 MINUTE, TIMESTAMP(@d1, '17:03:00'), TIMESTAMP(@d1, '17:00:00') + INTERVAL 44 MINUTE, 'completed'),
  (58, 2, 4, 4, TIMESTAMP(@d1, '07:00:00'), TIMESTAMP(@d1, '07:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d1, '07:03:00'), TIMESTAMP(@d1, '07:00:00') + INTERVAL 31 MINUTE, 'completed'),
  (59, 2, 5, 5, TIMESTAMP(@d1, '12:00:00'), TIMESTAMP(@d1, '12:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d1, '12:00:00'), TIMESTAMP(@d1, '12:00:00') + INTERVAL 32 MINUTE, 'completed'),
  (60, 2, 1, 1, TIMESTAMP(@d1, '17:00:00'), TIMESTAMP(@d1, '17:00:00') + INTERVAL 30 MINUTE, TIMESTAMP(@d1, '17:01:00'), TIMESTAMP(@d1, '17:00:00') + INTERVAL 34 MINUTE, 'completed'),
  (61, 1, 2, 2, TIMESTAMP(CURDATE(), '07:00:00'), TIMESTAMP(CURDATE(), '07:00:00') + INTERVAL 40 MINUTE, NULL, NULL, 'active'),
  (62, 1, 3, 3, TIMESTAMP(CURDATE(), '12:00:00'), TIMESTAMP(CURDATE(), '12:00:00') + INTERVAL 40 MINUTE, NULL, NULL, 'active'),
  (63, 1, 4, 4, TIMESTAMP(CURDATE(), '17:00:00'), TIMESTAMP(CURDATE(), '17:00:00') + INTERVAL 40 MINUTE, NULL, NULL, 'active'),
  (64, 2, 5, 5, TIMESTAMP(CURDATE(), '07:00:00'), TIMESTAMP(CURDATE(), '07:00:00') + INTERVAL 30 MINUTE, NULL, NULL, 'active'),
  (65, 2, 1, 1, TIMESTAMP(CURDATE(), '12:00:00'), TIMESTAMP(CURDATE(), '12:00:00') + INTERVAL 30 MINUTE, NULL, NULL, 'active'),
  (66, 2, 2, 2, TIMESTAMP(CURDATE(), '17:00:00'), TIMESTAMP(CURDATE(), '17:00:00') + INTERVAL 30 MINUTE, NULL, NULL, 'active'),
  (67, 1, 1, 1, @t0 - INTERVAL 10 MINUTE, @t0 + INTERVAL 30 MINUTE, @t0 - INTERVAL 10 MINUTE, NULL, 'active'),
  (68, 2, 2, 2, @t0 - INTERVAL 8 MINUTE, @t0 + INTERVAL 22 MINUTE, @t0 - INTERVAL 8 MINUTE, NULL, 'active');

-- 12) TICKET
--   Vé 1-6: vé minh họa từng tình huống soát vé. Thử quẹt tay vé 2 (vé lượt tuyến 32, chưa dùng):
--     CALL sp_validate_and_scan_ticket('VL-250002', 1, 67, 3, 'tap_in', NOW(), @r, @f);  SELECT @r;
--     CALL sp_validate_and_scan_ticket('VL-250002', 1, 67, 8, 'tap_out', NOW() + INTERVAL 10 MINUTE, @r, @f);  SELECT @r, @f;
--   Vé 101-340: vé tháng của khách đi lại thường xuyên (101-220 đi tuyến 32, 221-340 đi tuyến 34);
--     số chẵn là vé theo tuyến (route_id = tuyến), số lẻ là vé liên tuyến (route_id NULL).
INSERT INTO TICKET (ticket_id, ticket_code, passenger_id, ticket_type, route_id, original_price, discount_rate, valid_from, valid_to, max_rides, rides_used, status, payment_method, paid_at) VALUES
  (1, 'VL-250001', 2, 'Vé lượt', 1, 7000, 0, @t0 - INTERVAL 1 HOUR, @t0 + INTERVAL 1 DAY, 1, 1, 'in_transit', 'Ví điện tử', @t0 - INTERVAL 1 HOUR),
  (2, 'VL-250002', 2, 'Vé lượt', 1, 7000, 0, @t0 - INTERVAL 1 HOUR, @t0 + INTERVAL 1 DAY, 1, 0, 'active', 'QR', @t0 - INTERVAL 1 HOUR),
  (3, 'VN-250003', 5, 'Vé ngày', NULL, 30000, 0, @t0 - INTERVAL 5 HOUR, @t0 + INTERVAL 19 HOUR, NULL, 1, 'active', 'QR', @t0 - INTERVAL 5 HOUR),
  (4, 'VT-250004', 1, 'Vé tháng', 1, 200000, 0.5, @t0 - INTERVAL 10 DAY, @t0 + INTERVAL 20 DAY, NULL, 3, 'active', 'Thẻ', @t0 - INTERVAL 10 DAY),
  (5, 'VT-250005', 3, 'Vé tháng', 2, 200000, 0.5, @t0 - INTERVAL 40 DAY, @t0 - INTERVAL 10 DAY, NULL, 1, 'active', 'Thẻ', @t0 - INTERVAL 40 DAY),
  (6, 'VL-250006', 4, 'Vé lượt', 1, 7000, 1, @t0 - INTERVAL 1 DAY, @t0 + INTERVAL 1 DAY, 1, 0, 'inactive', 'QR', @t0 - INTERVAL 1 DAY);

-- Bảng phụ: chữ số 0-9 để sinh dãy số 1..240 không cần CTE đệ quy
CREATE TABLE seed_digit (d INT PRIMARY KEY);
INSERT INTO seed_digit (d) VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);

INSERT INTO TICKET (ticket_id, ticket_code, passenger_id, ticket_type, route_id, original_price, discount_rate, valid_from, valid_to, max_rides, rides_used, status, payment_method, paid_at)
SELECT 100 + n, CONCAT('VT-H', LPAD(n, 4, '0')), NULL, 'Vé tháng',
       IF(n % 2 = 0, IF(n <= 120, 1, 2), NULL), 200000, IF(n % 4 = 1, 0.5, 0),
       @t0 - INTERVAL 15 DAY, @t0 + INTERVAL 15 DAY, NULL, 0, 'active', 'Thẻ', @t0 - INTERVAL 15 DAY
FROM (SELECT a.d + 10 * b.d + 100 * c.d + 1 AS n FROM seed_digit a, seed_digit b, seed_digit c) nums
WHERE n <= 240;

-- Bảng phụ: mỗi dòng là 1 lượt đi của 1 khách trên 1 chuyến (chiều đi). Lượt thứ r của chuyến dùng vé 100 + r (tuyến 32)
-- hoặc 220 + r (tuyến 34); các chuyến cùng tuyến không chạy chồng giờ nên 1 vé không ở trên 2 xe cùng lúc.
--   in_order/out_order: thứ tự trạm lên/xuống; forgot = 1: khách quên quẹt xuống (thủ tục chốt vé treo sinh tap_out AUTO_CLOSED)
--   Chuyến đang chạy 67, 68 mới qua 2 trạm đầu: khách lên ở trạm 1-2, phần lớn còn trên xe (out_order = 99: chưa xuống).
CREATE TABLE seed_ride (
  trip_id INT, route_id INT, bus_id INT, r INT, n_stops INT, in_order INT, out_order INT,
  forgot TINYINT, running TINYINT, dep DATETIME, step_s INT, arr DATETIME, ticket_id INT
);
INSERT INTO seed_ride (trip_id, route_id, bus_id, r, n_stops, in_order, forgot, running, dep, step_s, arr, ticket_id)
SELECT t.trip_id, t.route_id, t.bus_id, nums.n, ns.cnt,
       1 + (nums.n * 5 + t.trip_id * 3) % (ns.cnt - 1),
       IF((nums.n * 11 + t.trip_id) % 23 = 0, 1, 0), 0,
       t.actual_dep_time, TIMESTAMPDIFF(SECOND, t.actual_dep_time, t.actual_arr_time) DIV (ns.cnt - 1), t.actual_arr_time,
       IF(t.route_id = 1, 100, 220) + nums.n
FROM TRIP t
JOIN (SELECT route_id, COUNT(*) AS cnt FROM ROUTE_STOP WHERE direction = 'outbound' GROUP BY route_id) ns ON ns.route_id = t.route_id
JOIN (SELECT a.d + 10 * b.d + 1 AS n FROM seed_digit a, seed_digit b) nums
  ON nums.n <= CASE HOUR(t.sched_dep_time) WHEN 7 THEN 30 WHEN 17 THEN 26 ELSE 12 END + t.trip_id % 5
WHERE t.status = 'completed';
UPDATE seed_ride SET out_order = in_order + 1 + (r * 7 + trip_id) % (n_stops - in_order);

INSERT INTO seed_ride (trip_id, route_id, bus_id, r, n_stops, in_order, out_order, forgot, running, dep, step_s, arr, ticket_id)
SELECT t.trip_id, t.route_id, t.bus_id, nums.n, 0, 1 + nums.n % 2, IF(nums.n % 2 = 0 AND nums.n % 3 = 0, 2, 99), 0, 1,
       @t0 - INTERVAL IF(t.trip_id = 67, 9, 7) MINUTE, IF(t.trip_id = 67, 240, 180), NULL,
       IF(t.route_id = 1, 100, 220) + nums.n
FROM TRIP t
JOIN (SELECT a.d + 10 * b.d + 1 AS n FROM seed_digit a, seed_digit b) nums ON nums.n <= IF(t.trip_id = 67, 22, 14)
WHERE t.trip_id IN (67, 68);

-- 13) TICKET_SCAN: lượt quẹt lên (tap_in) và xuống (tap_out) của các lượt đi trên
INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result)
SELECT sr.ticket_id, tk.ticket_code, sr.bus_id, sr.trip_id, rs.stop_id, 'tap_in',
       sr.dep + INTERVAL ((sr.in_order - 1) * sr.step_s + sr.r % 40) SECOND, 'VALID'
FROM seed_ride sr
JOIN TICKET tk ON tk.ticket_id = sr.ticket_id
JOIN ROUTE_STOP rs ON rs.route_id = sr.route_id AND rs.direction = 'outbound' AND rs.stop_order = sr.in_order;

INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result)
SELECT sr.ticket_id, tk.ticket_code, sr.bus_id, sr.trip_id, rs.stop_id, 'tap_out',
       IF(sr.forgot = 1, sr.arr, sr.dep + INTERVAL ((sr.out_order - 1) * sr.step_s + sr.r % 30) SECOND),
       IF(sr.forgot = 1, 'AUTO_CLOSED', 'VALID')
FROM seed_ride sr
JOIN TICKET tk ON tk.ticket_id = sr.ticket_id
JOIN ROUTE_STOP rs ON rs.route_id = sr.route_id AND rs.direction = 'outbound'
                  AND rs.stop_order = IF(sr.forgot = 1, sr.n_stops, sr.out_order)
WHERE sr.out_order <> 99;

-- Các tình huống soát vé minh họa (bus_id lấy theo chuyến)
INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result)
SELECT x.ticket_id, x.code, t.bus_id, x.trip_id, x.stop_id, x.scan_type, x.at, x.result
FROM (
  SELECT 1 AS ticket_id, 'VL-250001' AS code, 67 AS trip_id, 1 AS stop_id, 'tap_in' AS scan_type, @t0 - INTERVAL 9 MINUTE AS at, 'VALID' AS result
  UNION ALL SELECT 1, 'VL-250001', 67, 2, 'tap_in', @t0 - INTERVAL 5 MINUTE, 'ALREADY_IN_TRANSIT'
  UNION ALL SELECT 3, 'VN-250003', 68, 1, 'tap_in', @t0 - INTERVAL 7 MINUTE, 'VALID'
  UNION ALL SELECT 3, 'VN-250003', 68, 17, 'tap_out', @t0 - INTERVAL 4 MINUTE, 'VALID'
  UNION ALL SELECT 4, 'VT-250004', 43, 1, 'tap_in', TIMESTAMP(@d3, '07:05:00'), 'VALID'
  UNION ALL SELECT 4, 'VT-250004', 43, 5, 'tap_out', TIMESTAMP(@d3, '07:24:00'), 'VALID'
  UNION ALL SELECT 4, 'VT-250004', 49, 2, 'tap_in', TIMESTAMP(@d2, '07:06:00'), 'VALID'
  UNION ALL SELECT 4, 'VT-250004', 49, 6, 'tap_out', TIMESTAMP(@d2, '07:27:00'), 'VALID'
  UNION ALL SELECT 4, 'VT-250004', 58, 1, 'tap_in', TIMESTAMP(@d1, '07:04:00'), 'WRONG_ROUTE'
  UNION ALL SELECT 4, 'VT-250004', 57, 1, 'tap_in', TIMESTAMP(@d1, '17:06:00'), 'VALID'
  UNION ALL SELECT 4, 'VT-250004', 57, 4, 'tap_out', TIMESTAMP(@d1, '17:21:00'), 'VALID'
  UNION ALL SELECT 4, 'VT-250004', 57, 4, 'tap_out', TIMESTAMP(@d1, '17:21:30'), 'NOT_IN_TRANSIT'
  UNION ALL SELECT 5, 'VT-250005', 58, 1, 'tap_in', TIMESTAMP(@d1, '07:10:00'), 'EXPIRED'
  UNION ALL SELECT 6, 'VL-250006', 59, 1, 'tap_in', TIMESTAMP(@d1, '12:04:00'), 'TICKET_INACTIVE'
  UNION ALL SELECT NULL, 'KHONG-TON-TAI-01', 60, 1, 'tap_in', TIMESTAMP(@d1, '17:08:00'), 'INVALID_CODE'
) x
JOIN TRIP t ON t.trip_id = x.trip_id;

-- Trạng thái vé khớp lịch sử quẹt: số lượt đã đi = số tap_in VALID; khách chưa quẹt xuống trên chuyến đang chạy = in_transit
UPDATE TICKET t
SET t.rides_used = (SELECT COUNT(*) FROM TICKET_SCAN s WHERE s.ticket_id = t.ticket_id AND s.scan_type = 'tap_in' AND s.result = 'VALID')
WHERE t.ticket_id > 100;
UPDATE TICKET t
JOIN seed_ride sr ON sr.ticket_id = t.ticket_id AND sr.running = 1 AND sr.out_order = 99
SET t.status = 'in_transit';

DROP TABLE seed_ride;
DROP TABLE seed_digit;

-- 14) GPS_LOG: 12 điểm trong 55 giây gần nhất của 2 xe đang chạy (5 giây/điểm)
INSERT INTO GPS_LOG (bus_id, trip_id, recorded_at, lat, lng, speed_kmh, heading) VALUES
  (1, 67, @t0 - INTERVAL 55 SECOND, 21.036980, 105.787720, 26.0, 245),
  (1, 67, @t0 - INTERVAL 50 SECOND, 21.037000, 105.787500, 28.5, 245),
  (1, 67, @t0 - INTERVAL 45 SECOND, 21.037020, 105.787280, 31.0, 245),
  (1, 67, @t0 - INTERVAL 40 SECOND, 21.037040, 105.787060, 33.5, 245),
  (1, 67, @t0 - INTERVAL 35 SECOND, 21.037060, 105.786840, 26.0, 245),
  (1, 67, @t0 - INTERVAL 30 SECOND, 21.037080, 105.786620, 28.5, 245),
  (1, 67, @t0 - INTERVAL 25 SECOND, 21.037100, 105.786400, 31.0, 245),
  (1, 67, @t0 - INTERVAL 20 SECOND, 21.037120, 105.786180, 33.5, 245),
  (1, 67, @t0 - INTERVAL 15 SECOND, 21.037140, 105.785960, 26.0, 245),
  (1, 67, @t0 - INTERVAL 10 SECOND, 21.037160, 105.785740, 28.5, 245),
  (1, 67, @t0 - INTERVAL 5 SECOND, 21.037180, 105.785520, 31.0, 245),
  (1, 67, @t0 - INTERVAL 0 SECOND, 21.037200, 105.785300, 33.5, 245),
  (2, 68, @t0 - INTERVAL 55 SECOND, 21.031200, 105.787540, 26.0, 250),
  (2, 68, @t0 - INTERVAL 50 SECOND, 21.031050, 105.786975, 28.5, 250),
  (2, 68, @t0 - INTERVAL 45 SECOND, 21.030900, 105.786410, 31.0, 250),
  (2, 68, @t0 - INTERVAL 40 SECOND, 21.030750, 105.785845, 33.5, 250),
  (2, 68, @t0 - INTERVAL 35 SECOND, 21.030600, 105.785280, 26.0, 250),
  (2, 68, @t0 - INTERVAL 30 SECOND, 21.030450, 105.784715, 28.5, 250),
  (2, 68, @t0 - INTERVAL 25 SECOND, 21.030300, 105.784150, 31.0, 250),
  (2, 68, @t0 - INTERVAL 20 SECOND, 21.030150, 105.783585, 33.5, 250),
  (2, 68, @t0 - INTERVAL 15 SECOND, 21.030000, 105.783020, 26.0, 250),
  (2, 68, @t0 - INTERVAL 10 SECOND, 21.029850, 105.782455, 28.5, 250),
  (2, 68, @t0 - INTERVAL 5 SECOND, 21.029700, 105.781890, 31.0, 250),
  (2, 68, @t0 - INTERVAL 0 SECOND, 21.029550, 105.781325, 33.5, 250);

-- 15) BUS_STATE: đúng 1 dòng/xe đang chạy; passenger_count = số vé đang in_transit có tap_in trên chuyến của xe
INSERT INTO BUS_STATE (bus_id, trip_id, segment_id, next_stop_id, lat, lng, speed_kmh, passenger_count, eta_seconds, signal_status, updated_at) VALUES
  (1, 67, 2, 3, 21.0372000, 105.7853000, 33.5, 0, 95, 'online', @t0 - INTERVAL 0 SECOND),
  (2, 68, 9, 18, 21.0295500, 105.7813250, 33.5, 0, 140, 'online', @t0 - INTERVAL 0 SECOND);
UPDATE BUS_STATE bs
SET bs.passenger_count = (
  SELECT COUNT(DISTINCT s.ticket_id) FROM TICKET_SCAN s JOIN TICKET t ON t.ticket_id = s.ticket_id
  WHERE s.trip_id = bs.trip_id AND s.scan_type = 'tap_in' AND s.result = 'VALID' AND t.status = 'in_transit');

-- 16) TRAFFIC_STATUS: mỗi đoạn 1 dòng. Mức ùn: tỉ lệ tốc độ / giới hạn >= 0,5 smooth; 0,3-0,5 moderate; 0,15-0,3 heavy; < 0,15 blocked
INSERT INTO TRAFFIC_STATUS (segment_id, avg_speed, congestion_level, active_buses, vehicle_count, measured_at) VALUES
  (1, 38, 'smooth', 0, 34, @t0 - INTERVAL 0 SECOND),
  (2, 31, 'smooth', 1, 41, @t0 - INTERVAL 2 SECOND),
  (3, 24, 'moderate', 0, 52, @t0 - INTERVAL 4 SECOND),
  (4, 12, 'heavy', 0, 66, @t0 - INTERVAL 6 SECOND),
  (5, 8, 'heavy', 0, 71, @t0 - INTERVAL 8 SECOND),
  (6, 27, 'smooth', 0, 30, @t0 - INTERVAL 10 SECOND),
  (7, 41, 'smooth', 0, 22, @t0 - INTERVAL 12 SECOND),
  (8, 36, 'smooth', 0, 28, @t0 - INTERVAL 14 SECOND),
  (9, 45, 'smooth', 1, 19, @t0 - INTERVAL 16 SECOND),
  (10, 52, 'smooth', 0, 15, @t0 - INTERVAL 18 SECOND);

-- 18) REVIEW
INSERT INTO REVIEW (user_id, trip_id, rating, comments, submitted_at) VALUES
  (3, 58, 5, 'Xe sạch, đúng giờ, tài xế thân thiện.', TIMESTAMP(@d1, '18:10:00')),
  (4, 56, 4, 'Giờ cao điểm hơi đông nhưng vẫn ổn.', TIMESTAMP(@d1, '08:05:00')),
  (5, 55, 3, 'Xe đến trễ khoảng 5 phút.', TIMESTAMP(@d1, '07:50:00')),
  (3, 52, 5, NULL, TIMESTAMP(@d2, '12:45:00'));

-- 19) MAINTENANCE
INSERT INTO MAINTENANCE (bus_id, inspect_date, issue, maint_type, status, cost) VALUES
  (6, CURDATE() - INTERVAL 2 DAY, 'Hộp số kêu to, rò dầu', 'Sửa chữa', 'active', 12500000),
  (1, CURDATE() - INTERVAL 20 DAY, 'Thay dầu, kiểm tra phanh', 'Định kỳ', 'inactive', 2800000),
  (3, CURDATE() - INTERVAL 45 DAY, 'Kiểm tra hệ thống pin', 'Định kỳ', 'inactive', 1500000),
  (5, CURDATE() - INTERVAL 60 DAY, 'Thay lốp trước', 'Sửa chữa', 'inactive', NULL);

-- 20) INCIDENT
INSERT INTO INCIDENT (route_id, trip_id, bus_id, occurred_at, location, incident_type, severity, status) VALUES
  (1, 55, 1, TIMESTAMP(@d1, '07:20:00'), 'Xuân Thủy, gần Đại học Quốc gia Hà Nội', 'Ùn tắc', 'Thấp', 'inactive'),
  (2, 58, 4, TIMESTAMP(@d2, '17:15:00'), 'Phạm Hùng, gần bến xe Mỹ Đình', 'Hỏng kỹ thuật', 'Trung bình', 'inactive'),
  (1, 67, 1, @t0 - INTERVAL 6 MINUTE, 'Xuân Thủy, trước Đại học Sư phạm Hà Nội', 'Ùn tắc', 'Thấp', 'active');

-- 17) CROWD_FORECAST: sinh bằng thủ tục (CALL không trả result set nên phpMyAdmin nhập được)
CALL sp_generate_crowd_predictions(CURDATE());

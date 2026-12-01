-- =============================================================================
-- Smart Bus Management - data.sql (dữ liệu mẫu)
-- Chạy SAU schema.sql. Mốc thời gian tính theo NOW() nên lúc nào nạp cũng có: chuyến hôm qua đã
-- chạy xong (có độ trễ), chuyến hôm nay, 3 xe đang chạy kèm GPS ~25 phút gần nhất, vé và lượt quẹt.
-- Tài khoản mẫu (mật khẩu đều là 123456): admin, mod1, passenger1. ĐỔI MẬT KHẨU trước khi triển khai thật.
-- =============================================================================
SET NAMES utf8mb4;
SET SESSION sql_mode = 'STRICT_ALL_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ZERO_DATE,NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION';
CALL sp_maintain_gps_partitions(7, 3);  -- có sẵn phân vùng cho hôm nay dù schema được nạp từ trước

INSERT INTO app_user (user_id, username, password_hash, full_name, role) VALUES
  (1, 'admin',      '$2b$10$xUwSv2Vvr5/2TciTfSThYuAkMKgdivGXOAk6VIVMU8xnfez4OIsI2', 'Quản trị viên hệ thống', 'admin'),
  (2, 'mod1',       '$2b$10$kwKXIH4kE9qhKwM5MfOvOe8R5YihKhSs9OHKq.yNO9130jPialSDO', 'Điều hành viên tuyến',   'moderator'),
  (3, 'passenger1', '$2b$10$lhlWghSnxok9fGjpSyQfWusQv7HOA1cbM5SooaUcCMUN51ZXrhbj6', 'Hành khách trải nghiệm', 'passenger');

INSERT INTO passenger (passenger_id, user_id, full_name, phone_number, email_address, passenger_type) VALUES
  (1, 3,    'Hành khách trải nghiệm', '0900000001', 'passenger1@example.com', 'regular'),
  (2, NULL, 'Nguyễn Thị Lan',         '0900000002', 'lan.nguyen@example.com', 'student'),
  (3, NULL, 'Trần Văn Hùng',          '0900000003', NULL,                     'elderly'),
  (4, NULL, 'Lê Minh Châu',           '0900000004', 'chau.le@example.com',    'student'),
  (5, NULL, 'Phạm Quốc Bảo',          '0900000005', NULL,                     'regular');

INSERT INTO driver (driver_id, full_name, phone_number, driving_license_number, driving_license_expiry_date, status) VALUES
  (1, 'Nguyễn Văn An',  '0912345678', 'FC-889911', '2028-05-01', 'active'),
  (2, 'Trần Minh Bình', '0987654321', 'FC-445522', '2027-09-15', 'active'),
  (3, 'Lê Văn Cường',   '0901234567', 'FC-778899', '2029-01-20', 'active'),
  (4, 'Phạm Thị Dung',  '0934567890', 'FC-112233', '2027-03-10', 'active'),
  (5, 'Hoàng Văn Em',   '0945678901', 'FC-556677', '2028-11-30', 'active'),
  (6, 'Vũ Đức Phong',   '0956789012', 'FC-990011', '2026-12-31', 'inactive');

INSERT INTO bus (bus_id, bus_code, license_plate, bus_type, seating_capacity, standing_capacity, manufacturer,
                 manufacture_year, fuel_type, registration_expiry_date, validator_device_id, status) VALUES
  (1, 'BUS-01', '29B-101.22', 'Xe buýt 80 chỗ', 45, 35, 'Thaco',   2021, 'cng',      '2027-06-30', 'VAL-0001', 'active'),
  (2, 'BUS-02', '29B-204.88', 'Xe buýt 60 chỗ', 36, 24, 'Thaco',   2019, 'diesel',   '2026-12-31', 'VAL-0002', 'maintenance'),
  (3, 'BUS-03', '29B-333.99', 'Xe buýt điện',   30, 30, 'VinFast', 2023, 'electric', '2028-03-31', 'VAL-0003', 'active'),
  (4, 'BUS-04', '29B-412.05', 'Xe buýt điện',   30, 30, 'VinFast', 2023, 'electric', '2028-03-31', 'VAL-0004', 'active'),
  (5, 'BUS-05', '29B-517.36', 'Xe buýt 40 chỗ', 28, 12, 'Hyundai', 2020, 'diesel',   '2027-01-15', 'VAL-0005', 'active'),
  (6, 'BUS-06', '29B-620.47', 'Xe buýt 40 chỗ', 28, 12, 'Hyundai', 2018, 'diesel',   '2026-08-31', 'VAL-0006', 'inactive');

INSERT INTO route (route_id, route_code, route_name, starting_point, ending_point, distance_km) VALUES
  (1, 'R01', 'Mỹ Đình - Giáp Bát',   'Bến xe Mỹ Đình',  'Bến xe Giáp Bát', 15.2),
  (2, 'R02', 'Cầu Giấy - Long Biên', 'Cầu Giấy',        'Long Biên',       11.8),
  (3, 'R03', 'Giáp Bát - Gia Lâm',   'Bến xe Giáp Bát', 'Bến xe Gia Lâm',  14.5);

-- Tọa độ gần đúng ở Hà Nội, đủ để vẽ bản đồ demo
INSERT INTO bus_stop (stop_id, stop_name, address, latitude, longitude) VALUES
  (1,  'Bến xe Mỹ Đình',        '20 Phạm Hùng',       21.028500, 105.778700),
  (2,  'Trạm Đại học Quốc gia', '144 Xuân Thủy',      21.038100, 105.782600),
  (3,  'Trạm Cầu Giấy',         'Cầu Giấy',           21.033300, 105.794300),
  (4,  'Trạm Láng Hạ',          'Láng Hạ, Đống Đa',   21.013600, 105.811300),
  (5,  'Trạm Ngã Tư Sở',        'Đống Đa',            21.002100, 105.819400),
  (6,  'Trạm Trường Chinh',     'Trường Chinh',       20.998500, 105.835000),
  (7,  'Bến xe Giáp Bát',       'Giải Phóng',         20.980600, 105.841300),
  (8,  'Trạm Kim Mã',           'Kim Mã, Ba Đình',    21.031700, 105.817000),
  (9,  'Trạm Văn Miếu',         'Quốc Tử Giám',       21.028000, 105.835500),
  (10, 'Trạm Hồ Hoàn Kiếm',     'Đinh Tiên Hoàng',    21.028700, 105.852400),
  (11, 'Trạm Long Biên',        'Long Biên',          21.042500, 105.849700),
  (12, 'Trạm Minh Khai',        'Minh Khai',          20.995500, 105.859000),
  (13, 'Trạm Cầu Vĩnh Tuy',     'Vĩnh Tuy',           21.003600, 105.877100),
  (14, 'Bến xe Gia Lâm',        'Ngọc Lâm, Long Biên', 21.047900, 105.878100);

INSERT INTO route_stop (route_id, direction, stop_order, stop_id) VALUES
  (1,'outbound',1,1), (1,'outbound',2,2), (1,'outbound',3,3), (1,'outbound',4,4),
  (1,'outbound',5,5), (1,'outbound',6,6), (1,'outbound',7,7),
  (2,'outbound',1,3), (2,'outbound',2,8), (2,'outbound',3,9), (2,'outbound',4,10), (2,'outbound',5,11),
  (3,'outbound',1,7), (3,'outbound',2,12), (3,'outbound',3,13), (3,'outbound',4,14);
-- Lượt về = lượt đi đảo ngược
INSERT INTO route_stop (route_id, direction, stop_order, stop_id)
SELECT rs.route_id, 'inbound', m.n + 1 - rs.stop_order, rs.stop_id
  FROM route_stop rs
  JOIN (SELECT route_id, MAX(stop_order) AS n FROM route_stop GROUP BY route_id) m ON m.route_id = rs.route_id
 WHERE rs.direction = 'outbound';

INSERT INTO schedule (schedule_id, route_id, direction, departure_time, arrival_time, days_of_week, bus_id, driver_id) VALUES
  (1,  1, 'outbound', '06:00:00', '06:55:00', DEFAULT,   1,    1),
  (2,  1, 'inbound',  '07:10:00', '08:05:00', DEFAULT,   1,    1),
  (3,  1, 'outbound', '16:30:00', '17:25:00', DEFAULT,   5,    5),
  (4,  1, 'inbound',  '17:40:00', '18:35:00', DEFAULT,   5,    5),
  (5,  2, 'outbound', '06:30:00', '07:15:00', DEFAULT,   3,    3),
  (6,  2, 'inbound',  '07:30:00', '08:15:00', DEFAULT,   3,    3),
  (7,  3, 'outbound', '08:00:00', '08:50:00', DEFAULT,   4,    4),
  (8,  3, 'inbound',  '09:10:00', '10:00:00', DEFAULT,   4,    4),
  (9,  2, 'outbound', '09:00:00', '09:45:00', 'sat,sun', 3,    2),    -- chỉ chạy cuối tuần
  (10, 3, 'outbound', '22:30:00', '23:20:00', DEFAULT,   NULL, NULL); -- chưa phân công xe: không sinh chuyến

CALL sp_generate_trips(CURDATE() - INTERVAL 1 DAY);
CALL sp_generate_trips(CURDATE());

-- Chuyến đã kết thúc: giờ thực tế lệch vài phút so với lịch -> delay_minutes tự tính
UPDATE trip
   SET status = 'completed',
       actual_departure_at = scheduled_departure_at + INTERVAL (trip_id % 3) MINUTE,
       actual_arrival_at   = scheduled_arrival_at + INTERVAL (CAST(trip_id % 9 AS SIGNED) - 2) MINUTE
 WHERE scheduled_arrival_at < NOW() - INTERVAL 10 MINUTE;

-- 3 xe đang chạy ngay lúc nạp dữ liệu
INSERT INTO trip (route_id, direction, bus_id, driver_id, scheduled_departure_at, scheduled_arrival_at,
                  actual_departure_at, status) VALUES
  (1, 'outbound', 1, 1, NOW() - INTERVAL 25 MINUTE, NOW() + INTERVAL 30 MINUTE, NOW() - INTERVAL 24 MINUTE, 'running'),
  (2, 'outbound', 3, 3, NOW() - INTERVAL 20 MINUTE, NOW() + INTERVAL 25 MINUTE, NOW() - INTERVAL 20 MINUTE, 'running'),
  (3, 'outbound', 4, 4, NOW() - INTERVAL 15 MINUTE, NOW() + INTERVAL 35 MINUTE, NOW() - INTERVAL 14 MINUTE, 'running');

-- GPS 10 giây/điểm từ lúc xuất bến tới hiện tại, nội suy dọc các trạm của tuyến (5 phút mỗi chặng).
-- Ghi theo thứ tự (bus_id, thời gian) như backend nên làm với dữ liệu lô.
INSERT INTO gps_record (bus_id, trip_id, recorded_at, latitude, longitude, speed_kmh)
SELECT t.bus_id, t.trip_id,
       t.actual_departure_at + INTERVAL n.k * 10 SECOND,
       ROUND(sa.latitude  + (sb.latitude  - sa.latitude)  * (n.k % 30) / 30, 6),
       ROUND(sa.longitude + (sb.longitude - sa.longitude) * (n.k % 30) / 30, 6),
       20 + (n.k * 7) % 21
  FROM trip t
  JOIN (SELECT a.d + 10 * b.d + 100 * c.d AS k
          FROM (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
                UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) a
         CROSS JOIN (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
                UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
         CROSS JOIN (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
                UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) c) n
    ON t.actual_departure_at + INTERVAL n.k * 10 SECOND <= NOW()
  JOIN route_stop ra ON ra.route_id = t.route_id AND ra.direction = t.direction AND ra.stop_order = n.k DIV 30 + 1
  JOIN route_stop rb ON rb.route_id = t.route_id AND rb.direction = t.direction AND rb.stop_order = n.k DIV 30 + 2
  JOIN bus_stop sa ON sa.stop_id = ra.stop_id
  JOIN bus_stop sb ON sb.stop_id = rb.stop_id
 WHERE t.status = 'running'
 ORDER BY t.bus_id, n.k
ON DUPLICATE KEY UPDATE gps_id = gps_id;

INSERT INTO ticket (ticket_id, ticket_code, passenger_id, ticket_type, trip_id, route_id, seat_number,
                    original_price, discount_rate, valid_from, valid_to, max_rides, status, payment_method, paid_at) VALUES
  -- Vé lượt: dùng 1 lần trong 24 giờ
  (1, 'TK-SINGLE-0001', 1, 'single', NULL, NULL, NULL, 8000, 0,
      NOW() - INTERVAL 3 HOUR, NOW() + INTERVAL 21 HOUR, 1, 'paid', 'ewallet', NOW() - INTERVAL 3 HOUR),
  (2, 'TK-SINGLE-0002', 5, 'single', NULL, NULL, NULL, 8000, 0,
      NOW() - INTERVAL 3 HOUR, NOW() + INTERVAL 21 HOUR, 1, 'unpaid', NULL, NULL),
  -- Vé tháng 1 tuyến (R01), sinh viên giảm 50%
  (3, 'TK-MONTH-0001', 2, 'monthly', NULL, 1, NULL, 140000, 50,
      NOW() - INTERVAL 10 DAY, NOW() + INTERVAL 20 DAY, NULL, 'paid', 'bank_transfer', NOW() - INTERVAL 10 DAY),
  -- Vé tháng liên tuyến, người cao tuổi miễn phí
  (4, 'TK-MONTH-0002', 3, 'monthly', NULL, NULL, NULL, 200000, 100,
      NOW() - INTERVAL 10 DAY, NOW() + INTERVAL 20 DAY, NULL, 'paid', 'cash', NOW() - INTERVAL 10 DAY),
  -- Vé tháng đã hết hạn
  (5, 'TK-MONTH-0003', 4, 'monthly', NULL, NULL, NULL, 200000, 50,
      NOW() - INTERVAL 40 DAY, NOW() - INTERVAL 10 DAY, NULL, 'paid', 'card', NOW() - INTERVAL 40 DAY),
  -- Vé đặt chỗ cho chuyến đang chạy của BUS-01 (cột seat_number như frontend)
  (6, 'TK-SEAT-0001', 1, 'single', (SELECT trip_id FROM trip WHERE running_bus_id = 1), NULL, 'A05', 15000, 0,
      NOW() - INTERVAL 3 HOUR, NOW() + INTERVAL 21 HOUR, 1, 'paid', 'card', NOW() - INTERVAL 1 HOUR),
  (7, 'TK-SEAT-0002', 5, 'single', (SELECT trip_id FROM trip WHERE running_bus_id = 1), NULL, 'A06', 15000, 0,
      NOW() - INTERVAL 3 HOUR, NOW() + INTERVAL 21 HOUR, 1, 'unpaid', NULL, NULL);

-- Lượt quẹt mẫu. Khi vận hành, máy quẹt gọi CALL sp_scan_ticket(...); ở đây ghi thẳng kết quả vì
-- phpMyAdmin import không đọc được result set của CALL (lỗi "Commands out of sync").
-- realtime-load-test.sql kiểm chứng sp_scan_ticket cho ra đúng các loại kết quả này.
INSERT INTO ticket_scan_record (ticket_id, scanned_code, bus_id, trip_id, scanned_at, result)
SELECT t.ticket_id, s.code, s.bus_id, (SELECT trip_id FROM trip WHERE running_bus_id = s.bus_id),
       NOW() - INTERVAL s.ago_sec SECOND, s.result
  FROM (SELECT 'TK-SINGLE-0001' AS code, 1 AS bus_id, 1200 AS ago_sec, 'accepted' AS result
        UNION ALL SELECT 'TK-SINGLE-0001', 1, 1197, 'duplicate'
        UNION ALL SELECT 'TK-SINGLE-0002', 3,  900, 'unpaid'
        UNION ALL SELECT 'TK-MONTH-0001',  1, 1080, 'accepted'
        UNION ALL SELECT 'TK-MONTH-0001',  3,  300, 'wrong_route'
        UNION ALL SELECT 'TK-MONTH-0002',  4,  600, 'accepted'
        UNION ALL SELECT 'TK-MONTH-0003',  4,  480, 'expired'
        UNION ALL SELECT 'TK-SEAT-0001',   1, 1320, 'accepted'
        UNION ALL SELECT 'FAKE-9999',      3,  420, 'not_found') s
  LEFT JOIN ticket t ON t.ticket_code = s.code
 ORDER BY s.ago_sec DESC;
UPDATE ticket t
   SET rides_used = (SELECT COUNT(*) FROM ticket_scan_record r
                      WHERE r.ticket_id = t.ticket_id AND r.result = 'accepted');

INSERT INTO review (passenger_id, trip_id, rating, comment) VALUES
  (1, (SELECT MIN(trip_id) FROM trip WHERE status = 'completed'), 5, 'Xe sạch sẽ, chạy đúng giờ.'),
  (2, (SELECT MIN(trip_id) FROM trip WHERE status = 'completed'), 4, 'Tài xế thân thiện, giờ cao điểm hơi đông.'),
  (3, NULL, 3, 'Mong có thêm chuyến buổi tối.');

INSERT INTO maintenance_log (bus_id, inspection_date, reported_issue, maintenance_type, resolution_status, cost) VALUES
  (2, CURDATE() - INTERVAL 2 DAY,  'Hệ thống phanh kêu bất thường',            'repair',     'in_progress', 3500000),
  (1, CURDATE() - INTERVAL 30 DAY, 'Bảo dưỡng định kỳ 10.000 km',               'periodic',   'resolved',    1200000),
  (6, CURDATE() - INTERVAL 60 DAY, 'Đăng kiểm sắp hết hạn, tạm dừng khai thác', 'inspection', 'pending',     NULL);

INSERT INTO operational_incident (route_id, trip_id, bus_id, occurred_at, location_description,
                                  incident_type, severity_level, status) VALUES
  (1, (SELECT trip_id FROM trip WHERE running_bus_id = 1), 1, NOW() - INTERVAL 12 MINUTE,
      'Ngã Tư Sở', 'traffic_jam', 'medium', 'open'),
  (3, NULL, NULL, NOW() - INTERVAL 1 DAY, 'Cầu Vĩnh Tuy', 'accident', 'high', 'resolved');

SELECT (SELECT COUNT(*) FROM trip)                         AS trips,
       (SELECT COUNT(*) FROM trip WHERE status = 'running') AS running_trips,
       (SELECT COUNT(*) FROM gps_record)                   AS gps_points,
       (SELECT COUNT(*) FROM ticket_scan_record)           AS ticket_scans;

-- =============================================================================
-- Smart Bus Management - realtime-load-test.sql
-- Kiểm tra đúng đắn + đo tải cho schema.sql. File GHI THÊM dữ liệu (200 xe giả lập, 60.000 điểm GPS)
-- nên chạy trên DB RIÊNG đã nạp schema.sql + data.sql:
--   mysql -uroot -e "CREATE DATABASE smart_bus_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
--   mysql -uroot smart_bus_test < database/schema.sql
--   mysql -uroot smart_bus_test < database/data.sql
--   mysql -uroot smart_bus_test < database/realtime-load-test.sql
-- Đạt: in các dòng "PASS: ..." và bảng kết quả đo ở cuối. Trượt: dừng tại lỗi "FAIL: ...".
-- Chạy bằng mysql CLI (XAMPP: xampp/mysql/bin/mysql), không dùng phpMyAdmin: file gọi thủ tục trả result set.
-- Các test "phải bị từ chối" chạy dưới sql_mode mặc định của XAMPP (không strict) - trường hợp khó nhất.
--
-- Phần song song cần nhiều kết nối cùng lúc -> dùng mysqlslap (có sẵn trong XAMPP: xampp/mysql/bin).
-- Chạy SAU file này (cần 200 xe giả lập bus_id 7..206 do file này tạo):
--  1) 20 máy quẹt cùng lúc 1 vé lượt -> phải có đúng 1 dòng 'accepted':
--     mysql -uroot smart_bus_test -e "INSERT INTO ticket (ticket_code, original_price, valid_to, status) VALUES ('RACE-0001', 8000, NOW() + INTERVAL 1 DAY, 'paid')"
--     mysqlslap -uroot --create-schema=smart_bus_test --concurrency=20 --iterations=1 --number-of-queries=20 --query="CALL sp_scan_ticket('RACE-0001', 1 + FLOOR(RAND() * 6), NOW())"
--     mysql -uroot smart_bus_test -e "SELECT result, COUNT(*) FROM ticket_scan_record WHERE scanned_code = 'RACE-0001' GROUP BY result"
--  2) 20 thiết bị GPS cùng ghi, mỗi lệnh 1 điểm (số dòng/giây = 20000 / số giây mysqlslap in ra):
--     mysqlslap -uroot --create-schema=smart_bus_test --concurrency=20 --iterations=1 --number-of-queries=20000 --query="INSERT INTO gps_record (bus_id, recorded_at, latitude, longitude, speed_kmh) VALUES (FLOOR(7 + RAND() * 200), NOW() - INTERVAL FLOOR(RAND() * 86400) SECOND, 21 + RAND() / 10, 105.75 + RAND() / 10, RAND() * 60) ON DUPLICATE KEY UPDATE gps_id = gps_id"
-- =============================================================================
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS t_assert;
DROP PROCEDURE IF EXISTS t_expect_error;
DROP PROCEDURE IF EXISTS t_scan;
DROP PROCEDURE IF EXISTS t_fleet_ticks;

DELIMITER $$
CREATE PROCEDURE t_assert(IN p_ok BOOLEAN, IN p_name VARCHAR(200))
BEGIN
  IF p_ok IS NULL OR NOT p_ok THEN
    SET @t_fail = LEFT(CONCAT('FAIL: ', p_name), 128);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @t_fail;
  END IF;
  SELECT CONCAT('PASS: ', p_name) AS test;
END$$

-- Quẹt vé rồi đối chiếu kết quả ghi trong log
CREATE PROCEDURE t_scan(IN p_code VARCHAR(32), IN p_bus INT UNSIGNED, IN p_at DATETIME,
                        IN p_expect VARCHAR(12), IN p_name VARCHAR(150))
BEGIN
  CALL sp_scan_ticket(p_code, p_bus, p_at);
  CALL t_assert((SELECT result FROM ticket_scan_record WHERE scanned_code = p_code
                  ORDER BY scan_id DESC LIMIT 1) = p_expect, CONCAT(p_name, ' -> ', p_expect));
END$$

-- Mô phỏng gateway: mỗi nhịp 5 giây cả đội xe LT-xxx gửi 1 điểm, ghi bằng 1 lệnh INSERT lô.
-- Lô sắp theo bus_id để các gateway chạy song song luôn khóa dòng theo cùng thứ tự (không deadlock).
CREATE PROCEDURE t_fleet_ticks(IN p_ticks INT, IN p_start DATETIME)
BEGIN
  DECLARE i INT DEFAULT 0;
  WHILE i < p_ticks DO
    INSERT INTO gps_record (bus_id, recorded_at, latitude, longitude, speed_kmh, heading)
    SELECT b.bus_id, p_start + INTERVAL i * 5 SECOND,
           21.000000 + (b.bus_id % 50) / 1000 + i / 100000,
           105.800000 + (b.bus_id DIV 50) / 1000 + i / 100000,
           (b.bus_id + i) % 60,
           (b.bus_id * 7 + i) % 360
      FROM bus b
     WHERE b.bus_code LIKE 'LT-%'
     ORDER BY b.bus_id
    ON DUPLICATE KEY UPDATE gps_id = gps_id;
    SET i = i + 1;
  END WHILE;
END$$
DELIMITER ;

-- Thủ tục lưu sql_mode lúc tạo: tạo t_expect_error dưới sql_mode mặc định của XAMPP để mọi câu lệnh
-- "phải bị từ chối" chạy như backend nối vào XAMPP chưa bật strict.
SET @t_old_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION';
DELIMITER $$
-- Chạy p_sql, đạt nếu bị lỗi với mã thuộc p_errnos.
-- Mã lỗi: 1644 = SIGNAL của trigger/thủ tục, 1062 = trùng khóa, 1048 = NULL vào cột NOT NULL,
-- 3819 (MySQL) / 4025 (MariaDB) = vi phạm CHECK.
CREATE PROCEDURE t_expect_error(IN p_sql TEXT, IN p_errnos VARCHAR(50), IN p_name VARCHAR(200))
BEGIN
  DECLARE v_errno INT DEFAULT 0;
  BEGIN
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
    SET @t_sql = p_sql;
    PREPARE t_stmt FROM @t_sql;
    EXECUTE t_stmt;
    DEALLOCATE PREPARE t_stmt;
  END;
  CALL t_assert(FIND_IN_SET(v_errno, p_errnos) > 0, CONCAT(p_name, ' [errno ', v_errno, ']'));
END$$
DELIMITER ;
SET SESSION sql_mode = @t_old_mode;

-- -----------------------------------------------------------------------------
-- A. GPS: tự gắn chuyến, chống trùng, điểm đến trễ, chặn dữ liệu sai
-- -----------------------------------------------------------------------------
SET @bus  = 1;
SET @trip = (SELECT trip_id FROM trip WHERE running_bus_id = @bus);
CALL t_assert(@trip IS NOT NULL, 'data.sql có chuyến đang chạy cho xe 1');

SET @t0 = NOW() + INTERVAL 1 MINUTE;  -- mới hơn mọi điểm của data.sql, vẫn trong dung sai 5 phút
INSERT INTO gps_record (bus_id, recorded_at, latitude, longitude, speed_kmh)
VALUES (@bus, @t0, 21.030000, 105.800000, 30) ON DUPLICATE KEY UPDATE gps_id = gps_id;
CALL t_assert((SELECT trip_id FROM gps_record WHERE bus_id = @bus AND recorded_at = @t0) = @trip,
              'Điểm GPS không gửi trip_id được tự gắn chuyến đang chạy');

INSERT INTO gps_record (bus_id, recorded_at, latitude, longitude, speed_kmh)
VALUES (@bus, @t0, 21.030000, 105.800000, 30) ON DUPLICATE KEY UPDATE gps_id = gps_id;
CALL t_assert((SELECT COUNT(*) FROM gps_record WHERE bus_id = @bus AND recorded_at = @t0) = 1,
              'Gửi lại cùng một điểm không tạo dòng trùng');

INSERT INTO gps_record (bus_id, recorded_at, latitude, longitude, speed_kmh)
VALUES (@bus, @t0 - INTERVAL 30 SECOND, 21.020000, 105.790000, 25) ON DUPLICATE KEY UPDATE gps_id = gps_id;
CALL t_assert((SELECT recorded_at = @t0 AND latitude = 21.030000 FROM bus_live_location WHERE bus_id = @bus),
              'Điểm đến trễ vào lịch sử nhưng không ghi đè vị trí realtime');
CALL t_assert((SELECT is_online FROM v_bus_realtime WHERE bus_id = @bus) = 1, 'v_bus_realtime báo xe online');

-- Xe 2 chạy xong 1 chuyến cách đây ~20 phút; điểm GPS của chuyến đó đến trễ vẫn phải gắn đúng chuyến
INSERT INTO trip (route_id, bus_id, scheduled_departure_at, scheduled_arrival_at,
                  actual_departure_at, actual_arrival_at, status)
VALUES (3, 2, NOW() - INTERVAL 60 MINUTE, NOW() - INTERVAL 20 MINUTE,
        NOW() - INTERVAL 58 MINUTE, NOW() - INTERVAL 22 MINUTE, 'completed');
SET @trip_done = LAST_INSERT_ID();
SET @t_late = NOW() - INTERVAL 30 MINUTE;
INSERT INTO gps_record (bus_id, recorded_at, latitude, longitude)
VALUES (2, @t_late, 20.995500, 105.859000) ON DUPLICATE KEY UPDATE gps_id = gps_id;
CALL t_assert((SELECT trip_id FROM gps_record WHERE bus_id = 2 AND recorded_at = @t_late) = @trip_done,
              'GPS đến trễ được gắn theo giờ đo, đúng chuyến đã kết thúc');

SET @ins = 'INSERT INTO gps_record (bus_id, trip_id, recorded_at, latitude, longitude, heading) VALUES ';
CALL t_expect_error(CONCAT(@ins, '(1, NULL, NOW(), 95, 105.8, NULL)'), '3819,4025', 'Vĩ độ ngoài [-90, 90] bị CHECK chặn');
CALL t_expect_error(CONCAT(@ins, '(1, NULL, NOW(), 0, 105.8, NULL)'), '3819,4025', 'Vĩ độ bằng 0 (GPS lỗi) bị chặn');
CALL t_expect_error(CONCAT(@ins, '(1, NULL, NOW(), NULL, 105.8, NULL)'), '1644,1048', 'Thiếu vĩ độ bị chặn');
CALL t_expect_error(CONCAT(@ins, '(3, NULL, NOW() + INTERVAL 2 MINUTE, NULL, 105.8, NULL), ',
                                 '(3, NULL, NOW() + INTERVAL 3 MINUTE, 21.01, 105.81, NULL)'),
                    '1644', 'Lô có NULL ở chế độ không strict không bị đổi thành 0');
CALL t_expect_error(CONCAT(@ins, '(1, NULL, NOW(), 21, 105.8, -5)'), '3819,4025', 'Hướng âm bị CHECK chặn, không bị đổi thành 0');
CALL t_expect_error(CONCAT(@ins, '(999999, NULL, NOW(), 21, 105.8, NULL)'), '1644', 'bus_id không tồn tại bị chặn');
CALL t_expect_error(CONCAT(@ins, '(1, NULL, NOW() + INTERVAL 1 HOUR, 21, 105.8, NULL)'), '1644',
                    'Đồng hồ thiết bị nhanh hơn 5 phút bị chặn');
CALL t_expect_error(CONCAT(@ins, '(3, ', @trip, ', NOW(), 21, 105.8, NULL)'), '1644', 'trip_id của xe khác bị chặn');

SET @gps_before = (SELECT COUNT(*) FROM gps_record);
CALL t_expect_error(CONCAT(@ins, '(3, NULL, NOW() + INTERVAL 2 MINUTE, 21.01, 105.81, NULL), ',
                                 '(999999, NULL, NOW(), 21.02, 105.82, NULL)'), '1644', 'Lô có 1 dòng hỏng bị từ chối cả lô');
CALL t_assert((SELECT COUNT(*) FROM gps_record) = @gps_before, 'Lô bị từ chối không để lại dòng nào');

-- -----------------------------------------------------------------------------
-- B. Chuyến xe
-- -----------------------------------------------------------------------------
INSERT INTO trip (route_id, bus_id, driver_id, scheduled_departure_at, scheduled_arrival_at)
VALUES (1, @bus, 2, NOW() + INTERVAL 1 HOUR, NOW() + INTERVAL 2 HOUR);
SET @trip2 = LAST_INSERT_ID();
CALL t_expect_error(CONCAT('UPDATE trip SET status = ''running'' WHERE trip_id = ', @trip2), '1062',
                    'Một xe không thể có 2 chuyến đang chạy');
UPDATE trip SET status = 'completed' WHERE trip_id = @trip2;
CALL t_assert((SELECT actual_arrival_at IS NOT NULL AND delay_minutes < 0 FROM trip WHERE trip_id = @trip2),
              'Kết thúc chuyến tự ghi giờ đến thực tế và tính delay_minutes');

SET @trips_before = (SELECT COUNT(*) FROM trip);
CALL sp_generate_trips(CURDATE());
CALL t_assert((SELECT COUNT(*) FROM trip) = @trips_before, 'sp_generate_trips chạy lại không sinh chuyến trùng');

-- -----------------------------------------------------------------------------
-- C. Quẹt vé (xe 1 đang chạy tuyến R01, xe 3 đang chạy tuyến R02, xe 5 không chạy chuyến nào)
-- -----------------------------------------------------------------------------
INSERT INTO ticket (ticket_code, passenger_id, trip_id, seat_number, original_price, valid_from, valid_to, status) VALUES
  ('T-SINGLE',  1, NULL,  NULL,  8000, NOW() - INTERVAL 1 HOUR, NOW() + INTERVAL 1 DAY,      'paid'),
  ('T-UNPAID',  1, NULL,  NULL,  8000, NOW() - INTERVAL 1 HOUR, NOW() + INTERVAL 1 DAY,      'unpaid'),
  ('T-CANCEL',  1, NULL,  NULL,  8000, NOW() - INTERVAL 1 HOUR, NOW() + INTERVAL 1 DAY,      'cancelled'),
  ('T-EXPIRED', 1, NULL,  NULL,  8000, NOW() - INTERVAL 2 DAY,  NOW() - INTERVAL 1 MINUTE,   'paid'),
  ('T-TRIP',    1, @trip, 'B01', 15000, NOW() - INTERVAL 1 HOUR, NOW() + INTERVAL 1 DAY,     'paid');
INSERT INTO ticket (ticket_code, passenger_id, ticket_type, route_id, original_price, discount_rate,
                    valid_from, valid_to, max_rides, status) VALUES
  ('T-MONTH-R02', 2, 'monthly', 2, 140000, 50, NOW() - INTERVAL 1 DAY, NOW() + INTERVAL 29 DAY, NULL, 'paid');

CALL t_scan('T-SINGLE', 1, NOW(),                      'accepted',  'Vé lượt hợp lệ');
CALL t_scan('T-SINGLE', 1, NOW() + INTERVAL 3 SECOND,  'duplicate', 'Chạm lại trong 10 giây trên cùng xe');
CALL t_scan('T-SINGLE', 3, NOW() + INTERVAL 1 MINUTE,  'used_up',   'Vé lượt đã dùng, quẹt ở xe khác');
CALL t_assert((SELECT rides_used FROM ticket WHERE ticket_code = 'T-SINGLE') = 1, 'Chỉ lượt accepted mới trừ lượt đi');
CALL t_scan('T-EXPIRED', 1, NOW(), 'expired',    'Vé quá valid_to');
CALL t_scan('T-UNPAID',  1, NOW(), 'unpaid',     'Vé chưa thanh toán');
CALL t_scan('T-CANCEL',  1, NOW(), 'cancelled',  'Vé đã hủy');
CALL t_scan('KHONG-CO',  1, NOW(), 'not_found',  'Mã vé không tồn tại');
CALL t_scan('T-TRIP',    3, NOW(), 'wrong_trip', 'Vé đặt cho chuyến của xe 1 quẹt trên xe 3');
CALL t_scan('T-TRIP',    1, NOW(), 'accepted',   'Vé đặt chỗ quẹt đúng chuyến');
CALL t_scan('T-MONTH-R02', 1, NOW(), 'wrong_route', 'Vé tháng tuyến R02 quẹt trên xe tuyến R01');
CALL t_scan('T-MONTH-R02', 5, NOW(), 'wrong_route', 'Vé tháng 1 tuyến quẹt trên xe không chạy chuyến nào');
CALL t_scan('T-MONTH-R02', 3, NOW(), 'accepted',    'Vé tháng đúng tuyến');
CALL t_scan('T-MONTH-R02', 3, NOW() + INTERVAL 30 SECOND, 'accepted', 'Vé tháng đi lượt tiếp theo');
CALL t_assert((SELECT rides_used FROM ticket WHERE ticket_code = 'T-MONTH-R02') = 2, 'Vé tháng không giới hạn lượt');
CALL t_assert((SELECT ticket_id IS NULL FROM ticket_scan_record WHERE scanned_code = 'KHONG-CO'),
              'Lượt quẹt mã lạ vẫn được ghi log để đối soát');
CALL t_expect_error('CALL sp_scan_ticket(''T-SINGLE'', 999999, NOW())', '1644', 'Máy quẹt gửi bus_id lạ bị từ chối');
CALL t_expect_error('CALL sp_scan_ticket(''T-MONTH-R02'', 3, NOW() - INTERVAL 1 HOUR)', '1644',
                    'Máy quẹt gửi giờ lệch quá 5 phút bị từ chối (chống né hạn vé)');

SET @seat_sql = CONCAT('INSERT INTO ticket (ticket_code, trip_id, seat_number, original_price, valid_to, status) ',
                       'VALUES (''T-TRIP-2'', ', @trip, ', ''B01'', 15000, NOW() + INTERVAL 1 DAY, ''paid'')');
CALL t_expect_error(@seat_sql, '1062', 'Không bán trùng ghế của cùng một chuyến');
UPDATE ticket SET status = 'cancelled' WHERE ticket_code = 'T-TRIP';
PREPARE seat_stmt FROM @seat_sql; EXECUTE seat_stmt; DEALLOCATE PREPARE seat_stmt;
CALL t_assert((SELECT COUNT(*) FROM ticket WHERE ticket_code = 'T-TRIP-2') = 1, 'Vé hủy trả ghế, bán lại được');

-- -----------------------------------------------------------------------------
-- D. Đo tải: 200 xe x 300 nhịp (5 giây/nhịp = 25 phút dữ liệu) = 60.000 điểm, lô 200 dòng/lệnh
-- -----------------------------------------------------------------------------
INSERT INTO bus (bus_code, license_plate, seating_capacity)
SELECT CONCAT('LT-', LPAD(n, 3, '0')), CONCAT('LT-', LPAD(n, 3, '0')), 40
  FROM (SELECT a.d + 10 * b.d + 100 * c.d + 1 AS n
          FROM (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
                UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) a
         CROSS JOIN (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
                UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
         CROSS JOIN (SELECT 0 AS d UNION ALL SELECT 1) c) x
 WHERE n <= 200
 ORDER BY n;
CALL t_assert((SELECT MIN(bus_id) = 7 AND COUNT(*) = 200 FROM bus WHERE bus_code LIKE 'LT-%'),
              'Tạo 200 xe giả lập, bus_id 7..206 (khớp lệnh mysqlslap ở đầu file)');

SET @rows_before = (SELECT COUNT(*) FROM gps_record);
SET @t_base = NOW() - INTERVAL 30 MINUTE;
SET @t_start = SYSDATE(6);
CALL t_fleet_ticks(300, @t_base);
SET @ingest_sec = TIMESTAMPDIFF(MICROSECOND, @t_start, SYSDATE(6)) / 1000000;
SET @rows_ingested = (SELECT COUNT(*) FROM gps_record) - @rows_before;
CALL t_assert(@rows_ingested = 60000, 'Ghi đủ 60.000 điểm GPS');
CALL t_assert((SELECT COUNT(*) FROM bus_live_location l JOIN bus b ON b.bus_id = l.bus_id
                WHERE b.bus_code LIKE 'LT-%' AND l.recorded_at = @t_base + INTERVAL 299 * 5 SECOND) = 200,
              'Sau tải, vị trí realtime của cả 200 xe là điểm mới nhất');

SET @t_start = SYSDATE(6);
SELECT COUNT(*) INTO @online FROM v_bus_realtime WHERE is_online = 1;
SET @map_ms = TIMESTAMPDIFF(MICROSECOND, @t_start, SYSDATE(6)) / 1000;
CALL t_assert(@online >= 200, 'Bản đồ realtime thấy đủ 200 xe giả lập đang online');

SET @t_start = SYSDATE(6);
SELECT COUNT(*) INTO @traj_points FROM gps_record
 WHERE bus_id = 7 AND recorded_at >= NOW() - INTERVAL 1 DAY AND recorded_at < NOW() + INTERVAL 1 SECOND;
SET @traj_ms = TIMESTAMPDIFF(MICROSECOND, @t_start, SYSDATE(6)) / 1000;
CALL t_assert(@traj_points = 300, 'Quỹ đạo 1 xe trong 1 ngày đọc đủ 300 điểm');

-- -----------------------------------------------------------------------------
-- E. Phân vùng: bảo trì lặp lại an toàn, xóa dữ liệu hết hạn bằng DROP PARTITION
-- -----------------------------------------------------------------------------
SET @parts = (SELECT COUNT(*) FROM information_schema.PARTITIONS
               WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gps_record');
SET @gcml_before = @@SESSION.group_concat_max_len;
CALL sp_maintain_gps_partitions(7, 3);
CALL t_assert(@parts >= 12 AND @parts = (SELECT COUNT(*) FROM information_schema.PARTITIONS
                                          WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gps_record'),
              'Có phân vùng 7 ngày qua + 3 ngày tới, chạy bảo trì lại không đổi gì');
CALL t_assert(@@SESSION.group_concat_max_len = @gcml_before, 'Bảo trì phân vùng trả biến phiên về như cũ');

INSERT INTO gps_record (bus_id, recorded_at, latitude, longitude)
VALUES (2, NOW() - INTERVAL 5 DAY, 21.000000, 105.800000) ON DUPLICATE KEY UPDATE gps_id = gps_id;
CALL sp_maintain_gps_partitions(2, 3);  -- rút hạn lưu còn 2 ngày
CALL t_assert((SELECT COUNT(*) FROM gps_record WHERE recorded_at < CURDATE() - INTERVAL 2 DAY) = 0,
              'DROP PARTITION xóa sạch GPS cũ hơn hạn lưu');
CALL t_assert((SELECT COUNT(*) FROM gps_record WHERE bus_id = 7) = 300, 'GPS trong hạn lưu còn nguyên');

-- -----------------------------------------------------------------------------
-- Kết quả đo (tham khảo: phụ thuộc máy và cấu hình InnoDB)
-- -----------------------------------------------------------------------------
SELECT @rows_ingested                       AS gps_rows_ingested,
       ROUND(@ingest_sec, 2)                AS ingest_seconds,
       ROUND(@rows_ingested / @ingest_sec)  AS gps_rows_per_second,
       ROUND(@map_ms, 1)                    AS live_map_query_ms,
       ROUND(@traj_ms, 1)                   AS trajectory_query_ms;

DROP PROCEDURE t_assert;
DROP PROCEDURE t_expect_error;
DROP PROCEDURE t_scan;
DROP PROCEDURE t_fleet_ticks;

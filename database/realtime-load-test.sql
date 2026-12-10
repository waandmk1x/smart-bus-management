-- =============================================================================
-- Smart Bus Management - realtime-load-test.sql
-- Bộ test tự kiểm cho schema.sql: 2 hàm, 4 thủ tục, trigger, các CHECK/UNIQUE, kèm phần đo tải.
-- Chạy trên DB vừa import schema.sql, KHÔNG cần data.sql (file tự tạo dữ liệu mã >= 9000 và tự xóa khi xong):
--   mysql -uroot < database/schema.sql
--   mysql -uroot -N < database/realtime-load-test.sql
-- Kết quả: mỗi test in 1 dòng "PASS: ..." hoặc "FAIL: ...", dòng cuối "TỔNG KẾT: ... PASS, ... FAIL".
-- Có FAIL thì file kết thúc bằng lỗi nên mysql CLI trả mã thoát khác 0.
-- Dùng mysql CLI, không dùng phpMyAdmin (file có nhiều SELECT trả kết quả). Chạy xong nên import lại schema.sql
-- để đưa bộ đếm AUTO_INCREMENT về 1 (test dùng id >= 9000, 20.000 dòng GPS và 10.000 lượt quẹt).
-- KHÔNG chạy trên DB của stack realtime đang chạy: phần dọn dẹp xóa mọi dòng mã >= 9000 (chuyến thật đạt 9000 sau vài giờ).
-- =============================================================================
SET NAMES utf8mb4;
USE smart_bus_db;

DROP PROCEDURE IF EXISTS t_eq;
DROP PROCEDURE IF EXISTS t_expect_error;
DROP PROCEDURE IF EXISTS t_cleanup;
DROP PROCEDURE IF EXISTS t_fixture;
DROP PROCEDURE IF EXISTS t_scan;
DROP PROCEDURE IF EXISTS t_run_functions;
DROP PROCEDURE IF EXISTS t_run_gps;
DROP PROCEDURE IF EXISTS t_add_scans;
DROP PROCEDURE IF EXISTS t_run_close;
DROP PROCEDURE IF EXISTS t_run_tickets;
DROP PROCEDURE IF EXISTS t_run_forecast;
DROP PROCEDURE IF EXISTS t_run_constraints;
DROP PROCEDURE IF EXISTS t_run_load;
DROP PROCEDURE IF EXISTS t_finish;
SET @t_pass = 0, @t_fail = 0;

DELIMITER $$

-- So sánh thực tế với mong đợi (so sánh NULL-safe, dạng chuỗi), in PASS/FAIL, cộng bộ đếm
CREATE PROCEDURE t_eq(IN p_actual VARCHAR(200), IN p_expected VARCHAR(200), IN p_name VARCHAR(200))
BEGIN
  IF p_actual <=> p_expected THEN
    SET @t_pass = @t_pass + 1;
    SELECT CONCAT('PASS: ', p_name) AS ketqua;
  ELSE
    SET @t_fail = @t_fail + 1;
    SELECT CONCAT('FAIL: ', p_name, ' (thực tế=', COALESCE(p_actual, 'NULL'), ', mong đợi=', COALESCE(p_expected, 'NULL'), ')') AS ketqua;
  END IF;
END$$

-- Chạy 1 câu SQL, PHẢI lỗi đúng loại: dup = trùng UNIQUE/PK (1062), check = vi phạm CHECK (4025 MariaDB / 3819 MySQL),
-- fk = vi phạm khóa ngoại (1452), enum = giá trị ngoài ENUM (1265), signal = thủ tục tự báo lỗi (1644).
-- Dùng PREPARE nên chạy được trong thủ tục.
CREATE PROCEDURE t_expect_error(IN p_sql TEXT, IN p_kind VARCHAR(10), IN p_name VARCHAR(200))
BEGIN
  DECLARE v_errno INT DEFAULT 0;
  -- 1265 (ngoài ENUM) mang SQLSTATE 01000 thuộc lớp SQLWARNING nên phải bắt cả 2 lớp
  DECLARE CONTINUE HANDLER FOR SQLEXCEPTION, SQLWARNING GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO;
  SET @t_sql = p_sql;
  PREPARE t_st FROM @t_sql;
  EXECUTE t_st;
  DEALLOCATE PREPARE t_st;
  CALL t_eq(CASE WHEN v_errno = 0 THEN 'khong-loi'
                 WHEN p_kind = 'dup' AND v_errno = 1062 THEN 'dung'
                 WHEN p_kind = 'check' AND v_errno IN (4025, 3819) THEN 'dung'
                 WHEN p_kind = 'fk' AND v_errno = 1452 THEN 'dung'
                 WHEN p_kind = 'enum' AND v_errno = 1265 THEN 'dung'
                 WHEN p_kind = 'signal' AND v_errno = 1644 THEN 'dung'
                 ELSE CONCAT('loi-', v_errno) END, 'dung', p_name);
END$$

-- Xóa mọi dữ liệu test (mã >= 9000), theo thứ tự con trước cha
CREATE PROCEDURE t_cleanup()
BEGIN
  DELETE FROM CROWD_FORECAST WHERE trip_id >= 9000;
  DELETE FROM TICKET_SCAN WHERE bus_id >= 9000;
  DELETE FROM TICKET WHERE ticket_code LIKE 'T-%' OR ticket_code LIKE 'LT-%';
  DELETE FROM GPS_LOG WHERE bus_id >= 9000;
  DELETE FROM BUS_STATE WHERE bus_id >= 9000;
  DELETE FROM TRAFFIC_STATUS WHERE segment_id >= 9000;
  DELETE FROM TRIP WHERE trip_id >= 9000;
  DELETE FROM ROUTE_STOP WHERE route_id >= 9000;
  DELETE FROM STOP WHERE stop_id >= 9000;
  DELETE FROM SEGMENT WHERE segment_id >= 9000;
  DELETE FROM ROAD WHERE road_id >= 9000;
  DELETE FROM ROUTE WHERE route_id >= 9000;
  DELETE FROM BUS WHERE bus_id >= 9000;
  DELETE FROM DRIVER WHERE driver_id >= 9000;
END$$

-- Dữ liệu nền: 1 đường, 3 đoạn, 3 trạm, 2 tuyến, 4 xe, 1 tài xế, 4 chuyến
CREATE PROCEDURE t_fixture()
BEGIN
  INSERT INTO ROAD (road_id, road_name, speed_limit, lanes_count) VALUES (9001, 'Đường thử', 50, 2);
  INSERT INTO SEGMENT (segment_id, road_id, segment_name, start_lat, start_lng, end_lat, end_lng, length_m, external_ref) VALUES
    (9001, 9001, 'Đoạn thử 1', 21.03, 105.79, 21.04, 105.80, 500, 'T-EDGE-1'),
    (9002, 9001, 'Đoạn thử 2', 21.04, 105.80, 21.05, 105.81, 700, 'T-EDGE-2'),
    (9003, 9001, 'Đoạn thử 3', 21.05, 105.81, 21.06, 105.82, 900, NULL);
  INSERT INTO STOP (stop_id, segment_id, stop_name, lat, lng, external_ref) VALUES
    (9001, 9001, 'Trạm thử 1', 21.030, 105.790, 'T-STOP-1'),
    (9002, 9002, 'Trạm thử 2', 21.040, 105.800, 'T-STOP-2'),
    (9003, 9003, 'Trạm thử 3', 21.050, 105.810, NULL);
  INSERT INTO ROUTE (route_id, route_name, start_point, end_point) VALUES (9001, 'Tuyến thử', 'A', 'B'), (9002, 'Tuyến thử 2', 'B', 'A');
  INSERT INTO ROUTE_STOP (route_id, direction, stop_id, stop_order) VALUES
    (9001, 'outbound', 9001, 1), (9001, 'outbound', 9002, 2), (9001, 'outbound', 9003, 3),
    (9002, 'outbound', 9003, 1), (9002, 'outbound', 9001, 2);
  INSERT INTO BUS (bus_id, license_plate, seating_capacity, standing_capacity) VALUES
    (9001, 'T-0001', 20, 30), (9002, 'T-0002', NULL, NULL), (9003, 'T-0003', 20, 30), (9004, 'T-0004', 20, 30);
  INSERT INTO DRIVER (driver_id, full_name, phone, license_number, license_expiry)
    VALUES (9001, 'Tài xế thử', '0900000000', 'T-LIC-1', '2099-01-01');
  INSERT INTO TRIP (trip_id, route_id, bus_id, driver_id, sched_dep_time, sched_arr_time) VALUES
    (9001, 9001, 9001, 9001, '2030-01-15 07:00:00', '2030-01-15 07:40:00'),
    (9002, 9001, 9002, 9001, '2030-01-15 07:00:00', '2030-01-15 07:40:00'),
    (9003, 9001, 9003, 9001, '2030-01-15 07:00:00', '2030-01-15 07:40:00'),
    (9004, 9002, 9004, 9001, '2030-01-15 07:00:00', '2030-01-15 07:40:00');
END$$

-- Quẹt vé, kết quả ở biến @t_r, cước chặng ở @t_f (người gọi so sánh bằng t_eq)
CREATE PROCEDURE t_scan(IN p_code VARCHAR(32), IN p_bus INT, IN p_trip INT, IN p_stop INT, IN p_type VARCHAR(10), IN p_at DATETIME)
BEGIN
  CALL sp_validate_and_scan_ticket(p_code, p_bus, p_trip, p_stop, p_type, p_at, @t_r, @t_f);
END$$

-- Ghi thẳng p_n lượt quẹt VALID (không qua thủ tục) cho bài test dự báo; mỗi lượt cách nhau 1 giây
CREATE PROCEDURE t_add_scans(IN p_trip INT, IN p_stop INT, IN p_type VARCHAR(10), IN p_n INT, IN p_at DATETIME, IN p_result VARCHAR(30))
BEGIN
  DECLARE i INT DEFAULT 0;
  WHILE i < p_n DO
    INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result)
    VALUES (NULL, CONCAT('F-', p_trip, '-', p_stop, '-', p_type, '-', i), 9001, p_trip, p_stop, p_type, p_at + INTERVAL i SECOND, p_result);
    SET i = i + 1;
  END WHILE;
END$$

-- ===== Hàm =====
CREATE PROCEDURE t_run_functions()
BEGIN
  CALL t_eq(fn_calc_final_ticket_price(10000, 0.5), 5000, 'fn_calc_final_ticket_price: giảm 50%');
  CALL t_eq(fn_calc_final_ticket_price(7000, NULL), 7000, 'fn_calc_final_ticket_price: giảm giá NULL coi như 0');
  CALL t_eq(fn_calc_final_ticket_price(7000, 1), 0, 'fn_calc_final_ticket_price: miễn phí 100%');
  CALL t_eq(fn_calc_final_ticket_price(10000, 0.333), 6670, 'fn_calc_final_ticket_price: làm tròn');
  -- Xe 9001 chứa 20 + 30 = 50 khách
  CALL t_eq(fn_get_crowd_level(10, 9001), 'low', 'fn_get_crowd_level: 10/50 = low');
  CALL t_eq(fn_get_crowd_level(20, 9001), 'medium', 'fn_get_crowd_level: 20/50 = 0,4 thuộc medium');
  CALL t_eq(fn_get_crowd_level(37, 9001), 'medium', 'fn_get_crowd_level: 37/50 = medium');
  CALL t_eq(fn_get_crowd_level(38, 9001), 'high', 'fn_get_crowd_level: 38/50 = high');
  CALL t_eq(fn_get_crowd_level(50, 9001), 'high', 'fn_get_crowd_level: đúng sức chứa = high');
  CALL t_eq(fn_get_crowd_level(51, 9001), 'full', 'fn_get_crowd_level: vượt sức chứa = full');
  CALL t_eq(fn_get_crowd_level(5, 9002), 'unknown', 'fn_get_crowd_level: xe không có sức chứa = unknown');
  CALL t_eq(fn_get_crowd_level(5, 987654), 'unknown', 'fn_get_crowd_level: xe không tồn tại = unknown');
END$$

-- ===== sp_ingest_gps_signal =====
CREATE PROCEDURE t_run_gps()
BEGIN
  CALL sp_ingest_gps_signal(9001, 9001, 9001, 9002, 21.0300000, 105.7900000, 30, 90, 60, '2030-01-15 07:05:10');
  CALL t_eq((SELECT COUNT(*) FROM GPS_LOG WHERE bus_id = 9001), 1, 'GPS: gói đầu tiên tạo 1 dòng GPS_LOG');
  CALL t_eq((SELECT CONCAT(lat, '|', updated_at, '|', signal_status, '|', next_stop_id) FROM BUS_STATE WHERE bus_id = 9001),
            '21.0300000|2030-01-15 07:05:10|online|9002', 'GPS: BUS_STATE được tạo, online');
  CALL sp_ingest_gps_signal(9001, 9001, 9001, 9002, 21.0300000, 105.7900000, 30, 90, 60, '2030-01-15 07:05:10');
  CALL t_eq((SELECT COUNT(*) FROM GPS_LOG WHERE bus_id = 9001), 1, 'GPS: gửi lại đúng gói cũ KHÔNG tạo dòng mới');
  CALL sp_ingest_gps_signal(9001, 9001, 9001, 9002, 22.5000000, 105.7900000, 99, 90, 60, '2030-01-15 07:05:10');
  CALL t_eq((SELECT CONCAT(COUNT(*), '|', CAST(ROUND(MAX(lat)) AS SIGNED)) FROM GPS_LOG WHERE bus_id = 9001), '1|21',
            'GPS: cùng (xe, thời điểm) nhưng nội dung khác thì giữ bản đầu');
  CALL sp_ingest_gps_signal(9001, 9001, 9002, 9003, 21.0400000, 105.8000000, 35, 91, 40, '2030-01-15 07:05:15');
  CALL t_eq((SELECT CONCAT(lat, '|', updated_at, '|', segment_id) FROM BUS_STATE WHERE bus_id = 9001),
            '21.0400000|2030-01-15 07:05:15|9002', 'GPS: gói mới hơn ghi đè BUS_STATE');
  CALL sp_ingest_gps_signal(9001, 9001, 9001, 9002, 21.0500000, 105.8100000, 20, 92, 90, '2030-01-15 07:05:12');
  CALL t_eq((SELECT COUNT(*) FROM GPS_LOG WHERE bus_id = 9001), 3, 'GPS: gói đến muộn vẫn được lưu vào GPS_LOG');
  CALL t_eq((SELECT CONCAT(lat, '|', updated_at) FROM BUS_STATE WHERE bus_id = 9001),
            '21.0400000|2030-01-15 07:05:15', 'GPS: gói đến muộn KHÔNG ghi đè BUS_STATE');
  UPDATE BUS_STATE SET signal_status = 'offline' WHERE bus_id = 9001;
  CALL sp_ingest_gps_signal(9001, 9001, 9001, 9002, 21.0450000, 105.8050000, 20, 92, 90, '2030-01-15 07:05:13');
  CALL t_eq((SELECT signal_status FROM BUS_STATE WHERE bus_id = 9001), 'offline', 'GPS: gói cũ không kéo trạng thái offline về online');
  CALL sp_ingest_gps_signal(9001, 9001, 9002, 9003, 21.0600000, 105.8200000, 20, 92, 30, '2030-01-15 07:05:20');
  CALL t_eq((SELECT signal_status FROM BUS_STATE WHERE bus_id = 9001), 'online', 'GPS: gói mới đưa trạng thái về online');
END$$

-- ===== sp_validate_and_scan_ticket: tap_in / tap_out =====
CREATE PROCEDURE t_run_tickets()
BEGIN
  DECLARE v_t DATETIME DEFAULT '2030-01-15 08:00:00';
  INSERT INTO TICKET (ticket_id, ticket_code, ticket_type, route_id, original_price, discount_rate, valid_from, valid_to, max_rides, rides_used, status) VALUES
    (9001, 'T-ONE',      'Vé lượt', NULL, 7000, 0, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 1, 0, 'active'),
    (9002, 'T-OFF',      'Vé lượt', NULL, 7000, 0, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 1, 0, 'inactive'),
    (9003, 'T-EXPIRED',  'Vé ngày', NULL, 30000, 0, '2030-01-14 00:00:00', '2030-01-14 23:59:59', NULL, 0, 'active'),
    (9004, 'T-MULTI',    'Vé lượt', NULL, 7000, 0, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 3, 0, 'active'),
    (9005, 'T-FREE',     'Vé tháng', NULL, 200000, 0, '2030-01-01 00:00:00', '2030-01-31 23:59:59', NULL, 0, 'active'),
    (9006, 'T-FULL',     'Vé lượt', NULL, 7000, 0, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 1, 1, 'active'),
    (9007, 'T-ROLLBACK', 'Vé lượt', NULL, 7000, 0, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 5, 0, 'active'),
    (9008, 'T-FUTURE',   'Vé ngày', NULL, 30000, 0, '2030-01-16 00:00:00', '2030-01-16 23:59:59', NULL, 0, 'active'),
    (9009, 'T-ROUTE',    'Vé tháng', 9001, 200000, 0, '2030-01-01 00:00:00', '2030-01-31 23:59:59', NULL, 0, 'active'),
    (9010, 'T-OTHER',    'Vé tháng', 9002, 200000, 0, '2030-01-01 00:00:00', '2030-01-31 23:59:59', NULL, 0, 'active'),
    (9011, 'T-DISC',     'Vé lượt', NULL, 10000, 0.5, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 1, 0, 'active');
  UPDATE BUS_STATE SET passenger_count = 0 WHERE bus_id = 9001;

  -- tap_in hợp lệ: vé chuyển in_transit, +1 khách
  CALL t_scan('T-ONE', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(@t_r, 'VALID', 'tap_in: vé hợp lệ -> VALID');
  CALL t_eq((SELECT CONCAT(rides_used, '|', status) FROM TICKET WHERE ticket_id = 9001), '1|in_transit', 'tap_in: rides_used + 1, vé chuyển in_transit');
  CALL t_eq((SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9001), 1, 'tap_in: BUS_STATE.passenger_count + 1');
  CALL t_eq((SELECT CONCAT(ticket_id, '|', stop_id, '|', scan_type, '|', trip_id) FROM TICKET_SCAN WHERE scanned_code = 'T-ONE'),
            '9001|9001|tap_in|9001', 'tap_in: TICKET_SCAN ghi đủ vé, trạm, loại quẹt, chuyến');
  CALL t_scan('T-ONE', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(CONCAT(@t_r, '|', (SELECT COUNT(*) FROM TICKET_SCAN WHERE scanned_code = 'T-ONE'), '|',
                   (SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9001)), 'VALID|1|1',
            'tap_in gửi lại: trả kết quả cũ, không thêm dòng, không cộng khách lần 2');
  CALL t_scan('T-ONE', 9001, 9001, 9002, 'tap_in', v_t + INTERVAL 1 MINUTE);
  CALL t_eq(@t_r, 'ALREADY_IN_TRANSIT', 'tap_in: vé đang trên xe -> ALREADY_IN_TRANSIT');
  CALL t_scan('T-ONE', 9002, 9002, 9002, 'tap_out', v_t + INTERVAL 2 MINUTE);
  CALL t_eq(@t_r, 'TRIP_MISMATCH', 'tap_out: khác chuyến của lượt tap_in -> TRIP_MISMATCH');

  -- tap_out hợp lệ: đi hết 2/2 chặng -> cước = giá vé; vé 1 lượt hết lượt -> inactive; -1 khách
  CALL t_scan('T-ONE', 9001, 9001, 9003, 'tap_out', v_t + INTERVAL 10 MINUTE);
  CALL t_eq(CONCAT(@t_r, '|', @t_f), 'VALID|7000', 'tap_out: VALID, cước chặng 2/2 chặng = 7000');
  CALL t_eq((SELECT CONCAT(rides_used, '|', status) FROM TICKET WHERE ticket_id = 9001), '1|inactive', 'tap_out: vé hết lượt chuyển inactive');
  CALL t_eq((SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9001), 0, 'tap_out: BUS_STATE.passenger_count - 1');
  CALL t_scan('T-ONE', 9001, 9001, 9003, 'tap_out', v_t + INTERVAL 10 MINUTE);
  CALL t_eq(CONCAT(@t_r, '|', (SELECT COUNT(*) FROM TICKET_SCAN WHERE scanned_code = 'T-ONE' AND scan_type = 'tap_out' AND result = 'VALID'), '|',
                   (SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9001)), 'VALID|1|0',
            'tap_out gửi lại: không thêm dòng, không trừ khách lần 2');
  CALL t_scan('T-ONE', 9001, 9001, 9003, 'tap_out', v_t + INTERVAL 11 MINUTE);
  CALL t_eq(@t_r, 'NOT_IN_TRANSIT', 'tap_out: vé không ở trên xe -> NOT_IN_TRANSIT');
  CALL t_scan('T-ONE', 9001, 9001, 9001, 'tap_in', v_t + INTERVAL 12 MINUTE);
  CALL t_eq(@t_r, 'TICKET_INACTIVE', 'tap_in: vé đã dùng hết lượt -> TICKET_INACTIVE');

  -- các nhánh từ chối tap_in
  CALL t_scan('T-OFF', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(@t_r, 'TICKET_INACTIVE', 'tap_in: vé inactive -> TICKET_INACTIVE');
  CALL t_scan('KHONG-CO', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_scan('KHONG-CO', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(CONCAT(@t_r, '|', (SELECT CONCAT(COUNT(*), '|', COALESCE(MAX(ticket_id), 'NULL')) FROM TICKET_SCAN WHERE scanned_code = 'KHONG-CO')),
            'INVALID_CODE|1|NULL', 'Mã không tồn tại -> INVALID_CODE, gửi lại chỉ 1 dòng, ticket_id NULL');
  CALL t_scan('T-EXPIRED', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(@t_r, 'EXPIRED', 'tap_in: quá hạn -> EXPIRED');
  CALL t_scan('T-FUTURE', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(@t_r, 'EXPIRED', 'tap_in: chưa tới ngày hiệu lực -> EXPIRED');
  CALL t_scan('T-FULL', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(@t_r, 'NO_RIDES_LEFT', 'tap_in: vé active nhưng hết lượt -> NO_RIDES_LEFT');
  CALL t_scan('T-FREE', 9001, NULL, 9001, 'tap_in', v_t);
  CALL t_eq(@t_r, 'TRIP_NOT_FOUND', 'tap_in: không xác định được chuyến -> TRIP_NOT_FOUND');
  CALL t_scan('T-FREE', 9001, 987654, 9001, 'tap_in', v_t + INTERVAL 3 SECOND);
  CALL t_eq(CONCAT(@t_r, '|', (SELECT COALESCE(trip_id, 'NULL') FROM TICKET_SCAN WHERE scanned_code = 'T-FREE' AND result = 'TRIP_NOT_FOUND'
            AND scanned_at = v_t + INTERVAL 3 SECOND)), 'TRIP_NOT_FOUND|NULL', 'tap_in: chuyến không tồn tại -> TRIP_NOT_FOUND, lịch sử ghi trip_id NULL');
  CALL t_eq((SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9001), 0, 'tap_in bị từ chối không cộng khách');

  -- vé theo tuyến / liên tuyến
  CALL t_scan('T-OTHER', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(CONCAT(@t_r, '|', (SELECT status FROM TICKET WHERE ticket_id = 9010)), 'WRONG_ROUTE|active',
            'Vé theo tuyến 9002 quẹt trên chuyến tuyến 9001 -> WRONG_ROUTE, vé giữ active');
  CALL t_scan('T-ROUTE', 9001, 9001, 9001, 'tap_in', v_t);
  CALL t_eq(@t_r, 'VALID', 'Vé theo tuyến 9001 quẹt đúng tuyến -> VALID');
  CALL t_scan('T-FREE', 9001, 9001, 9001, 'tap_in', v_t + INTERVAL 1 SECOND);
  CALL t_eq(@t_r, 'VALID', 'Vé liên tuyến (route_id NULL) -> VALID');
  CALL t_scan('T-FREE', 9001, 9001, 9002, 'tap_out', v_t + INTERVAL 5 MINUTE);
  CALL t_eq(CONCAT(@t_r, '|', @t_f, '|', (SELECT CONCAT(rides_used, '|', status) FROM TICKET WHERE ticket_id = 9005)), 'VALID|0|1|active',
            'tap_out vé tháng: cước 0 (trả trước), vé về active');

  -- cước chặng: vé 10.000 giảm 50%, đi 1/2 chặng -> 2.500 làm tròn lên 3.000
  CALL t_scan('T-DISC', 9001, 9001, 9001, 'tap_in', v_t + INTERVAL 2 SECOND);
  CALL t_scan('T-DISC', 9001, 9001, 9002, 'tap_out', v_t + INTERVAL 6 MINUTE);
  CALL t_eq(CONCAT(@t_r, '|', @t_f), 'VALID|3000', 'Cước chặng: 5.000 x 1/2 chặng làm tròn lên 3.000');
  CALL t_eq((SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9001), 1, 'Số khách = số vé còn in_transit trên xe (T-ROUTE)');

  -- vé 3 lượt: 3 vòng lên/xuống rồi hết
  CALL t_scan('T-MULTI', 9001, 9001, 9001, 'tap_in', v_t + INTERVAL 20 MINUTE);
  CALL t_scan('T-MULTI', 9001, 9001, 9002, 'tap_out', v_t + INTERVAL 21 MINUTE);
  CALL t_scan('T-MULTI', 9001, 9001, 9002, 'tap_in', v_t + INTERVAL 22 MINUTE);
  CALL t_scan('T-MULTI', 9001, 9001, 9003, 'tap_out', v_t + INTERVAL 23 MINUTE);
  CALL t_eq((SELECT CONCAT(rides_used, '|', status) FROM TICKET WHERE ticket_id = 9004), '2|active', 'Vé 3 lượt: sau 2 lượt vẫn active');
  CALL t_scan('T-MULTI', 9001, 9001, 9001, 'tap_in', v_t + INTERVAL 24 MINUTE);
  CALL t_scan('T-MULTI', 9001, 9001, 9003, 'tap_out', v_t + INTERVAL 25 MINUTE);
  CALL t_eq((SELECT CONCAT(rides_used, '|', status) FROM TICKET WHERE ticket_id = 9004), '3|inactive', 'Vé 3 lượt: lượt thứ 3 xuống xe thì inactive');
  CALL t_scan('T-MULTI', 9001, 9001, 9001, 'tap_in', v_t + INTERVAL 26 MINUTE);
  CALL t_eq(@t_r, 'TICKET_INACTIVE', 'Vé 3 lượt: lần lên thứ 4 bị từ chối');

  -- lỗi giữa chừng: xe không tồn tại làm INSERT TICKET_SCAN thất bại -> hoàn tác cả cập nhật vé
  CALL t_expect_error('CALL sp_validate_and_scan_ticket(''T-ROLLBACK'', 987654, 9001, 9001, ''tap_in'', ''2030-01-15 08:30:00'', @t_x, @t_y)', 'fk',
                      'Quẹt vé: xe không tồn tại bị từ chối (lỗi khóa ngoại)');
  CALL t_eq((SELECT CONCAT(rides_used, '|', status) FROM TICKET WHERE ticket_id = 9007), '0|active', 'Quẹt vé: lỗi giữa chừng thì ROLLBACK, vé không đổi');
  CALL t_expect_error('CALL sp_validate_and_scan_ticket(''T-ROLLBACK'', 9001, 9001, 9001, ''tap_x'', ''2030-01-15 08:31:00'', @t_x, @t_y)', 'signal',
                      'Quẹt vé: scan_type sai bị thủ tục từ chối');
END$$

-- ===== trg_trip_completed_reset_bus + sp_close_unclosed_tap_ins =====
CREATE PROCEDURE t_run_close()
BEGIN
  DECLARE v_t DATETIME DEFAULT '2030-01-15 07:05:00';
  INSERT INTO TICKET (ticket_id, ticket_code, ticket_type, original_price, valid_from, valid_to, max_rides, rides_used, status) VALUES
    (9021, 'T-C1', 'Vé tháng', 200000, '2030-01-01 00:00:00', '2030-01-31 23:59:59', NULL, 0, 'active'),
    (9022, 'T-C2', 'Vé lượt', 7000, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 1, 0, 'active'),
    (9023, 'T-C3', 'Vé lượt', 7000, '2030-01-15 00:00:00', '2030-01-15 23:59:59', 1, 0, 'active');
  CALL sp_ingest_gps_signal(9003, 9003, 9001, 9002, 21.03, 105.79, 20, 90, 60, v_t);
  CALL t_scan('T-C1', 9003, 9003, 9001, 'tap_in', v_t);
  CALL t_scan('T-C2', 9003, 9003, 9001, 'tap_in', v_t + INTERVAL 1 SECOND);
  CALL t_scan('T-C3', 9003, 9003, 9001, 'tap_in', v_t + INTERVAL 2 SECOND);
  CALL t_scan('T-C3', 9003, 9003, 9002, 'tap_out', v_t + INTERVAL 5 MINUTE);
  CALL t_eq((SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9003), 2, 'Chốt vé: trước khi về bến còn 2 khách quên quẹt xuống');

  UPDATE TRIP SET status = 'completed', actual_arr_time = '2030-01-15 07:40:00' WHERE trip_id = 9003;
  CALL t_eq((SELECT GROUP_CONCAT(CONCAT(scanned_code, '@', stop_id, '@', scanned_at) ORDER BY scanned_code)
             FROM TICKET_SCAN WHERE trip_id = 9003 AND result = 'AUTO_CLOSED'),
            'T-C1@9003@2030-01-15 07:40:00,T-C2@9003@2030-01-15 07:40:00',
            'Trigger: sinh tap_out AUTO_CLOSED tại trạm cuối, lúc xe về bến, đúng 2 vé quên quẹt');
  CALL t_eq((SELECT GROUP_CONCAT(status ORDER BY ticket_id) FROM TICKET WHERE ticket_id IN (9021, 9022, 9023)), 'active,inactive,inactive',
            'Trigger: vé tháng mở khóa (active), vé lượt đã dùng thành inactive');
  CALL t_eq((SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9003), 0, 'Trigger: BUS_STATE.passenger_count về 0');
  UPDATE TRIP SET status = 'completed', actual_dep_time = '2030-01-15 07:01:00' WHERE trip_id = 9003;
  CALL t_eq((SELECT COUNT(*) FROM TICKET_SCAN WHERE trip_id = 9003 AND result = 'AUTO_CLOSED'), 2, 'Trigger: chuyến đã completed cập nhật lại không chạy lần 2');
  CALL t_scan('T-C1', 9001, 9001, 9001, 'tap_in', '2030-01-15 09:00:00');
  CALL t_eq(@t_r, 'VALID', 'Trigger: vé tháng đã chốt quẹt lên chuyến sau được');

  -- xe đã nhận chuyến mới: hoàn thành chuyến cũ không xóa số khách của chuyến mới
  CALL sp_ingest_gps_signal(9002, 9004, 9001, 9002, 21.03, 105.79, 20, 90, 60, v_t);
  UPDATE BUS_STATE SET passenger_count = 5 WHERE bus_id = 9002;
  UPDATE TRIP SET status = 'completed' WHERE trip_id = 9002;
  CALL t_eq((SELECT passenger_count FROM BUS_STATE WHERE bus_id = 9002), 5, 'Trigger: BUS_STATE đang ở chuyến khác thì giữ nguyên số khách');
  -- hủy chuyến (inactive) không kích hoạt chốt vé
  CALL t_scan('T-C1', 9001, 9001, 9001, 'tap_out', '2030-01-15 09:05:00');
  CALL t_scan('T-C1', 9004, 9004, 9003, 'tap_in', '2030-01-15 09:10:00');
  UPDATE TRIP SET status = 'inactive' WHERE trip_id = 9004;
  CALL t_eq((SELECT status FROM TICKET WHERE ticket_id = 9021), 'in_transit', 'Trigger: chuyến bị hủy (inactive) không chốt vé');
  CALL t_scan('T-C2', 9003, 9003, 9002, 'tap_in', '2030-01-15 09:20:00');
  CALL t_eq(@t_r, 'TRIP_CLOSED', 'tap_in trên chuyến đã completed -> TRIP_CLOSED (vé không bị kẹt in_transit)');
END$$

-- ===== sp_generate_crowd_predictions (nguồn TICKET_SCAN) =====
-- Ví dụ tính tay (tuyến 9001, 3 trạm, khung 07:00). Số khách TRÊN XE sau mỗi trạm:
--   chuyến A (10/03): lên 10 | lên 5 xuống 3 | xuống 12   -> 10, 12, 0
--   chuyến B (11/03): lên 20 | xuống 4       | lên 2 xuống 18 -> 20, 16, 0
--   TB: trạm 1 = 15, trạm 2 = 14, trạm 3 = 0. Khung 08:00 chỉ có chuyến C: lên 7 ở trạm 1 -> 7, 0, 0.
-- Lượt bị từ chối (EXPIRED) không tính; tap_out cưỡng bức (AUTO_CLOSED) có tính.
CREATE PROCEDURE t_run_forecast()
BEGIN
  INSERT INTO TRIP (trip_id, route_id, bus_id, driver_id, sched_dep_time, sched_arr_time) VALUES
    (9101, 9001, 9001, 9001, '2030-03-10 07:00:00', '2030-03-10 07:40:00'),
    (9102, 9001, 9001, 9001, '2030-03-11 07:00:00', '2030-03-11 07:40:00'),
    (9103, 9001, 9001, 9001, '2030-03-12 08:00:00', '2030-03-12 08:40:00'),
    (9301, 9001, 9001, 9001, '2030-03-15 07:00:00', '2030-03-15 07:40:00'),
    (9302, 9001, 9001, 9001, '2030-03-15 08:00:00', '2030-03-15 08:40:00');
  CALL t_add_scans(9101, 9001, 'tap_in', 10, '2030-03-10 07:05:00', 'VALID');
  CALL t_add_scans(9101, 9002, 'tap_out', 3, '2030-03-10 07:10:00', 'VALID');
  CALL t_add_scans(9101, 9002, 'tap_in', 5, '2030-03-10 07:10:30', 'VALID');
  CALL t_add_scans(9101, 9002, 'tap_in', 4, '2030-03-10 07:11:00', 'EXPIRED');
  CALL t_add_scans(9101, 9003, 'tap_out', 11, '2030-03-10 07:15:00', 'VALID');
  CALL t_add_scans(9101, 9003, 'tap_out', 1, '2030-03-10 07:40:00', 'AUTO_CLOSED');
  -- chuyến B ghi cố ý lộn thứ tự để kiểm tra cộng dồn theo scanned_at chứ không theo thứ tự chèn
  CALL t_add_scans(9102, 9003, 'tap_in', 2, '2030-03-11 07:15:00', 'VALID');
  CALL t_add_scans(9102, 9003, 'tap_out', 18, '2030-03-11 07:15:30', 'VALID');
  CALL t_add_scans(9102, 9001, 'tap_in', 20, '2030-03-11 07:05:00', 'VALID');
  CALL t_add_scans(9102, 9002, 'tap_out', 4, '2030-03-11 07:10:00', 'VALID');
  CALL t_add_scans(9103, 9001, 'tap_in', 7, '2030-03-12 08:05:00', 'VALID');
  CALL sp_generate_crowd_predictions('2030-03-15');
  CALL t_eq((SELECT GROUP_CONCAT(predicted_count ORDER BY stop_id) FROM CROWD_FORECAST WHERE trip_id = 9301), '15,14,0',
            'Dự báo: khung 07:00 = TB số khách trên xe (15, 14, 0) khớp tính tay');
  CALL t_eq((SELECT GROUP_CONCAT(predicted_count ORDER BY stop_id) FROM CROWD_FORECAST WHERE trip_id = 9302), '7,0,0',
            'Dự báo: khung 08:00 chỉ có 1 chuyến lịch sử (7, 0, 0)');
  CALL sp_generate_crowd_predictions('2030-03-15');
  CALL t_eq((SELECT COUNT(*) FROM CROWD_FORECAST WHERE trip_id >= 9000), 6, 'Dự báo: chạy lại không nhân đôi dòng');
  CALL t_eq((SELECT COUNT(*) FROM CROWD_FORECAST WHERE trip_id IN (9101, 9102, 9103)), 0, 'Dự báo: chỉ sinh cho ngày mục tiêu');
END$$

-- ===== Ràng buộc, chỉ mục và kiểu cột =====
CREATE PROCEDURE t_run_constraints()
BEGIN
  CALL t_eq((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME NOT LIKE 'seed%'), 20,
            'CSDL có đúng 20 bảng (không còn PASSENGER_LOG)');
  CALL t_eq((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'TICKET' AND COLUMN_NAME = 'trip_id'), 0,
            'TICKET không còn cột trip_id');
  CALL t_eq((SELECT COLUMN_TYPE FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'TICKET' AND COLUMN_NAME = 'status'),
            'enum(''active'',''inactive'',''in_transit'')', 'TICKET.status có giá trị in_transit');
  CALL t_eq((SELECT COLUMN_TYPE FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'TICKET_SCAN' AND COLUMN_NAME = 'scan_type'),
            'enum(''tap_in'',''tap_out'')', 'TICKET_SCAN.scan_type là ENUM tap_in/tap_out');
  CALL t_eq((SELECT DATA_TYPE FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'GPS_LOG' AND COLUMN_NAME = 'gps_id'),
            'bigint', 'GPS_LOG.gps_id là BIGINT');
  CALL t_eq((SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE()
             AND INDEX_NAME IN ('uq_scan_ticket_trip_type_time', 'idx_scan_code_time', 'uq_segment_external_ref', 'uq_stop_external_ref')), 4,
            'Đủ 4 chỉ mục: chống quẹt lặp, tra mã vé, external_ref của SEGMENT/STOP');
  CALL t_expect_error('INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result) VALUES (9005, ''T-FREE'', 9001, 9001, 9002, ''tap_out'', ''2030-01-15 08:05:00'', ''VALID'')', 'dup',
                      'UNIQUE (ticket_id, trip_id, scan_type, scanned_at) chặn gói quẹt lặp');
  CALL t_expect_error('INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result) VALUES (NULL, ''x'', 9001, 9001, 987654, ''tap_in'', ''2030-01-15 08:05:00'', ''VALID'')', 'fk',
                      'TICKET_SCAN.stop_id là khóa ngoại tới STOP');
  CALL t_expect_error('INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result) VALUES (NULL, ''x'', 9001, 9001, 9001, ''tap_x'', ''2030-01-15 08:05:00'', ''VALID'')', 'enum',
                      'TICKET_SCAN.scan_type ngoài ENUM bị chặn');
  CALL t_expect_error('UPDATE TRIP SET status = ''done'' WHERE trip_id = 9002', 'enum', 'TRIP.status ngoài ENUM bị chặn');
  CALL t_expect_error('INSERT INTO GPS_LOG (bus_id, recorded_at, lat, lng) VALUES (9001, ''2030-01-15 07:05:10'', 21, 105)', 'dup',
                      'UNIQUE (bus_id, recorded_at) của GPS_LOG chặn dòng trùng');
  CALL t_expect_error('INSERT INTO SEGMENT (road_id, start_lat, start_lng, end_lat, end_lng, length_m, external_ref) VALUES (9001, 1, 1, 1, 1, 1, ''T-EDGE-1'')', 'dup',
                      'SEGMENT.external_ref là UNIQUE');
  CALL t_expect_error('INSERT INTO STOP (stop_name, lat, lng, external_ref) VALUES (''x'', 1, 1, ''T-STOP-1'')', 'dup',
                      'STOP.external_ref là UNIQUE');
  CALL t_eq((SELECT COUNT(*) FROM SEGMENT WHERE segment_id = 9003 AND external_ref IS NULL) + (SELECT COUNT(*) FROM STOP WHERE stop_id = 9003 AND external_ref IS NULL),
            2, 'external_ref cho phép nhiều dòng NULL');
  INSERT INTO TRAFFIC_STATUS (segment_id, avg_speed, congestion_level, active_buses, vehicle_count, measured_at) VALUES (9001, 30, 'smooth', 0, 12, '2030-01-15 07:00:00');
  INSERT INTO TRAFFIC_STATUS (segment_id, avg_speed, congestion_level, measured_at) VALUES (9002, 30, 'smooth', '2030-01-15 07:00:00');
  CALL t_eq((SELECT CONCAT(vehicle_count, '|', COALESCE((SELECT vehicle_count FROM TRAFFIC_STATUS WHERE segment_id = 9002), 'NULL'))
             FROM TRAFFIC_STATUS WHERE segment_id = 9001), '12|NULL', 'vehicle_count nhận số dương và NULL');
  CALL t_expect_error('UPDATE TRAFFIC_STATUS SET vehicle_count = -1 WHERE segment_id = 9001', 'check', 'CHECK vehicle_count >= 0');
  CALL t_expect_error('UPDATE TRAFFIC_STATUS SET avg_speed = -1 WHERE segment_id = 9001', 'check', 'CHECK avg_speed >= 0');
  CALL t_expect_error('INSERT INTO GPS_LOG (bus_id, recorded_at, lat, lng) VALUES (9001, ''2031-01-01 00:00:00'', 91, 105)', 'check', 'CHECK vĩ độ GPS <= 90');
  CALL t_expect_error('INSERT INTO GPS_LOG (bus_id, recorded_at, lat, lng, heading) VALUES (9001, ''2031-01-01 00:00:01'', 21, 105, 361)', 'check', 'CHECK heading <= 360');
  CALL t_expect_error('INSERT INTO GPS_LOG (bus_id, recorded_at, lat, lng, speed_kmh) VALUES (9001, ''2031-01-01 00:00:02'', 21, 105, -1)', 'check', 'CHECK speed_kmh >= 0');
  CALL t_expect_error('UPDATE BUS_STATE SET passenger_count = -1 WHERE bus_id = 9001', 'check', 'CHECK passenger_count >= 0');
  CALL t_expect_error('UPDATE TICKET SET rides_used = 2 WHERE ticket_id = 9001', 'check', 'CHECK rides_used <= max_rides');
  CALL t_expect_error('UPDATE TICKET SET discount_rate = 1.5 WHERE ticket_id = 9001', 'check', 'CHECK discount_rate trong [0, 1]');
  CALL t_expect_error('INSERT INTO ROUTE_STOP (route_id, direction, stop_id, stop_order) VALUES (9001, ''outbound'', 9001, 9)', 'dup', 'PK ROUTE_STOP (tuyến, chiều, trạm) chặn trùng');
  CALL t_expect_error('INSERT INTO ROUTE_STOP (route_id, direction, stop_id, stop_order) VALUES (9001, ''inbound'', 9001, 0)', 'check', 'CHECK stop_order >= 1');
  CALL t_expect_error('INSERT INTO TRIP (route_id, bus_id, driver_id, sched_dep_time, sched_arr_time) VALUES (9001, 9001, 9001, ''2030-01-15 09:00:00'', ''2030-01-15 08:00:00'')', 'check', 'CHECK giờ đến kế hoạch >= giờ đi');
END$$

-- ===== Tải: 20.000 lần ingest GPS (100 xe x 200 điểm) + 5.000 lượt đi (5.000 tap_in + 5.000 tap_out), autocommit như thật =====
CREATE PROCEDURE t_run_load()
BEGIN
  DECLARE v_i INT DEFAULT 0;
  DECLARE v_t0 DATETIME(6);
  DECLARE v_sec_gps, v_sec_in, v_sec_out DOUBLE;
  START TRANSACTION;
  WHILE v_i < 100 DO
    INSERT INTO BUS (bus_id, license_plate, seating_capacity, standing_capacity) VALUES (9100 + v_i, CONCAT('T-L', v_i), 20, 30);
    SET v_i = v_i + 1;
  END WHILE;
  SET v_i = 0;
  WHILE v_i < 5000 DO
    INSERT INTO TICKET (ticket_code, ticket_type, original_price, valid_from, valid_to, max_rides)
    VALUES (CONCAT('LT-', v_i), 'Vé lượt', 7000, '2030-02-01 00:00:00', '2030-02-28 23:59:59', 1);
    SET v_i = v_i + 1;
  END WHILE;
  COMMIT;

  SET v_i = 0, v_t0 = SYSDATE(6);
  WHILE v_i < 20000 DO
    CALL sp_ingest_gps_signal(9100 + MOD(v_i, 100), NULL, 9001, 9001, 21.03 + v_i / 1000000, 105.79, 30, MOD(v_i, 360), 60,
                              '2030-02-01 00:00:00' + INTERVAL ((v_i DIV 100) * 5) SECOND);
    SET v_i = v_i + 1;
  END WHILE;
  SET v_sec_gps = TIMESTAMPDIFF(MICROSECOND, v_t0, SYSDATE(6)) / 1000000;

  SET v_i = 0, v_t0 = SYSDATE(6);
  WHILE v_i < 5000 DO
    CALL sp_validate_and_scan_ticket(CONCAT('LT-', v_i), 9100 + MOD(v_i, 100), 9001, 9001, 'tap_in', '2030-02-10 08:00:00' + INTERVAL v_i SECOND, @t_r, @t_f);
    SET v_i = v_i + 1;
  END WHILE;
  SET v_sec_in = TIMESTAMPDIFF(MICROSECOND, v_t0, SYSDATE(6)) / 1000000;
  CALL t_eq((SELECT SUM(passenger_count) FROM BUS_STATE WHERE bus_id BETWEEN 9100 AND 9199), 5000, 'Tải: sau 5.000 tap_in tổng khách trên 100 xe = 5.000');

  SET v_i = 0, v_t0 = SYSDATE(6);
  WHILE v_i < 5000 DO
    CALL sp_validate_and_scan_ticket(CONCAT('LT-', v_i), 9100 + MOD(v_i, 100), 9001, 9003, 'tap_out', '2030-02-10 12:00:00' + INTERVAL v_i SECOND, @t_r, @t_f);
    SET v_i = v_i + 1;
  END WHILE;
  SET v_sec_out = TIMESTAMPDIFF(MICROSECOND, v_t0, SYSDATE(6)) / 1000000;

  CALL t_eq((SELECT COUNT(*) FROM GPS_LOG WHERE bus_id BETWEEN 9100 AND 9199), 20000, 'Tải: đủ 20.000 dòng GPS_LOG');
  CALL t_eq((SELECT COUNT(*) FROM BUS_STATE WHERE bus_id BETWEEN 9100 AND 9199), 100, 'Tải: mỗi xe đúng 1 dòng BUS_STATE');
  CALL t_eq((SELECT COUNT(*) FROM TICKET_SCAN WHERE result = 'VALID' AND bus_id BETWEEN 9100 AND 9199), 10000, 'Tải: 10.000 lượt quẹt lên/xuống đều VALID');
  CALL t_eq((SELECT CONCAT(SUM(rides_used), '|', SUM(status = 'inactive')) FROM TICKET WHERE ticket_code LIKE 'LT-%'), '5000|5000',
            'Tải: 5.000 vé lượt đã dùng và khóa sau khi xuống');
  CALL t_eq((SELECT SUM(passenger_count) FROM BUS_STATE WHERE bus_id BETWEEN 9100 AND 9199), 0, 'Tải: xuống hết thì tổng khách về 0');
  SELECT CONCAT('ĐO TẢI: sp_ingest_gps_signal 20000 lần trong ', ROUND(v_sec_gps, 2), ' s = ', ROUND(20000 / v_sec_gps), ' lần/giây') AS ketqua;
  SELECT CONCAT('ĐO TẢI: sp_validate_and_scan_ticket tap_in 5000 lần trong ', ROUND(v_sec_in, 2), ' s = ', ROUND(5000 / v_sec_in), ' lần/giây') AS ketqua;
  SELECT CONCAT('ĐO TẢI: sp_validate_and_scan_ticket tap_out 5000 lần trong ', ROUND(v_sec_out, 2), ' s = ', ROUND(5000 / v_sec_out), ' lần/giây') AS ketqua;
END$$

-- Tổng kết: có FAIL thì báo lỗi để mysql CLI trả mã thoát khác 0
CREATE PROCEDURE t_finish()
BEGIN
  SELECT CONCAT('TỔNG KẾT: ', @t_pass, ' PASS, ', @t_fail, ' FAIL') AS ketqua;
  IF @t_fail > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Có test FAIL, xem các dòng FAIL ở trên';
  END IF;
END$$

DELIMITER ;

CALL t_cleanup();
CALL t_fixture();
CALL t_run_functions();
CALL t_run_gps();
CALL t_run_tickets();
CALL t_run_close();
CALL t_run_forecast();
CALL t_run_constraints();
CALL t_run_load();

-- Dọn dữ liệu test và các thủ tục phụ
CALL t_cleanup();
DROP PROCEDURE t_eq;
DROP PROCEDURE t_expect_error;
DROP PROCEDURE t_cleanup;
DROP PROCEDURE t_fixture;
DROP PROCEDURE t_scan;
DROP PROCEDURE t_add_scans;
DROP PROCEDURE t_run_functions;
DROP PROCEDURE t_run_gps;
DROP PROCEDURE t_run_tickets;
DROP PROCEDURE t_run_close;
DROP PROCEDURE t_run_forecast;
DROP PROCEDURE t_run_constraints;
DROP PROCEDURE t_run_load;
-- Tổng kết; nếu có FAIL thì t_finish báo lỗi (mysql CLI trả mã thoát != 0) và thủ tục t_finish còn lại, lần chạy sau tự xóa
CALL t_finish();
DROP PROCEDURE t_finish;

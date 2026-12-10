-- Dữ liệu ảo cho 2 bảng mà mô phỏng SUMO không sinh ra, để app quản lý (backend/) có đủ dữ liệu ở cả 9 tab:
--   SCHEDULE: lịch cố định, mỗi tuyến 1 chuyến/giờ chiều đi 05:00-21:00, xe/tài xế lấy từ chuyến đã chạy của tuyến
--             (chỉ tạo khi bảng còn trống và mô phỏng đã seed tuyến).
--   REVIEW  : khoảng 20% chuyến đã kết thúc được 1 hành khách ảo đánh giá (điểm và nhận xét giả, tất định theo trip_id).
-- Event ev_simulated_admin_data gọi thủ tục 5 phút/lần; lần nạp file này bù luôn đánh giá của 3 ngày gần nhất.
-- Chạy sau schema.sql (docker-entrypoint-initdb.d) hoặc chạy tay bằng root trên DB đang chạy; chạy lại nhiều lần vẫn an toàn.
SET time_zone = '+07:00';

DROP PROCEDURE IF EXISTS sp_simulate_admin_data;
DELIMITER //
CREATE PROCEDURE sp_simulate_admin_data(IN p_hours INT)
BEGIN
  INSERT INTO REVIEW (user_id, trip_id, rating, comments, submitted_at)
  SELECT
    (SELECT u.user_id FROM APP_USER u WHERE u.role = 'passenger' AND u.is_active = 1
      ORDER BY (u.user_id * 2654435761 + t.trip_id * 40503) % 1000003 LIMIT 1),
    t.trip_id,
    CASE WHEN t.trip_id * 37 % 20 < 8 THEN 5 WHEN t.trip_id * 37 % 20 < 14 THEN 4
         WHEN t.trip_id * 37 % 20 < 17 THEN 3 WHEN t.trip_id * 37 % 20 < 19 THEN 2 ELSE 1 END,
    ELT(t.trip_id % 8 + 1, 'Xe sạch, tài xế thân thiện.', 'Đúng giờ, đi êm.', 'Giờ cao điểm hơi đông.',
        'Xe đến trễ vài phút.', 'Điều hòa mát, chỗ ngồi thoải mái.', NULL, 'Tắc đường Xuân Thủy nên đi chậm.', NULL),
    LEAST(NOW(), t.actual_arr_time + INTERVAL (t.trip_id % 40) MINUTE)
  FROM TRIP t
  WHERE t.actual_arr_time >= NOW() - INTERVAL p_hours HOUR
    AND t.trip_id * 7 % 10 < 2
    AND NOT EXISTS (SELECT 1 FROM REVIEW r WHERE r.trip_id = t.trip_id)
    AND EXISTS (SELECT 1 FROM APP_USER u WHERE u.role = 'passenger' AND u.is_active = 1);

  INSERT INTO SCHEDULE (route_id, direction, departure_time, arrival_time, days_of_week, bus_id, driver_id, is_active)
  SELECT r.route_id, 'outbound', SEC_TO_TIME(h.h * 3600),
         SEC_TO_TIME(h.h * 3600 + GREATEST(600, ROUND(COALESCE(r.distance_km, 3) / 15 * 3600))),   -- 15 km/h, tối thiểu 10 phút
         'Daily', t.bus_id, t.driver_id, 1
  FROM ROUTE r
  JOIN (SELECT 5 h UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9 UNION ALL SELECT 10
        UNION ALL SELECT 11 UNION ALL SELECT 12 UNION ALL SELECT 13 UNION ALL SELECT 14 UNION ALL SELECT 15 UNION ALL SELECT 16
        UNION ALL SELECT 17 UNION ALL SELECT 18 UNION ALL SELECT 19 UNION ALL SELECT 20 UNION ALL SELECT 21) h
  LEFT JOIN (SELECT route_id, MIN(bus_id) AS bus_id, MIN(driver_id) AS driver_id FROM TRIP GROUP BY route_id) t
    ON t.route_id = r.route_id
  WHERE NOT EXISTS (SELECT 1 FROM SCHEDULE);
END //
DELIMITER ;

DROP EVENT IF EXISTS ev_simulated_admin_data;
CREATE EVENT ev_simulated_admin_data ON SCHEDULE EVERY 5 MINUTE DO CALL sp_simulate_admin_data(1);

CALL sp_simulate_admin_data(72);

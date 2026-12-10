-- Hai event của môi trường realtime (không nằm trong schema.sql: XAMPP không cần, chỉ pipeline realtime dùng).
-- Mount thành /docker-entrypoint-initdb.d/03-realtime-events.sql, chạy SAU schema.sql. Cần --event-scheduler=ON.
-- DROP rồi CREATE nên chạy lại nhiều lần vẫn an toàn (event luôn được cập nhật theo nội dung file này).
-- Event EVERY không có STARTS nên chạy lần đầu ngay lúc tạo, rồi lặp theo chu kỳ.
-- Chạy tay:  mysql -uroot smart_bus_db < realtime/db/realtime-events.sql
SET NAMES utf8mb4;
-- Event ghi nhớ múi giờ của phiên lúc tạo. Server tạm của entrypoint chạy --default-time-zone=SYSTEM (UTC nếu thiếu biến TZ),
-- khi đó NOW() trong event lệch 7 giờ so với giờ +07:00 mà simulator/Spark ghi vào BUS_STATE.updated_at -> signal_status sai.
-- Nên đặt rõ múi giờ ở đây (cùng giá trị với --default-time-zone của service db).
SET time_zone = '+07:00';
USE smart_bus_db;

DROP EVENT IF EXISTS ev_bus_signal_status;
DROP EVENT IF EXISTS ev_crowd_forecast;

DELIMITER $$

-- Mỗi 10 giây đổi BUS_STATE.signal_status theo độ cũ của gói GPS cuối: <= 15 s online, <= 60 s estimated, lâu hơn offline.
-- Chỉ UPDATE dòng có trạng thái cần đổi (WHERE <>), nên không ghi thừa; có cả chiều quay về online
-- (ví dụ gói GPS bù đến muộn mà vẫn mới trong 15 s). sp_ingest_gps_signal tự đặt online khi nhận gói mới.
CREATE EVENT ev_bus_signal_status
ON SCHEDULE EVERY 10 SECOND
ON COMPLETION PRESERVE
DO
BEGIN
  UPDATE BUS_STATE
  SET signal_status = CASE
        WHEN TIMESTAMPDIFF(SECOND, updated_at, NOW()) <= 15 THEN 'online'
        WHEN TIMESTAMPDIFF(SECOND, updated_at, NOW()) <= 60 THEN 'estimated'
        ELSE 'offline' END
  WHERE signal_status <> CASE
        WHEN TIMESTAMPDIFF(SECOND, updated_at, NOW()) <= 15 THEN 'online'
        WHEN TIMESTAMPDIFF(SECOND, updated_at, NOW()) <= 60 THEN 'estimated'
        ELSE 'offline' END;
END$$

-- Mỗi 10 phút sinh lại dự báo độ đông cho các chuyến của hôm nay (thủ tục tự xóa dự báo cũ của ngày đó rồi ghi mới)
CREATE EVENT ev_crowd_forecast
ON SCHEDULE EVERY 10 MINUTE
ON COMPLETION PRESERVE
DO
BEGIN
  CALL sp_generate_crowd_predictions(CURDATE());
END$$

DELIMITER ;

-- Dọn dữ liệu lịch sử cũ để chạy 24/7 không đầy ổ đĩa (GPS_LOG khoảng 2 triệu dòng/ngày). Không nằm trong schema.sql.
-- Mount thành /docker-entrypoint-initdb.d/04-retention-events.sql, chạy SAU realtime-events.sql. Cần --event-scheduler=ON.
-- Mỗi 10 phút xóa tối đa 50.000 dòng cũ mỗi bảng (xóa từng đợt nhỏ để không giữ khóa lâu). Chạy lại nhiều lần an toàn.
-- Chỉ dọn 2 bảng lịch sử không ai tham chiếu. GPS_LOG giữ 3 ngày. TICKET_SCAN là nguồn của dự báo độ đông (tối đa 30 ngày)
-- nên giữ lâu hơn: 7 ngày, đủ có lịch sử cùng khung giờ của cả tuần mà ổ đĩa homelab vẫn chịu được.
SET NAMES utf8mb4;
SET time_zone = '+07:00';
USE smart_bus_db;

DROP EVENT IF EXISTS ev_retention;

DELIMITER $$

CREATE EVENT ev_retention
ON SCHEDULE EVERY 10 MINUTE
ON COMPLETION PRESERVE
DO
BEGIN
  DELETE FROM GPS_LOG     WHERE recorded_at < NOW() - INTERVAL 3 DAY LIMIT 50000;
  DELETE FROM TICKET_SCAN WHERE scanned_at  < NOW() - INTERVAL 7 DAY LIMIT 50000;
END$$

DELIMITER ;

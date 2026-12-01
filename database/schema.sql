-- =============================================================================
-- Smart Bus Management - schema.sql
-- CSDL quản lý xe buýt thông minh, chịu tải ghi realtime từ 2 nguồn:
--   (1) thiết bị GPS trên xe  -> bảng gps_record (phân vùng theo ngày)
--   (2) máy quẹt vé trên xe   -> thủ tục sp_scan_ticket (an toàn khi quẹt đồng thời)
-- Chạy được trên MariaDB 10.4+ (XAMPP) và MySQL 8.0+.
--
-- Cách nạp:
--   phpMyAdmin: tạo DB smart_bus_db (utf8mb4_unicode_ci) -> chọn DB -> Import file này -> Import data.sql
--   CLI: mysql -uroot -e "CREATE DATABASE smart_bus_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
--        mysql -uroot smart_bus_db < database/schema.sql
--        mysql -uroot smart_bus_db < database/data.sql
-- CẢNH BÁO: chạy lại file này sẽ XÓA và tạo lại toàn bộ bảng.
-- Cần quyền SUPER khi MySQL bật binary log (root của XAMPP có sẵn); nếu không, đặt
-- log_bin_trust_function_creators = 1, nếu không trigger báo lỗi 1419.
--
-- Quy ước cho backend (Node.js + mysql2):
--   * Mỗi kết nối chạy: SET time_zone = '+07:00', sql_mode = '<giống dòng SET sql_mode bên dưới>'.
--     my.ini mặc định của XAMPP KHÔNG strict: lô nhiều dòng có NULL bị đổi thành 0 rồi vẫn ghi.
--     gps_record có trigger + CHECK chặn được, các bảng khác thì không.
--   * mysql2: dateStrings: true (hoặc timezone: '+07:00'); thời gian gửi lên làm tròn tới giây
--     (phần lẻ giây: MariaDB cắt, MySQL làm tròn -> 2 engine có thể lệch 1 giây).
--   * Khóa chính dạng <bảng>_id; backend trả cho frontend bằng alias "AS id".
--   * Ghi GPS: INSERT ... ON DUPLICATE KEY UPDATE gps_id = gps_id (chống trùng). Không dùng
--     INSERT IGNORE (âm thầm đổi NULL/sai kiểu thành 0). Lô nhiều dòng: sắp theo bus_id để tránh
--     deadlock, lỗi 1213/1205 thì thử lại; lô có 1 dòng sai bị từ chối cả lô -> tách đôi để tìm dòng sai.
--   * ticket_code: chuỗi hex ngẫu nhiên (crypto.randomBytes(16).toString('hex')).
-- =============================================================================

SET NAMES utf8mb4;
-- Trigger/thủ tục lưu sql_mode lúc được tạo: ép strict để chúng luôn chạy chặt dù nạp qua XAMPP.
SET SESSION sql_mode = 'STRICT_ALL_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ZERO_DATE,NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION';
ALTER DATABASE CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

SET FOREIGN_KEY_CHECKS = 0;
DROP EVENT IF EXISTS ev_gps_partition_maintenance;
DROP VIEW IF EXISTS v_bus_realtime;
DROP PROCEDURE IF EXISTS sp_maintain_gps_partitions;
DROP PROCEDURE IF EXISTS sp_generate_trips;
DROP PROCEDURE IF EXISTS sp_scan_ticket;
DROP FUNCTION IF EXISTS fn_trip_at;
DROP TABLE IF EXISTS ridership_stats, traffic_segment_stats, traffic_segment_live, road_segment,
  ticket_scan_record, ticket, review, operational_incident, maintenance_log,
  bus_live_location, gps_record, trip, schedule, route_stop, bus_stop, route, bus, driver,
  passenger, app_user;
SET FOREIGN_KEY_CHECKS = 1;

-- -----------------------------------------------------------------------------
-- 1. DANH MỤC
-- -----------------------------------------------------------------------------
CREATE TABLE app_user (
  user_id        INT UNSIGNED NOT NULL AUTO_INCREMENT,
  username       VARCHAR(50)  NOT NULL,
  password_hash  VARCHAR(255) NOT NULL COMMENT 'bcrypt, không lưu mật khẩu thô',
  full_name      VARCHAR(100) NOT NULL,
  role           ENUM('admin','moderator','passenger') NOT NULL DEFAULT 'passenger',
  is_active      TINYINT(1)   NOT NULL DEFAULT 1,
  created_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_login_at  DATETIME     NULL,
  PRIMARY KEY (user_id),
  UNIQUE KEY uq_app_user_username (username)
) ENGINE=InnoDB;

CREATE TABLE passenger (
  passenger_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id         INT UNSIGNED NULL COMMENT 'tài khoản đăng nhập, nếu có',
  full_name       VARCHAR(100) NOT NULL,
  phone_number    VARCHAR(15)  NULL,
  email_address   VARCHAR(100) NULL,
  passenger_type  ENUM('regular','student','elderly','disabled') NOT NULL DEFAULT 'regular',
  created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (passenger_id),
  UNIQUE KEY uq_passenger_user (user_id),
  UNIQUE KEY uq_passenger_phone (phone_number),
  UNIQUE KEY uq_passenger_email (email_address),
  CONSTRAINT fk_passenger_user FOREIGN KEY (user_id) REFERENCES app_user (user_id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE driver (
  driver_id                    INT UNSIGNED NOT NULL AUTO_INCREMENT,
  full_name                    VARCHAR(100) NOT NULL,
  phone_number                 VARCHAR(15)  NULL,
  driving_license_number       VARCHAR(30)  NOT NULL,
  driving_license_expiry_date  DATE NULL,
  status                       ENUM('active','inactive') NOT NULL DEFAULT 'active',
  PRIMARY KEY (driver_id),
  UNIQUE KEY uq_driver_phone (phone_number),
  UNIQUE KEY uq_driver_license (driving_license_number)
) ENGINE=InnoDB;

CREATE TABLE bus (
  bus_id                    INT UNSIGNED NOT NULL AUTO_INCREMENT,
  bus_code                  VARCHAR(20)  NOT NULL,
  license_plate             VARCHAR(20)  NOT NULL,
  bus_type                  VARCHAR(50)  NULL,
  seating_capacity          SMALLINT UNSIGNED NOT NULL,
  standing_capacity         SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  manufacturer              VARCHAR(100) NULL,
  manufacture_year          SMALLINT UNSIGNED NULL,
  fuel_type                 ENUM('diesel','cng','electric','hybrid') NULL,
  registration_expiry_date  DATE NULL,
  validator_device_id       VARCHAR(50) NULL COMMENT 'mã máy quẹt vé gắn trên xe',
  status                    ENUM('active','maintenance','inactive') NOT NULL DEFAULT 'active',
  PRIMARY KEY (bus_id),
  UNIQUE KEY uq_bus_code (bus_code),
  UNIQUE KEY uq_bus_license_plate (license_plate),
  UNIQUE KEY uq_bus_validator (validator_device_id),
  CONSTRAINT chk_bus_seating CHECK (seating_capacity > 0),
  CONSTRAINT chk_bus_year CHECK (manufacture_year BETWEEN 1980 AND 2100)
) ENGINE=InnoDB;

CREATE TABLE route (
  route_id        INT UNSIGNED NOT NULL AUTO_INCREMENT,
  route_code      VARCHAR(10)  NOT NULL,
  route_name      VARCHAR(100) NOT NULL,
  starting_point  VARCHAR(150) NOT NULL,
  ending_point    VARCHAR(150) NOT NULL,
  distance_km     DECIMAL(6,2) NULL,
  status          ENUM('active','inactive') NOT NULL DEFAULT 'active',
  PRIMARY KEY (route_id),
  UNIQUE KEY uq_route_code (route_code),
  CONSTRAINT chk_route_distance CHECK (distance_km > 0)
) ENGINE=InnoDB;

CREATE TABLE bus_stop (
  stop_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
  stop_name  VARCHAR(100) NOT NULL,
  address    VARCHAR(255) NULL,
  latitude   DECIMAL(9,6) NOT NULL,
  longitude  DECIMAL(9,6) NOT NULL,
  PRIMARY KEY (stop_id),
  CONSTRAINT chk_stop_coords CHECK (latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180
                                    AND latitude <> 0 AND longitude <> 0)
) ENGINE=InnoDB;

-- Thứ tự trạm của tuyến theo từng chiều. Không UNIQUE theo trạm: tuyến vòng có thể qua 1 trạm 2 lần.
CREATE TABLE route_stop (
  route_id    INT UNSIGNED NOT NULL,
  direction   ENUM('outbound','inbound') NOT NULL DEFAULT 'outbound' COMMENT 'lượt đi / lượt về',
  stop_order  SMALLINT UNSIGNED NOT NULL,
  stop_id     INT UNSIGNED NOT NULL,
  PRIMARY KEY (route_id, direction, stop_order),
  KEY idx_route_stop_stop (stop_id),
  CONSTRAINT fk_route_stop_route FOREIGN KEY (route_id) REFERENCES route (route_id) ON DELETE CASCADE,
  CONSTRAINT fk_route_stop_stop  FOREIGN KEY (stop_id)  REFERENCES bus_stop (stop_id)
) ENGINE=InnoDB;

-- Lịch chạy lặp lại hằng tuần; sp_generate_trips sinh chuyến cụ thể từ đây.
CREATE TABLE schedule (
  schedule_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
  route_id        INT UNSIGNED NOT NULL,
  direction       ENUM('outbound','inbound') NOT NULL DEFAULT 'outbound',
  departure_time  TIME NOT NULL,
  arrival_time    TIME NULL,
  days_of_week    SET('mon','tue','wed','thu','fri','sat','sun') NOT NULL DEFAULT 'mon,tue,wed,thu,fri,sat,sun',
  bus_id          INT UNSIGNED NULL COMMENT 'xe phân công mặc định',
  driver_id       INT UNSIGNED NULL COMMENT 'tài xế phân công mặc định',
  is_active       TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (schedule_id),
  UNIQUE KEY uq_schedule_slot (route_id, direction, departure_time),
  CONSTRAINT fk_schedule_route  FOREIGN KEY (route_id)  REFERENCES route (route_id),
  CONSTRAINT fk_schedule_bus    FOREIGN KEY (bus_id)    REFERENCES bus (bus_id) ON DELETE SET NULL,
  CONSTRAINT fk_schedule_driver FOREIGN KEY (driver_id) REFERENCES driver (driver_id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- -----------------------------------------------------------------------------
-- 2. VẬN HÀNH
-- -----------------------------------------------------------------------------
CREATE TABLE trip (
  trip_id                 INT UNSIGNED NOT NULL AUTO_INCREMENT,
  schedule_id             INT UNSIGNED NULL,
  route_id                INT UNSIGNED NOT NULL,
  direction               ENUM('outbound','inbound') NOT NULL DEFAULT 'outbound',
  bus_id                  INT UNSIGNED NOT NULL,
  driver_id               INT UNSIGNED NULL,
  scheduled_departure_at  DATETIME NOT NULL,
  scheduled_arrival_at    DATETIME NULL,
  actual_departure_at     DATETIME NULL,
  actual_arrival_at       DATETIME NULL,
  status                  ENUM('scheduled','running','completed','cancelled') NOT NULL DEFAULT 'scheduled',
  delay_minutes           INT AS (TIMESTAMPDIFF(MINUTE, scheduled_arrival_at, actual_arrival_at)) VIRTUAL,
  -- Mỗi xe / tài xế tối đa 1 chuyến 'running' (UNIQUE bỏ qua NULL). Đây cũng là index
  -- để trigger GPS và sp_scan_ticket tìm "chuyến đang chạy của xe" bằng 1 lần tra khóa.
  running_bus_id          INT UNSIGNED AS (IF(status = 'running', bus_id, NULL)) STORED,
  running_driver_id       INT UNSIGNED AS (IF(status = 'running', driver_id, NULL)) STORED,
  PRIMARY KEY (trip_id),
  UNIQUE KEY uq_trip_running_bus (running_bus_id),
  UNIQUE KEY uq_trip_running_driver (running_driver_id),
  UNIQUE KEY uq_trip_schedule_departure (schedule_id, scheduled_departure_at),
  KEY idx_trip_route_departure (route_id, scheduled_departure_at),
  KEY idx_trip_bus_departure (bus_id, scheduled_departure_at),
  KEY idx_trip_bus_actual (bus_id, actual_departure_at),  -- tìm chuyến của xe tại 1 thời điểm (GPS, quẹt vé)
  KEY idx_trip_driver_departure (driver_id, scheduled_departure_at),
  CONSTRAINT fk_trip_schedule FOREIGN KEY (schedule_id) REFERENCES schedule (schedule_id) ON DELETE SET NULL,
  CONSTRAINT fk_trip_route    FOREIGN KEY (route_id)    REFERENCES route (route_id),
  -- bus_id, driver_id là cột nền của cột sinh STORED nên FK chỉ được RESTRICT: xe/tài xế "nghỉ" bằng status
  CONSTRAINT fk_trip_bus      FOREIGN KEY (bus_id)      REFERENCES bus (bus_id),
  CONSTRAINT fk_trip_driver   FOREIGN KEY (driver_id)   REFERENCES driver (driver_id),
  CONSTRAINT chk_trip_scheduled CHECK (scheduled_arrival_at > scheduled_departure_at),
  CONSTRAINT chk_trip_actual    CHECK (actual_arrival_at >= actual_departure_at)
) ENGINE=InnoDB;

CREATE TABLE ticket (
  ticket_id       INT UNSIGNED NOT NULL AUTO_INCREMENT,
  ticket_code     VARCHAR(32)  NOT NULL COMMENT 'mã QR/NFC; backend sinh ngẫu nhiên (crypto), không đoán được',
  passenger_id    INT UNSIGNED NULL,
  ticket_type     ENUM('single','monthly') NOT NULL DEFAULT 'single' COMMENT 'vé lượt / vé tháng',
  trip_id         INT UNSIGNED NULL COMMENT 'vé đặt trước cho 1 chuyến; NULL = đi chuyến bất kỳ',
  route_id        INT UNSIGNED NULL COMMENT 'vé tháng 1 tuyến; NULL = liên tuyến',
  seat_number     VARCHAR(5)   NULL,
  original_price  INT UNSIGNED NOT NULL COMMENT 'VNĐ',
  discount_rate   DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '% giảm (học sinh, người cao tuổi...)',
  final_price     INT UNSIGNED AS (ROUND(original_price * (100 - discount_rate) / 100)) VIRTUAL,
  valid_from      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  valid_to        DATETIME NULL COMMENT 'NULL = không hết hạn',
  max_rides       SMALLINT UNSIGNED NULL DEFAULT 1 COMMENT 'NULL = không giới hạn lượt (vé tháng)',
  rides_used      SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  status          ENUM('unpaid','paid','cancelled') NOT NULL DEFAULT 'unpaid',
  payment_method  ENUM('cash','card','ewallet','bank_transfer') NULL,
  paid_at         DATETIME NULL,
  created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  -- Vé đã hủy trả lại ghế: chỉ vé chưa hủy mới giữ chỗ trong UNIQUE bên dưới
  active_seat     VARCHAR(5) AS (IF(status = 'cancelled', NULL, seat_number)) STORED,
  PRIMARY KEY (ticket_id),
  UNIQUE KEY uq_ticket_code (ticket_code),
  UNIQUE KEY uq_ticket_seat (trip_id, active_seat),
  KEY idx_ticket_passenger (passenger_id),
  CONSTRAINT fk_ticket_passenger FOREIGN KEY (passenger_id) REFERENCES passenger (passenger_id),
  CONSTRAINT fk_ticket_trip      FOREIGN KEY (trip_id)      REFERENCES trip (trip_id),
  CONSTRAINT fk_ticket_route     FOREIGN KEY (route_id)     REFERENCES route (route_id),
  CONSTRAINT chk_ticket_discount CHECK (discount_rate BETWEEN 0 AND 100),
  CONSTRAINT chk_ticket_validity CHECK (valid_to > valid_from),
  CONSTRAINT chk_ticket_rides    CHECK (rides_used <= max_rides),
  CONSTRAINT chk_ticket_single   CHECK (ticket_type = 'monthly' OR max_rides IS NOT NULL)
) ENGINE=InnoDB;

-- Mọi lượt quẹt đều được ghi (kể cả bị từ chối) để đối soát doanh thu và phát hiện gian lận.
-- ponytail: chưa phân vùng để giữ FK; khi vượt ~100 triệu dòng thì phân vùng theo tháng như gps_record.
CREATE TABLE ticket_scan_record (
  scan_id       BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  ticket_id     INT UNSIGNED NULL COMMENT 'NULL khi mã quẹt không tồn tại',
  scanned_code  VARCHAR(32) NOT NULL,
  bus_id        INT UNSIGNED NOT NULL,
  trip_id       INT UNSIGNED NULL,
  scanned_at    DATETIME NOT NULL,
  result        ENUM('accepted','duplicate','not_found','unpaid','cancelled','expired',
                     'wrong_trip','wrong_route','used_up') NOT NULL,
  PRIMARY KEY (scan_id),
  KEY idx_scan_ticket_time (ticket_id, scanned_at),
  KEY idx_scan_bus_time (bus_id, scanned_at),
  KEY idx_scan_trip (trip_id),
  CONSTRAINT fk_scan_ticket FOREIGN KEY (ticket_id) REFERENCES ticket (ticket_id),
  CONSTRAINT fk_scan_bus    FOREIGN KEY (bus_id)    REFERENCES bus (bus_id),
  CONSTRAINT fk_scan_trip   FOREIGN KEY (trip_id)   REFERENCES trip (trip_id)
) ENGINE=InnoDB;

-- Nguồn realtime 1: lịch sử GPS, chỉ ghi thêm. Phân vùng theo ngày (sp_maintain_gps_partitions tạo
-- và xóa phân vùng) -> truy vấn theo thời gian chỉ đọc đúng ngày cần, xóa dữ liệu cũ tức thì.
-- Bảng phân vùng không hỗ trợ FK nên trigger trg_gps_record_before_insert tự kiểm tra bus_id / trip_id.
CREATE TABLE gps_record (
  gps_id       BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'id cho frontend/API',
  bus_id       INT UNSIGNED NOT NULL,
  trip_id      INT UNSIGNED NULL COMMENT 'tự gán = chuyến đang chạy của xe nếu không gửi',
  recorded_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'giờ thiết bị đo; tối đa 1 điểm/giây/xe',
  latitude     DECIMAL(9,6) NOT NULL,
  longitude    DECIMAL(9,6) NOT NULL,
  speed_kmh    DECIMAL(5,1) NULL,
  heading      SMALLINT NULL COMMENT 'hướng di chuyển 0-359 độ (có dấu để CHECK bắt được số âm)',
  PRIMARY KEY (bus_id, recorded_at),  -- chống điểm trùng + đọc quỹ đạo 1 xe bằng 1 dải khóa
  KEY idx_gps_id (gps_id),
  -- Tọa độ bằng 0 = thiết bị lỗi, hoặc NULL bị chế độ không strict đổi thành 0
  CONSTRAINT chk_gps_coords  CHECK (latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180
                                    AND latitude <> 0 AND longitude <> 0),
  CONSTRAINT chk_gps_speed   CHECK (speed_kmh BETWEEN 0 AND 200),
  CONSTRAINT chk_gps_heading CHECK (heading BETWEEN 0 AND 359)
) ENGINE=InnoDB
PARTITION BY RANGE COLUMNS (recorded_at) (
  PARTITION pmax VALUES LESS THAN (MAXVALUE)
);

-- 1 dòng/xe: vị trí mới nhất cho bản đồ realtime (đọc O(số xe) thay vì quét lịch sử GPS).
CREATE TABLE bus_live_location (
  bus_id       INT UNSIGNED NOT NULL,
  trip_id      INT UNSIGNED NULL,
  recorded_at  DATETIME NOT NULL,
  latitude     DECIMAL(9,6) NOT NULL,
  longitude    DECIMAL(9,6) NOT NULL,
  speed_kmh    DECIMAL(5,1) NULL,
  heading      SMALLINT NULL,
  received_at  DATETIME NOT NULL COMMENT 'giờ server nhận điểm mới nhất',
  PRIMARY KEY (bus_id),
  CONSTRAINT fk_live_bus  FOREIGN KEY (bus_id)  REFERENCES bus (bus_id) ON DELETE CASCADE,
  CONSTRAINT fk_live_trip FOREIGN KEY (trip_id) REFERENCES trip (trip_id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- -----------------------------------------------------------------------------
-- 3. PHẢN HỒI, BẢO DƯỠNG, SỰ CỐ
-- -----------------------------------------------------------------------------
CREATE TABLE review (
  review_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
  passenger_id  INT UNSIGNED NOT NULL,
  trip_id       INT UNSIGNED NULL COMMENT 'NULL = góp ý chung',
  rating        TINYINT UNSIGNED NOT NULL,
  comment       TEXT NULL,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (review_id),
  UNIQUE KEY uq_review_passenger_trip (passenger_id, trip_id),
  KEY idx_review_trip (trip_id),
  CONSTRAINT fk_review_passenger FOREIGN KEY (passenger_id) REFERENCES passenger (passenger_id),
  CONSTRAINT fk_review_trip      FOREIGN KEY (trip_id)      REFERENCES trip (trip_id),
  CONSTRAINT chk_review_rating   CHECK (rating BETWEEN 1 AND 5)
) ENGINE=InnoDB;

CREATE TABLE maintenance_log (
  log_id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
  bus_id             INT UNSIGNED NOT NULL,
  inspection_date    DATE NOT NULL,
  reported_issue     TEXT NULL,
  maintenance_type   ENUM('periodic','repair','inspection') NOT NULL DEFAULT 'periodic',
  resolution_status  ENUM('pending','in_progress','resolved') NOT NULL DEFAULT 'pending',
  cost               INT UNSIGNED NULL COMMENT 'VNĐ',
  PRIMARY KEY (log_id),
  KEY idx_maintenance_bus_date (bus_id, inspection_date),
  CONSTRAINT fk_maintenance_bus FOREIGN KEY (bus_id) REFERENCES bus (bus_id)
) ENGINE=InnoDB;

CREATE TABLE operational_incident (
  incident_id           INT UNSIGNED NOT NULL AUTO_INCREMENT,
  route_id              INT UNSIGNED NULL,
  trip_id               INT UNSIGNED NULL,
  bus_id                INT UNSIGNED NULL,
  occurred_at           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  location_description  VARCHAR(255) NULL,
  incident_type         ENUM('breakdown','accident','traffic_jam','passenger_issue','other') NOT NULL DEFAULT 'other',
  severity_level        ENUM('low','medium','high','critical') NOT NULL DEFAULT 'low',
  status                ENUM('open','resolved') NOT NULL DEFAULT 'open',
  PRIMARY KEY (incident_id),
  KEY idx_incident_route_time (route_id, occurred_at),
  CONSTRAINT fk_incident_route FOREIGN KEY (route_id) REFERENCES route (route_id),
  CONSTRAINT fk_incident_trip  FOREIGN KEY (trip_id)  REFERENCES trip (trip_id),
  CONSTRAINT fk_incident_bus   FOREIGN KEY (bus_id)   REFERENCES bus (bus_id)
) ENGINE=InnoDB;

-- -----------------------------------------------------------------------------
-- 4. GIAO THÔNG MÔ PHỎNG: pipeline realtime/ (SUMO -> Kafka -> Spark) ghi vào đây
-- -----------------------------------------------------------------------------
-- Đoạn đường = 1 edge của mạng SUMO dựng từ OpenStreetMap (realtime/simulation/seed-database.py nạp).
CREATE TABLE road_segment (
  segment_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
  edge_id        VARCHAR(64)  NOT NULL COMMENT 'id edge trong mạng SUMO',
  street_name    VARCHAR(150) NULL,
  road_type      VARCHAR(40)  NULL COMMENT 'vd highway.primary',
  length_m       DECIMAL(8,1) NOT NULL,
  lanes          TINYINT UNSIGNED NOT NULL DEFAULT 1,
  free_flow_kmh  DECIMAL(5,1) NULL COMMENT 'tốc độ tự do đo bằng mô phỏng nhu cầu thấp',
  geometry_json  TEXT NOT NULL COMMENT 'mảng [[lat, lon], ...] để vẽ bản đồ',
  PRIMARY KEY (segment_id),
  UNIQUE KEY uq_road_segment_edge (edge_id),
  CONSTRAINT chk_segment_shape CHECK (length_m > 0 AND lanes > 0)
) ENGINE=InnoDB;

-- Trạng thái mới nhất của mỗi đoạn (Spark upsert mỗi cửa sổ 10 giây) -> bản đồ realtime.
CREATE TABLE traffic_segment_live (
  segment_id           INT UNSIGNED NOT NULL,
  window_start         DATETIME NOT NULL,
  vehicles             DECIMAL(7,1) NOT NULL COMMENT 'số xe trung bình có mặt trên đoạn trong cửa sổ',
  density_per_km_lane  DECIMAL(7,1) NOT NULL,
  avg_speed_kmh        DECIMAL(5,1) NULL,
  los                  CHAR(1) NOT NULL COMMENT 'mức phục vụ A-F theo tốc độ / tốc độ tự do',
  last_event_at        DATETIME(3) NOT NULL COMMENT 'giờ sự kiện mới nhất trong cửa sổ',
  updated_at           DATETIME(3) NOT NULL COMMENT 'giờ Spark ghi; trừ last_event_at = độ trễ end-to-end',
  PRIMARY KEY (segment_id),
  CONSTRAINT fk_tsl_segment FOREIGN KEY (segment_id) REFERENCES road_segment (segment_id) ON DELETE CASCADE,
  CONSTRAINT chk_tsl_los CHECK (los IN ('A','B','C','D','E','F'))
) ENGINE=InnoDB;

-- Lịch sử theo cửa sổ 1 phút cho biểu đồ/báo cáo. Spark tự xóa dòng cũ hơn 6 giờ.
-- ponytail: chưa phân vùng; vượt ~50 triệu dòng thì phân vùng theo ngày như gps_record.
CREATE TABLE traffic_segment_stats (
  segment_id           INT UNSIGNED NOT NULL,
  window_start         DATETIME NOT NULL,
  vehicles             DECIMAL(7,1) NOT NULL,
  avg_speed_kmh        DECIMAL(5,1) NULL,
  density_per_km_lane  DECIMAL(7,1) NOT NULL,
  los                  CHAR(1) NOT NULL,
  veh_moto             INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'số xe máy khác nhau đi qua đoạn trong cửa sổ',
  veh_car              INT UNSIGNED NOT NULL DEFAULT 0,
  veh_truck            INT UNSIGNED NOT NULL DEFAULT 0,
  veh_bus              INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (segment_id, window_start),
  KEY idx_tss_window (window_start),
  CONSTRAINT fk_tss_segment FOREIGN KEY (segment_id) REFERENCES road_segment (segment_id) ON DELETE CASCADE,
  CONSTRAINT chk_tss_los CHECK (los IN ('A','B','C','D','E','F'))
) ENGINE=InnoDB;

-- Số lượt lên xe theo tuyến/trạm (Spark gộp từ lượt quẹt vé; độ rộng cửa sổ do job Spark quyết định).
CREATE TABLE ridership_stats (
  window_start  DATETIME NOT NULL,
  route_id      INT UNSIGNED NOT NULL,
  stop_id       INT UNSIGNED NOT NULL,
  boardings     INT UNSIGNED NOT NULL,
  PRIMARY KEY (window_start, route_id, stop_id),
  KEY idx_rs_route_window (route_id, window_start),
  CONSTRAINT fk_rs_route FOREIGN KEY (route_id) REFERENCES route (route_id),
  CONSTRAINT fk_rs_stop  FOREIGN KEY (stop_id)  REFERENCES bus_stop (stop_id)
) ENGINE=InnoDB;

-- -----------------------------------------------------------------------------
-- 5. XỬ LÝ REALTIME: trigger, thủ tục, view, event
-- -----------------------------------------------------------------------------
DELIMITER $$

-- Chuyến của xe tại thời điểm p_at (theo giờ chạy thực tế). Dùng giờ ĐO chứ không dùng giờ nhận,
-- để dữ liệu bị đệm lại do mất mạng vẫn về đúng chuyến cũ. Index: idx_trip_bus_actual.
CREATE FUNCTION fn_trip_at(p_bus_id INT UNSIGNED, p_at DATETIME) RETURNS INT UNSIGNED
READS SQL DATA
BEGIN
  RETURN (SELECT trip_id FROM trip
           WHERE bus_id = p_bus_id AND status IN ('running', 'completed')
             AND actual_departure_at <= p_at
             AND (actual_arrival_at IS NULL OR actual_arrival_at >= p_at)
           ORDER BY actual_departure_at DESC
           LIMIT 1);
END$$

CREATE TRIGGER trg_gps_record_before_insert BEFORE INSERT ON gps_record
FOR EACH ROW
BEGIN
  -- Ở sql_mode không strict (mặc định XAMPP), lô nhiều dòng sẽ đổi NULL thành 0 SAU trigger.
  -- Trigger vẫn thấy NULL gốc nên chặn ở đây (đã thử trên MariaDB 10.4 và MySQL 8.0).
  IF NEW.recorded_at IS NULL OR NEW.latitude IS NULL OR NEW.longitude IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'gps_record: thiếu recorded_at, latitude hoặc longitude';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM bus WHERE bus_id = NEW.bus_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'gps_record: bus_id không tồn tại';
  END IF;
  -- Đồng hồ thiết bị chạy nhanh: điểm "tương lai" sẽ khiến vị trí realtime đứng yên mãi
  -- (mọi điểm thật đến sau đều bị coi là cũ). Dung sai 5 phút, chỉnh nếu thiết bị lệch giờ nhiều.
  IF NEW.recorded_at > NOW() + INTERVAL 5 MINUTE THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'gps_record: recorded_at vượt giờ server quá 5 phút';
  END IF;
  IF NEW.trip_id IS NULL THEN
    SET NEW.trip_id = fn_trip_at(NEW.bus_id, NEW.recorded_at);
  ELSEIF NOT EXISTS (SELECT 1 FROM trip WHERE trip_id = NEW.trip_id AND bus_id = NEW.bus_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'gps_record: trip_id không thuộc xe này';
  END IF;
END$$

-- Giữ 1 dòng "vị trí mới nhất" mỗi xe; điểm đến trễ (cũ hơn) không ghi đè.
-- recorded_at phải gán CUỐI: phép gán chạy trái -> phải, gán sớm sẽ làm các phép so sánh sau sai.
CREATE TRIGGER trg_gps_record_after_insert AFTER INSERT ON gps_record
FOR EACH ROW
BEGIN
  INSERT INTO bus_live_location
    (bus_id, trip_id, recorded_at, latitude, longitude, speed_kmh, heading, received_at)
  VALUES
    (NEW.bus_id, NEW.trip_id, NEW.recorded_at, NEW.latitude, NEW.longitude, NEW.speed_kmh, NEW.heading, NOW())
  ON DUPLICATE KEY UPDATE
    trip_id     = IF(NEW.recorded_at >= recorded_at, NEW.trip_id,   trip_id),
    latitude    = IF(NEW.recorded_at >= recorded_at, NEW.latitude,  latitude),
    longitude   = IF(NEW.recorded_at >= recorded_at, NEW.longitude, longitude),
    speed_kmh   = IF(NEW.recorded_at >= recorded_at, NEW.speed_kmh, speed_kmh),
    heading     = IF(NEW.recorded_at >= recorded_at, NEW.heading,   heading),
    received_at = IF(NEW.recorded_at >= recorded_at, NOW(),         received_at),
    recorded_at = GREATEST(recorded_at, NEW.recorded_at);
END$$

-- Tự ghi giờ thực tế khi chuyến bắt đầu / kết thúc (nếu client không gửi) -> delay_minutes tự tính,
-- và fn_trip_at luôn tìm được chuyến đang chạy.
CREATE TRIGGER trg_trip_before_insert BEFORE INSERT ON trip
FOR EACH ROW
BEGIN
  IF NEW.status IN ('running', 'completed') AND NEW.actual_departure_at IS NULL THEN
    SET NEW.actual_departure_at = NOW();
  END IF;
  IF NEW.status = 'completed' AND NEW.actual_arrival_at IS NULL THEN
    SET NEW.actual_arrival_at = NOW();
  END IF;
END$$

CREATE TRIGGER trg_trip_before_update BEFORE UPDATE ON trip
FOR EACH ROW
BEGIN
  IF NEW.status = 'running' AND OLD.status <> 'running' AND NEW.actual_departure_at IS NULL THEN
    SET NEW.actual_departure_at = NOW();
  END IF;
  IF NEW.status = 'completed' AND OLD.status <> 'completed' AND NEW.actual_arrival_at IS NULL THEN
    SET NEW.actual_arrival_at = NOW();
  END IF;
END$$

-- Tạo phân vùng ngày cho p_future_days tới và DROP phân vùng cũ hơn p_keep_days.
-- DROP PARTITION xóa cả ngày dữ liệu tức thì, không khóa bảng lâu như DELETE hàng triệu dòng.
-- Gọi lại nhiều lần vẫn an toàn; 2 phiên gọi cùng lúc thì phiên sau tự bỏ qua (GET_LOCK).
-- ALTER cần khóa metadata: chỉ chờ tối đa 5 giây (lỗi 1205) để không chặn luồng ghi GPS phía sau
-- một giao dịch đọc dài -> gọi lại lần sau. Biến phiên được trả về như cũ (an toàn cho pool kết nối).
CREATE PROCEDURE sp_maintain_gps_partitions(IN p_keep_days INT, IN p_future_days INT)
proc: BEGIN
  DECLARE v_next DATE;
  DECLARE v_parts TEXT DEFAULT '';
  DECLARE v_old TEXT;
  DECLARE v_lock VARCHAR(64) DEFAULT LEFT(CONCAT('sbm_gps_partitions_', DATABASE()), 64);
  DECLARE v_old_wait BIGINT DEFAULT @@SESSION.lock_wait_timeout;
  DECLARE v_old_gcml BIGINT DEFAULT @@SESSION.group_concat_max_len;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    SET SESSION lock_wait_timeout = v_old_wait, SESSION group_concat_max_len = v_old_gcml;
    DO RELEASE_LOCK(v_lock);
    RESIGNAL;
  END;

  IF GET_LOCK(v_lock, 0) = 0 THEN
    LEAVE proc;
  END IF;
  SET SESSION lock_wait_timeout = 5, SESSION group_concat_max_len = 1000000;

  -- Ngày đầu tiên chưa có phân vùng riêng = cận trên của phân vùng ngày cuối cùng
  SELECT MAX(CAST(TRIM(BOTH '''' FROM PARTITION_DESCRIPTION) AS DATE)) INTO v_next
    FROM information_schema.PARTITIONS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gps_record' AND PARTITION_NAME <> 'pmax';
  IF v_next IS NULL OR v_next < CURDATE() - INTERVAL p_keep_days DAY THEN
    SET v_next = CURDATE() - INTERVAL p_keep_days DAY;
  END IF;

  WHILE v_next <= CURDATE() + INTERVAL p_future_days DAY DO
    SET v_parts = CONCAT(v_parts, 'PARTITION p', DATE_FORMAT(v_next, '%Y%m%d'),
                         ' VALUES LESS THAN (''', v_next + INTERVAL 1 DAY, '''), ');
    SET v_next = v_next + INTERVAL 1 DAY;
  END WHILE;
  IF v_parts <> '' THEN
    SET @sbm_ddl = CONCAT('ALTER TABLE gps_record REORGANIZE PARTITION pmax INTO (',
                          v_parts, 'PARTITION pmax VALUES LESS THAN (MAXVALUE))');
    PREPARE sbm_stmt FROM @sbm_ddl;
    EXECUTE sbm_stmt;
    DEALLOCATE PREPARE sbm_stmt;
  END IF;

  SELECT GROUP_CONCAT(PARTITION_NAME) INTO v_old
    FROM information_schema.PARTITIONS
   WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gps_record' AND PARTITION_NAME <> 'pmax'
     AND CAST(TRIM(BOTH '''' FROM PARTITION_DESCRIPTION) AS DATE) <= CURDATE() - INTERVAL p_keep_days DAY;
  IF v_old IS NOT NULL THEN
    SET @sbm_ddl = CONCAT('ALTER TABLE gps_record DROP PARTITION ', v_old);
    PREPARE sbm_stmt FROM @sbm_ddl;
    EXECUTE sbm_stmt;
    DEALLOCATE PREPARE sbm_stmt;
  END IF;

  SET SESSION lock_wait_timeout = v_old_wait, SESSION group_concat_max_len = v_old_gcml;
  DO RELEASE_LOCK(v_lock);
END$$

-- Sinh chuyến của 1 ngày từ schedule (chỉ lịch có xe phân công). Chạy lại không sinh trùng.
-- Cố ý không trả result set: phpMyAdmin import chạy CALL bằng mysqli::query() và không đọc hết
-- kết quả, câu lệnh kế tiếp sẽ lỗi "Commands out of sync" (#2014).
CREATE PROCEDURE sp_generate_trips(IN p_date DATE)
BEGIN
  INSERT INTO trip (schedule_id, route_id, direction, bus_id, driver_id,
                    scheduled_departure_at, scheduled_arrival_at)
  SELECT s.schedule_id, s.route_id, s.direction, s.bus_id, s.driver_id,
         TIMESTAMP(p_date, s.departure_time),
         -- giờ đến nhỏ hơn giờ đi nghĩa là chuyến qua nửa đêm
         TIMESTAMP(p_date, s.arrival_time) + INTERVAL (s.arrival_time < s.departure_time) DAY
    FROM schedule s
   WHERE s.is_active = 1
     AND s.bus_id IS NOT NULL
     AND FIND_IN_SET(ELT(DAYOFWEEK(p_date), 'sun','mon','tue','wed','thu','fri','sat'), s.days_of_week) > 0
  ON DUPLICATE KEY UPDATE trip_id = trip_id;
END$$

-- Nguồn realtime 2: máy quẹt vé. Trả về 1 dòng (result, ticket_id, trip_id) bằng SELECT.
-- SELECT ... FOR UPDATE khóa dòng vé: 2 máy quẹt cùng 1 vé sẽ xếp hàng -> vé lượt không thể dùng 2 lần.
-- Lượt bị từ chối vẫn COMMIT để log luôn được lưu; chỉ lỗi SQL bất ngờ mới ROLLBACK.
-- Gọi ở chế độ autocommit (mặc định): START TRANSACTION bên trong sẽ commit giao dịch đang mở của client.
CREATE PROCEDURE sp_scan_ticket(IN p_code VARCHAR(32), IN p_bus_id INT UNSIGNED, IN p_scanned_at DATETIME)
BEGIN
  DECLARE v_dup_window_sec INT DEFAULT 10;  -- chạm lại trên cùng xe trong 10 giây = 'duplicate'
  DECLARE v_at DATETIME DEFAULT IFNULL(p_scanned_at, NOW());
  DECLARE v_ticket_id, v_t_trip, v_t_route, v_trip_id, v_route_id INT UNSIGNED;
  DECLARE v_status VARCHAR(10);
  DECLARE v_from, v_to DATETIME;
  DECLARE v_max, v_used SMALLINT UNSIGNED;
  DECLARE v_result VARCHAR(12);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  IF NOT EXISTS (SELECT 1 FROM bus WHERE bus_id = p_bus_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'sp_scan_ticket: bus_id không tồn tại';
  END IF;
  -- Giờ do máy quẹt gửi phải sát giờ server, nếu không có thể gửi giờ giả để né hạn vé
  -- hoặc cửa sổ duplicate. Quẹt offline gửi bù chưa hỗ trợ (cần luồng đối soát riêng).
  IF ABS(TIMESTAMPDIFF(SECOND, v_at, NOW())) > 300 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'sp_scan_ticket: scanned_at lệch giờ server quá 5 phút';
  END IF;
  SET v_trip_id = fn_trip_at(p_bus_id, v_at);
  SET v_route_id = (SELECT route_id FROM trip WHERE trip_id = v_trip_id);

  START TRANSACTION;
  BEGIN
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_ticket_id = NULL;
    SELECT ticket_id, trip_id, route_id, status, valid_from, valid_to, max_rides, rides_used
      INTO v_ticket_id, v_t_trip, v_t_route, v_status, v_from, v_to, v_max, v_used
      FROM ticket WHERE ticket_code = p_code
       FOR UPDATE;
  END;

  -- So sánh với NULL cho kết quả NULL = "không khớp" -> valid_to NULL / max_rides NULL nghĩa là không giới hạn
  SET v_result = CASE
    WHEN v_ticket_id IS NULL THEN 'not_found'
    WHEN v_status = 'cancelled' THEN 'cancelled'
    WHEN v_status = 'unpaid' THEN 'unpaid'
    WHEN v_at < v_from OR v_at > v_to THEN 'expired'
    WHEN v_t_trip IS NOT NULL AND NOT (v_t_trip <=> v_trip_id) THEN 'wrong_trip'
    -- <=> để xe không có chuyến nào (v_route_id NULL) cũng bị coi là sai tuyến
    WHEN v_t_route IS NOT NULL AND NOT (v_t_route <=> v_route_id) THEN 'wrong_route'
    WHEN EXISTS (SELECT 1 FROM ticket_scan_record
                  WHERE ticket_id = v_ticket_id AND bus_id = p_bus_id AND result = 'accepted'
                    AND scanned_at BETWEEN v_at - INTERVAL v_dup_window_sec SECOND
                                       AND v_at + INTERVAL v_dup_window_sec SECOND) THEN 'duplicate'
    WHEN v_used >= v_max THEN 'used_up'
    ELSE 'accepted'
  END;

  IF v_result = 'accepted' THEN
    UPDATE ticket SET rides_used = rides_used + 1 WHERE ticket_id = v_ticket_id;
  END IF;
  INSERT INTO ticket_scan_record (ticket_id, scanned_code, bus_id, trip_id, scanned_at, result)
  VALUES (v_ticket_id, p_code, p_bus_id, v_trip_id, v_at, v_result);
  COMMIT;

  SELECT v_result AS result, v_ticket_id AS ticket_id, v_trip_id AS trip_id;
END$$

DELIMITER ;

-- Bản đồ realtime: mỗi xe 1 dòng. Xe không có tín hiệu quá 2 phút -> is_online = 0.
-- Vị trí là "vị trí biết cuối cùng": vẫn giữ khi lịch sử GPS của xe đã hết hạn lưu và bị xóa.
CREATE SQL SECURITY INVOKER VIEW v_bus_realtime AS
SELECT b.bus_id, b.bus_code, b.license_plate, b.status AS bus_status,
       t.trip_id, t.route_id, r.route_code, t.direction,
       l.recorded_at, l.latitude, l.longitude, l.speed_kmh, l.heading, l.received_at,
       COALESCE(l.received_at >= NOW() - INTERVAL 2 MINUTE, 0) AS is_online
  FROM bus b
  LEFT JOIN bus_live_location l ON l.bus_id = b.bus_id
  LEFT JOIN trip t ON t.trip_id = l.trip_id AND t.status = 'running'
  LEFT JOIN route r ON r.route_id = t.route_id;

-- Bảo trì phân vùng hằng ngày: giữ GPS 7 ngày, tạo sẵn 3 ngày tới.
-- Cần event_scheduler = ON (XAMPP: thêm event_scheduler=ON vào my.ini). Nếu tắt, backend
-- nên gọi CALL sp_maintain_gps_partitions(7, 3) lúc khởi động. Dù quên, dữ liệu vẫn vào pmax, không mất.
CREATE EVENT ev_gps_partition_maintenance
  ON SCHEDULE EVERY 1 DAY STARTS (CURRENT_DATE + INTERVAL 1 DAY + INTERVAL 5 MINUTE)
  DO CALL sp_maintain_gps_partitions(7, 3);

CALL sp_maintain_gps_partitions(7, 3);

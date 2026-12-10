DROP DATABASE IF EXISTS smart_bus_db;
CREATE DATABASE smart_bus_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE smart_bus_db;

-- ============================================================================
-- PHẦN 1: TẠO CẤU TRÚC 21 BẢNG, KHÓA CHÍNH VÀ RÀNG BUỘC CHECK
-- ============================================================================

-- Phân hệ 1: Quản lý Người dùng và Nhân sự

-- 1) APP_USER (Tài khoản hệ thống)
CREATE TABLE APP_USER (
    user_id INT AUTO_INCREMENT,
    username VARCHAR(50) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    full_name VARCHAR(100) NOT NULL,
    role ENUM('admin', 'moderator', 'passenger') NOT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    last_login_at DATETIME NULL,
    PRIMARY KEY (user_id),
    CONSTRAINT chk_user_active CHECK (is_active IN (0, 1))
);

-- 2) PASSENGER (Hành khách)
CREATE TABLE PASSENGER (
    passenger_id INT AUTO_INCREMENT,
    user_id INT UNIQUE NULL,
    phone VARCHAR(15) NULL,
    email VARCHAR(100) NULL,
    passenger_type VARCHAR(30) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (passenger_id)
);

-- 3) DRIVER (Tài xế)
CREATE TABLE DRIVER (
    driver_id INT AUTO_INCREMENT,
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(15) NOT NULL,
    license_number VARCHAR(30) NOT NULL UNIQUE,
    license_expiry DATE NOT NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (driver_id)
);

-- Phân hệ 2: Phương tiện và Hạ tầng Đường bộ

-- 4) BUS (Xe buýt)
CREATE TABLE BUS (
    bus_id INT AUTO_INCREMENT,
    license_plate VARCHAR(20) NOT NULL UNIQUE,
    bus_type VARCHAR(50) NULL,
    seating_capacity INT NULL,
    standing_capacity INT NULL,
    manufacturer VARCHAR(100) NULL,
    manufacture_year INT NULL,
    fuel_type VARCHAR(30) NULL,
    reg_expiry DATE NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    validator_id VARCHAR(50) NULL,
    PRIMARY KEY (bus_id),
    CONSTRAINT chk_bus_capacity CHECK (
        (seating_capacity IS NULL OR seating_capacity >= 0) AND
        (standing_capacity IS NULL OR standing_capacity >= 0)
    ),
    CONSTRAINT chk_bus_year CHECK (manufacture_year IS NULL OR manufacture_year >= 1990)
);

-- 5) ROAD (Tuyến đường vật lý)
CREATE TABLE ROAD (
    road_id INT AUTO_INCREMENT,
    road_name VARCHAR(150) NOT NULL,
    road_type VARCHAR(30) NULL,
    speed_limit INT NULL,
    lanes_count INT NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (road_id),
    CONSTRAINT chk_road_speed CHECK (speed_limit IS NULL OR speed_limit > 0),
    CONSTRAINT chk_road_lanes CHECK (lanes_count IS NULL OR lanes_count > 0)
);

-- 6) SEGMENT (Phân đoạn đường)
CREATE TABLE SEGMENT (
    segment_id INT AUTO_INCREMENT,
    road_id INT NOT NULL,
    segment_name VARCHAR(150) NULL,
    start_lat DECIMAL(10,7) NOT NULL,
    start_lng DECIMAL(10,7) NOT NULL,
    end_lat DECIMAL(10,7) NOT NULL,
    end_lng DECIMAL(10,7) NOT NULL,
    length_m FLOAT NOT NULL,
    PRIMARY KEY (segment_id),
    CONSTRAINT chk_seg_coords CHECK (
        start_lat BETWEEN -90 AND 90 AND end_lat BETWEEN -90 AND 90 AND
        start_lng BETWEEN -180 AND 180 AND end_lng BETWEEN -180 AND 180
    ),
    CONSTRAINT chk_seg_length CHECK (length_m > 0)
);

-- 7) STOP (Điểm dừng / Trạm xe buýt)
CREATE TABLE STOP (
    stop_id INT AUTO_INCREMENT,
    segment_id INT NULL,
    stop_name VARCHAR(100) NOT NULL,
    address VARCHAR(255) NULL,
    lat DECIMAL(10,7) NOT NULL,
    lng DECIMAL(10,7) NOT NULL,
    PRIMARY KEY (stop_id),
    CONSTRAINT chk_stop_coords CHECK (lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180)
);

-- 8) ROUTE (Tuyến xe buýt)
CREATE TABLE ROUTE (
    route_id INT AUTO_INCREMENT,
    route_name VARCHAR(100) NOT NULL,
    start_point VARCHAR(150) NOT NULL,
    end_point VARCHAR(150) NOT NULL,
    distance_km DECIMAL(8,2) NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (route_id),
    CONSTRAINT chk_route_distance CHECK (distance_km IS NULL OR distance_km > 0)
);

-- 9) ROUTE_STOP (Chi tiết lộ trình tuyến)
CREATE TABLE ROUTE_STOP (
    route_id INT NOT NULL,
    direction ENUM('outbound', 'inbound') NOT NULL DEFAULT 'outbound',
    stop_id INT NOT NULL,
    stop_order INT NOT NULL,
    PRIMARY KEY (route_id, direction, stop_id),
    CONSTRAINT chk_routestop_order CHECK (stop_order >= 1)
);

-- Phân hệ 3: Lập lịch và Điều hành Chuyến xe

-- 10) SCHEDULE (Lịch trình cố định)
CREATE TABLE SCHEDULE (
    schedule_id INT AUTO_INCREMENT,
    route_id INT NOT NULL,
    direction ENUM('outbound', 'inbound') NOT NULL,
    departure_time TIME NOT NULL,
    arrival_time TIME NOT NULL,
    days_of_week VARCHAR(50) NOT NULL,
    bus_id INT NULL,
    driver_id INT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    PRIMARY KEY (schedule_id),
    CONSTRAINT chk_schedule_active CHECK (is_active IN (0, 1))
);

-- 11) TRIP (Chuyến xe thực tế)
CREATE TABLE TRIP (
    trip_id INT AUTO_INCREMENT,
    route_id INT NOT NULL,
    bus_id INT NOT NULL,
    driver_id INT NOT NULL,
    sched_dep_time DATETIME NOT NULL,
    sched_arr_time DATETIME NOT NULL,
    actual_dep_time DATETIME NULL,
    actual_arr_time DATETIME NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (trip_id),
    CONSTRAINT chk_trip_sched_time CHECK (sched_arr_time >= sched_dep_time),
    CONSTRAINT chk_trip_actual_time CHECK (actual_arr_time IS NULL OR actual_dep_time IS NULL OR actual_arr_time >= actual_dep_time)
);

-- Phân hệ 4: Bán vé và Kiểm soát Soát vé

-- 12) TICKET (Vé xe)
CREATE TABLE TICKET (
    ticket_id INT AUTO_INCREMENT,
    ticket_code VARCHAR(32) NOT NULL UNIQUE,
    passenger_id INT NULL,
    ticket_type VARCHAR(20) NOT NULL,
    trip_id INT NULL,
    route_id INT NULL,
    seat_number VARCHAR(5) NULL,
    original_price INT NOT NULL,
    discount_rate FLOAT DEFAULT 0,
    valid_from DATETIME NULL,
    valid_to DATETIME NULL,
    max_rides INT NULL,
    rides_used INT DEFAULT 0,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    payment_method VARCHAR(30) NULL,
    paid_at DATETIME NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (ticket_id),
    CONSTRAINT chk_ticket_price CHECK (original_price >= 0),
    CONSTRAINT chk_ticket_discount CHECK (discount_rate BETWEEN 0 AND 1),
    CONSTRAINT chk_ticket_rides CHECK (rides_used >= 0 AND (max_rides IS NULL OR rides_used <= max_rides)),
    CONSTRAINT chk_ticket_valid_period CHECK (valid_to IS NULL OR valid_from IS NULL OR valid_to >= valid_from)
);

-- 13) TICKET_SCAN (Lịch sử quẹt vé)
CREATE TABLE TICKET_SCAN (
    scan_id INT AUTO_INCREMENT,
    ticket_id INT NULL,
    scanned_code VARCHAR(32) NOT NULL,
    bus_id INT NOT NULL,
    trip_id INT NULL,
    scanned_at DATETIME NOT NULL,
    result VARCHAR(30) NOT NULL,
    PRIMARY KEY (scan_id)
);

-- Phân hệ 5: Giám sát Thời gian thực và Dự đoán Độ đông

-- 14) GPS_LOG (Lịch sử định vị GPS)
CREATE TABLE GPS_LOG (
    gps_id INT AUTO_INCREMENT,
    bus_id INT NOT NULL,
    trip_id INT NULL,
    recorded_at DATETIME NOT NULL,
    lat FLOAT NOT NULL,
    lng FLOAT NOT NULL,
    speed_kmh FLOAT NULL,
    heading INT NULL,
    PRIMARY KEY (gps_id),
    CONSTRAINT chk_gps_coords CHECK (lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180),
    CONSTRAINT chk_gps_speed CHECK (speed_kmh IS NULL OR speed_kmh >= 0),
    CONSTRAINT chk_gps_heading CHECK (heading IS NULL OR heading BETWEEN 0 AND 360)
);

-- 15) BUS_STATE (Trạng thái tức thời của xe buýt - Có bổ sung signal_status)
CREATE TABLE BUS_STATE (
    bus_id INT NOT NULL,
    trip_id INT NULL,
    segment_id INT NULL,
    next_stop_id INT NULL,
    lat DECIMAL(10,7) NOT NULL,
    lng DECIMAL(10,7) NOT NULL,
    speed_kmh FLOAT NULL,
    passenger_count INT DEFAULT 0,
    eta_seconds INT NULL,
    signal_status ENUM('online', 'estimated', 'offline') NOT NULL DEFAULT 'online',
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (bus_id),
    CONSTRAINT chk_state_coords CHECK (lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180),
    CONSTRAINT chk_state_speed CHECK (speed_kmh IS NULL OR speed_kmh >= 0),
    CONSTRAINT chk_state_pax CHECK (passenger_count >= 0),
    CONSTRAINT chk_state_eta CHECK (eta_seconds IS NULL OR eta_seconds >= 0)
);

-- 16) TRAFFIC_STATUS (Tình trạng giao thông thời gian thực)
CREATE TABLE TRAFFIC_STATUS (
    segment_id INT NOT NULL,
    avg_speed FLOAT NOT NULL,
    congestion_level ENUM('smooth', 'moderate', 'heavy', 'blocked') NOT NULL,
    active_buses INT DEFAULT 0,
    measured_at DATETIME NOT NULL,
    PRIMARY KEY (segment_id),
    CONSTRAINT chk_traffic_speed CHECK (avg_speed >= 0),
    CONSTRAINT chk_traffic_buses CHECK (active_buses >= 0)
);

-- 17) PASSENGER_LOG (Nhật ký đếm khách lên/xuống tại trạm)
CREATE TABLE PASSENGER_LOG (
    count_id INT AUTO_INCREMENT,
    trip_id INT NOT NULL,
    stop_id INT NOT NULL,
    boarded INT NOT NULL DEFAULT 0,
    alighted INT NOT NULL DEFAULT 0,
    recorded_at DATETIME NOT NULL,
    PRIMARY KEY (count_id),
    CONSTRAINT chk_paxlog_counts CHECK (boarded >= 0 AND alighted >= 0)
);

-- 18) CROWD_FORECAST (Dự đoán độ đông chuyến xe)
CREATE TABLE CROWD_FORECAST (
    forecast_id INT AUTO_INCREMENT,
    trip_id INT NOT NULL,
    stop_id INT NOT NULL,
    predicted_count INT NOT NULL,
    predicted_at DATETIME NOT NULL,
    PRIMARY KEY (forecast_id),
    CONSTRAINT chk_forecast_count CHECK (predicted_count >= 0)
);

-- Phân hệ 6: Phản hồi, Bảo dưỡng và Sự cố

-- 19) REVIEW (Đánh giá chuyến đi)
CREATE TABLE REVIEW (
    review_id INT AUTO_INCREMENT,
    user_id INT NOT NULL,
    trip_id INT NOT NULL,
    rating INT NOT NULL,
    comments TEXT NULL,
    submitted_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (review_id),
    CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5)
);

-- 20) MAINTENANCE (Nhật ký bảo dưỡng)
CREATE TABLE MAINTENANCE (
    log_id INT AUTO_INCREMENT,
    bus_id INT NOT NULL,
    inspect_date DATE NOT NULL,
    issue TEXT NULL,
    maint_type VARCHAR(30) NOT NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    cost INT NULL,
    PRIMARY KEY (log_id),
    CONSTRAINT chk_maint_cost CHECK (cost IS NULL OR cost >= 0)
);

-- 21) INCIDENT (Sự cố vận hành)
CREATE TABLE INCIDENT (
    incident_id INT AUTO_INCREMENT,
    route_id INT NULL,
    trip_id INT NULL,
    bus_id INT NULL,
    occurred_at DATETIME NOT NULL,
    location VARCHAR(255) NULL,
    incident_type VARCHAR(30) NOT NULL,
    severity VARCHAR(20) NOT NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (incident_id)
);

-- ============================================================================
-- PHẦN 2: THÊM TOÀN BỘ RÀNG BUỘC KHÓA NGOẠI (FOREIGN KEY)
-- ============================================================================

-- 2) PASSENGER
ALTER TABLE PASSENGER
    ADD CONSTRAINT fk_passenger_user FOREIGN KEY (user_id) REFERENCES APP_USER(user_id);

-- 6) SEGMENT
ALTER TABLE SEGMENT
    ADD CONSTRAINT fk_segment_road FOREIGN KEY (road_id) REFERENCES ROAD(road_id);

-- 7) STOP
ALTER TABLE STOP
    ADD CONSTRAINT fk_stop_segment FOREIGN KEY (segment_id) REFERENCES SEGMENT(segment_id);

-- 9) ROUTE_STOP
ALTER TABLE ROUTE_STOP
    ADD CONSTRAINT fk_routestop_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_routestop_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

-- 10) SCHEDULE
ALTER TABLE SCHEDULE
    ADD CONSTRAINT fk_schedule_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_schedule_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_schedule_driver FOREIGN KEY (driver_id) REFERENCES DRIVER(driver_id);

-- 11) TRIP
ALTER TABLE TRIP
    ADD CONSTRAINT fk_trip_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_trip_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_trip_driver FOREIGN KEY (driver_id) REFERENCES DRIVER(driver_id);

-- 12) TICKET
ALTER TABLE TICKET
    ADD CONSTRAINT fk_ticket_passenger FOREIGN KEY (passenger_id) REFERENCES PASSENGER(passenger_id),
    ADD CONSTRAINT fk_ticket_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_ticket_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id);

-- 13) TICKET_SCAN
ALTER TABLE TICKET_SCAN
    ADD CONSTRAINT fk_scan_ticket FOREIGN KEY (ticket_id) REFERENCES TICKET(ticket_id),
    ADD CONSTRAINT fk_scan_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_scan_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id);

-- 14) GPS_LOG
ALTER TABLE GPS_LOG
    ADD CONSTRAINT fk_gps_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_gps_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id);

-- 15) BUS_STATE
ALTER TABLE BUS_STATE
    ADD CONSTRAINT fk_state_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_state_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_state_segment FOREIGN KEY (segment_id) REFERENCES SEGMENT(segment_id),
    ADD CONSTRAINT fk_state_next_stop FOREIGN KEY (next_stop_id) REFERENCES STOP(stop_id);

-- 16) TRAFFIC_STATUS
ALTER TABLE TRAFFIC_STATUS
    ADD CONSTRAINT fk_traffic_segment FOREIGN KEY (segment_id) REFERENCES SEGMENT(segment_id);

-- 17) PASSENGER_LOG
ALTER TABLE PASSENGER_LOG
    ADD CONSTRAINT fk_paxlog_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_paxlog_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

-- 18) CROWD_FORECAST
ALTER TABLE CROWD_FORECAST
    ADD CONSTRAINT fk_forecast_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_forecast_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

-- 19) REVIEW
ALTER TABLE REVIEW
    ADD CONSTRAINT fk_review_user FOREIGN KEY (user_id) REFERENCES APP_USER(user_id),
    ADD CONSTRAINT fk_review_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id);

-- 20) MAINTENANCE
ALTER TABLE MAINTENANCE
    ADD CONSTRAINT fk_maint_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id);

-- 21) INCIDENT
ALTER TABLE INCIDENT
    ADD CONSTRAINT fk_incident_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_incident_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_incident_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id);

-- ============================================================================
-- PHẦN 3: HÀM (FUNCTIONS) VÀ THỦ TỤC LƯU TRỮ (STORED PROCEDURES)
-- ============================================================================

DELIMITER //

-- Hàm 1: Tính giá vé thực tế sau khi áp dụng tỷ lệ giảm giá
CREATE FUNCTION fn_calc_final_ticket_price(p_original_price INT, p_discount_rate FLOAT)
RETURNS INT
DETERMINISTIC
BEGIN
    RETURN ROUND(p_original_price * (1 - COALESCE(p_discount_rate, 0)));
END //

-- Hàm 2: Đánh giá nhãn mức độ đông ('low', 'medium', 'high', 'full') từ số khách và sức chứa xe
CREATE FUNCTION fn_get_crowd_level(p_passenger_count INT, p_bus_id INT)
RETURNS VARCHAR(10)
READS SQL DATA
BEGIN
    DECLARE v_total_capacity INT DEFAULT 0;
    DECLARE v_ratio FLOAT DEFAULT 0;

    SELECT COALESCE(seating_capacity, 0) + COALESCE(standing_capacity, 0)
    INTO v_total_capacity
    FROM BUS
    WHERE bus_id = p_bus_id;

    IF v_total_capacity <= 0 THEN
        RETURN 'unknown';
    END IF;

    SET v_ratio = p_passenger_count / v_total_capacity;

    IF v_ratio < 0.4 THEN
        RETURN 'low';
    ELSEIF v_ratio < 0.75 THEN
        RETURN 'medium';
    ELSEIF v_ratio <= 1.0 THEN
        RETURN 'high';
    ELSE
        RETURN 'full';
    END IF;
END //

-- Thủ tục 1: Cập nhật tín hiệu GPS (Ghi vào GPS_LOG và UPSERT BUS_STATE chống ghi đè trễ)
CREATE PROCEDURE sp_ingest_gps_signal(
    IN p_bus_id INT,
    IN p_trip_id INT,
    IN p_segment_id INT,
    IN p_next_stop_id INT,
    IN p_lat DECIMAL(10,7),
    IN p_lng DECIMAL(10,7),
    IN p_speed_kmh FLOAT,
    IN p_heading INT,
    IN p_eta_seconds INT,
    IN p_recorded_at DATETIME
)
BEGIN
    -- 1. Luôn lưu đầy đủ vào bảng lịch sử GPS_LOG (kể cả gói tin gửi bù từ trong hầm)
    INSERT INTO GPS_LOG (bus_id, trip_id, recorded_at, lat, lng, speed_kmh, heading)
    VALUES (p_bus_id, p_trip_id, p_recorded_at, p_lat, p_lng, p_speed_kmh, p_heading);

    -- 2. Cập nhật trạng thái tức thời BUS_STATE chỉ khi gói tin mới hơn thời điểm hiện có
    INSERT INTO BUS_STATE (
        bus_id, trip_id, segment_id, next_stop_id, lat, lng,
        speed_kmh, eta_seconds, signal_status, updated_at
    )
    VALUES (
        p_bus_id, p_trip_id, p_segment_id, p_next_stop_id, p_lat, p_lng,
        p_speed_kmh, p_eta_seconds, 'online', p_recorded_at
    )
    ON DUPLICATE KEY UPDATE
        trip_id = IF(p_recorded_at >= updated_at, p_trip_id, trip_id),
        segment_id = IF(p_recorded_at >= updated_at, p_segment_id, segment_id),
        next_stop_id = IF(p_recorded_at >= updated_at, p_next_stop_id, next_stop_id),
        lat = IF(p_recorded_at >= updated_at, p_lat, lat),
        lng = IF(p_recorded_at >= updated_at, p_lng, lng),
        speed_kmh = IF(p_recorded_at >= updated_at, p_speed_kmh, speed_kmh),
        eta_seconds = IF(p_recorded_at >= updated_at, p_eta_seconds, eta_seconds),
        signal_status = IF(p_recorded_at >= updated_at, 'online', signal_status),
        updated_at = IF(p_recorded_at >= updated_at, p_recorded_at, updated_at);
END //

-- Thủ tục 2: Ghi nhận hành khách lên/xuống tại trạm & tự động cập nhật số khách hiện tại trên xe
CREATE PROCEDURE sp_record_passenger_count(
    IN p_trip_id INT,
    IN p_stop_id INT,
    IN p_boarded INT,
    IN p_alighted INT,
    IN p_recorded_at DATETIME
)
BEGIN
    DECLARE v_bus_id INT;

    -- Lưu nhật ký đếm khách
    INSERT INTO PASSENGER_LOG (trip_id, stop_id, boarded, alighted, recorded_at)
    VALUES (p_trip_id, p_stop_id, p_boarded, p_alighted, p_recorded_at);

    -- Tìm xe đang chạy chuyến này và cập nhật tổng khách tức thời trên BUS_STATE
    SELECT bus_id INTO v_bus_id FROM TRIP WHERE trip_id = p_trip_id;

    IF v_bus_id IS NOT NULL THEN
        UPDATE BUS_STATE
        SET passenger_count = GREATEST(0, COALESCE(passenger_count, 0) + p_boarded - p_alighted),
            updated_at = GREATEST(updated_at, p_recorded_at)
        WHERE bus_id = v_bus_id;
    END IF;
END //

-- Thủ tục 3: Xử lý quẹt vé QR trên xe (Kiểm tra hợp lệ, ghi log TICKET_SCAN và trừ lượt vé)
CREATE PROCEDURE sp_validate_and_scan_ticket(
    IN p_ticket_code VARCHAR(32),
    IN p_bus_id INT,
    IN p_trip_id INT,
    IN p_scanned_at DATETIME,
    OUT p_scan_result VARCHAR(30)
)
BEGIN
    DECLARE v_ticket_id INT DEFAULT NULL;
    DECLARE v_status VARCHAR(20);
    DECLARE v_valid_from DATETIME;
    DECLARE v_valid_to DATETIME;
    DECLARE v_max_rides INT;
    DECLARE v_rides_used INT;

    SELECT ticket_id, status, valid_from, valid_to, max_rides, rides_used
    INTO v_ticket_id, v_status, v_valid_from, v_valid_to, v_max_rides, v_rides_used
    FROM TICKET
    WHERE ticket_code = p_ticket_code
    LIMIT 1;

    IF v_ticket_id IS NULL THEN
        SET p_scan_result = 'INVALID_CODE';
    ELSEIF v_status <> 'active' THEN
        SET p_scan_result = 'TICKET_INACTIVE';
    ELSEIF (v_valid_from IS NOT NULL AND p_scanned_at < v_valid_from)
        OR (v_valid_to IS NOT NULL AND p_scanned_at > v_valid_to) THEN
        SET p_scan_result = 'EXPIRED';
    ELSEIF v_max_rides IS NOT NULL AND v_rides_used >= v_max_rides THEN
        SET p_scan_result = 'NO_RIDES_LEFT';
    ELSE
        SET p_scan_result = 'VALID';
        -- Tăng số lượt đã dùng; nếu hết lượt tối đa thì chuyển trạng thái sang inactive
        UPDATE TICKET
        SET rides_used = rides_used + 1,
            status = IF(max_rides IS NOT NULL AND (rides_used + 1) >= max_rides, 'inactive', status)
        WHERE ticket_id = v_ticket_id;
    END IF;

    -- Lưu lịch sử quẹt vé vào TICKET_SCAN
    INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, scanned_at, result)
    VALUES (v_ticket_id, p_ticket_code, p_bus_id, p_trip_id, p_scanned_at, p_scan_result);
END //

-- Thủ tục 4: Dự đoán độ đông hành khách cho toàn bộ chuyến xe trong ngày mục tiêu
CREATE PROCEDURE sp_generate_crowd_predictions(IN p_target_date DATE)
BEGIN
    -- Xóa dữ liệu dự đoán cũ của ngày mục tiêu nếu chạy lại
    DELETE FROM CROWD_FORECAST
    WHERE trip_id IN (
        SELECT trip_id FROM TRIP WHERE DATE(sched_dep_time) = p_target_date
    );

    -- Tính dự báo dựa trên trung bình lượng khách ròng lịch sử 30 ngày gần nhất theo tuyến, trạm & khung giờ
    INSERT INTO CROWD_FORECAST (trip_id, stop_id, predicted_count, predicted_at)
    SELECT
        t.trip_id,
        rs.stop_id,
        COALESCE(ROUND(hist.avg_net_pax), 0) AS predicted_count,
        NOW() AS predicted_at
    FROM TRIP t
    JOIN ROUTE_STOP rs ON t.route_id = rs.route_id
    LEFT JOIN (
        SELECT
            t_old.route_id,
            pl.stop_id,
            HOUR(t_old.sched_dep_time) AS dep_hour,
            AVG(GREATEST(0, pl.boarded - pl.alighted)) AS avg_net_pax
        FROM PASSENGER_LOG pl
        JOIN TRIP t_old ON pl.trip_id = t_old.trip_id
        WHERE pl.recorded_at >= DATE_SUB(p_target_date, INTERVAL 30 DAY)
        GROUP BY t_old.route_id, pl.stop_id, HOUR(t_old.sched_dep_time)
    ) hist ON hist.route_id = t.route_id
          AND hist.stop_id = rs.stop_id
          AND hist.dep_hour = HOUR(t.sched_dep_time)
    WHERE DATE(t.sched_dep_time) = p_target_date;
END //

DELIMITER ;
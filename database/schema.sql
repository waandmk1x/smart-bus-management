<<<<<<< Updated upstream
-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: Nov 27, 2026 at 05:23 PM
-- Server version: 10.4.32-MariaDB
-- PHP Version: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


-- TẠO DATABASE
CREATE DATABASE IF NOT EXISTS smart-bus-db;
USE smart-bus-db;

-- 1. BUS - Xe buýt
CREATE TABLE BUS (
    bus_id INT PRIMARY KEY,
    license_plate VARCHAR(20),
    bus_type VARCHAR(50),
    seating_capacity INT,
    standing_capacity INT,
    manufacturer VARCHAR(100),
    manufacture_year INT,
    fuel_type VARCHAR(30),
    registration_expiry_date DATE,
    operational_status VARCHAR(30),
    validator_device_id VARCHAR(50)
);

-- 2. DRIVER - Tài xế
CREATE TABLE DRIVER (
    driver_id INT PRIMARY KEY,
    full_name VARCHAR(100),
    phone_number VARCHAR(15),
    driving_license_number VARCHAR(30),
    driving_license_expiry_date DATE
);

-- 3. PASSENGER - Hành khách
CREATE TABLE PASSENGER (
    passenger_id INT PRIMARY KEY,
    full_name VARCHAR(100),
    phone_number VARCHAR(15),
    email_address VARCHAR(100),
    passenger_type VARCHAR(30)
);

-- 4. ROUTE - Tuyến xe buýt
CREATE TABLE ROUTE (
    route_id INT PRIMARY KEY,
    route_name VARCHAR(100),
    starting_point VARCHAR(150),
    ending_point VARCHAR(150),
    distance_km DECIMAL(8,2)
);

-- 5. BUS_STOP - Trạm dừng
CREATE TABLE BUS_STOP (
    stop_id INT PRIMARY KEY,
    stop_name VARCHAR(100),
    address VARCHAR(255),
    latitude DECIMAL(10,7),
    longitude DECIMAL(10,7)
);

-- 6. ROUTE_STOP - Liên kết tuyến và trạm dừng
CREATE TABLE ROUTE_STOP (
    route_id INT,
    stop_id INT,
    stop_order INT,
    PRIMARY KEY (route_id, stop_id),
    FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    FOREIGN KEY (stop_id) REFERENCES BUS_STOP(stop_id)
);

-- 7. TRIP - Chuyến đi
CREATE TABLE TRIP (
    trip_id INT PRIMARY KEY,
    route_id INT,
    bus_id INT,
    driver_id INT,
    scheduled_departure_time DATETIME,
    scheduled_arrival_time DATETIME,
    actual_departure_time DATETIME,
    actual_arrival_time DATETIME,
    delay_minutes INT,
    trip_status VARCHAR(30),
    FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    FOREIGN KEY (driver_id) REFERENCES DRIVER(driver_id)
);

-- 8. TICKET - Vé xe
CREATE TABLE TICKET (
    ticket_id INT PRIMARY KEY,
    passenger_id INT,
    trip_id INT,
    ticket_type VARCHAR(30),
    original_price DECIMAL(12,2),
    discount_rate DECIMAL(5,2),
    final_price DECIMAL(12,2),
    purchase_date DATETIME,
    validity_status VARCHAR(30),
    payment_method VARCHAR(30),
    payment_amount DECIMAL(12,2),
    payment_time DATETIME,
    payment_status VARCHAR(30),
    FOREIGN KEY (passenger_id) REFERENCES PASSENGER(passenger_id),
    FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id)
);

-- 9. TICKET_SCAN_RECORD - Bản ghi quét vé
CREATE TABLE TICKET_SCAN_RECORD (
    scan_id INT PRIMARY KEY,
    ticket_id INT,
    bus_id INT,
    scan_timestamp DATETIME,
    validation_result VARCHAR(30),
    FOREIGN KEY (ticket_id) REFERENCES TICKET(ticket_id),
    FOREIGN KEY (bus_id) REFERENCES BUS(bus_id)
);

-- 10. GPS_RECORD - Bản ghi GPS
CREATE TABLE GPS_RECORD (
    gps_id BIGINT PRIMARY KEY,
    bus_id INT,
    timestamp DATETIME,
    latitude DECIMAL(10,7),
    longitude DECIMAL(10,7),
    speed DECIMAL(6,2),
    FOREIGN KEY (bus_id) REFERENCES BUS(bus_id)
);

-- 11. MAINTENANCE_LOG - Nhật ký bảo trì
CREATE TABLE MAINTENANCE_LOG (
    log_id INT PRIMARY KEY,
    bus_id INT,
    inspection_date DATE,
    reported_issue TEXT,
    maintenance_type VARCHAR(50),
    resolution_status VARCHAR(30),
    FOREIGN KEY (bus_id) REFERENCES BUS(bus_id)
);

-- 12. OPERATIONAL_INCIDENT - Sự cố vận hành
CREATE TABLE OPERATIONAL_INCIDENT (
    incident_id INT PRIMARY KEY,
    route_id INT,
    timestamp DATETIME,
    location_description VARCHAR(255),
    incident_type VARCHAR(50),
    severity_level VARCHAR(30),
    FOREIGN KEY (route_id) REFERENCES ROUTE(route_id)
);

-- 13. REVIEW - Đánh giá của hành khách
CREATE TABLE REVIEW (
    review_id INT PRIMARY KEY,
    passenger_id INT,
    trip_id INT,
    rating INT,
    comments TEXT,
    submission_date DATETIME,
    FOREIGN KEY (passenger_id) REFERENCES PASSENGER(passenger_id),
    FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id)
);

-- 14. USER - Tài khoản người dùng
CREATE TABLE USER (
    user_id INT PRIMARY KEY,
    username VARCHAR(50),
    password VARCHAR(255),
    full_name VARCHAR(100),
    email VARCHAR(100),
    phone_number VARCHAR(15),
    role VARCHAR(30),
    account_status VARCHAR(30),
    created_at DATETIME
);
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
=======
-- ============================================================================
-- CSDL Hệ thống quản lý xe buýt thông minh: 20 bảng, 6 phân hệ, hàm, thủ tục và trigger.
-- Lượt khách lên/xuống lấy hoàn toàn từ lượt quẹt vé (TICKET_SCAN: tap_in khi lên, tap_out khi xuống).
-- Chạy được trên MariaDB 10.4+ (XAMPP) và MySQL 8.0+. Import thẳng bằng phpMyAdmin hoặc mysql CLI.
-- ============================================================================
DROP DATABASE IF EXISTS smart_bus_db;
CREATE DATABASE smart_bus_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE smart_bus_db;

-- ============================================================================
-- PHẦN 1: TẠO CẤU TRÚC 20 BẢNG, KHÓA CHÍNH VÀ RÀNG BUỘC CHECK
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
    external_ref VARCHAR(64) NULL,  -- id edge của mạng SUMO/OSM, pipeline realtime ánh xạ theo cột này
    PRIMARY KEY (segment_id),
    UNIQUE KEY uq_segment_external_ref (external_ref),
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
    external_ref VARCHAR(64) NULL,  -- id busStop của SUMO/OSM
    PRIMARY KEY (stop_id),
    UNIQUE KEY uq_stop_external_ref (external_ref),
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
    -- active: đã lên kế hoạch hoặc đang chạy; completed: đã về bến cuối (kích hoạt trg_trip_completed_reset_bus); inactive: bị hủy
    status ENUM('active', 'completed', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (trip_id),
    CONSTRAINT chk_trip_sched_time CHECK (sched_arr_time >= sched_dep_time),
    CONSTRAINT chk_trip_actual_time CHECK (actual_arr_time IS NULL OR actual_dep_time IS NULL OR actual_arr_time >= actual_dep_time)
);

-- Phân hệ 4: Bán vé và Kiểm soát Soát vé

-- 12) TICKET (Vé xe). Vé không gắn cứng với 1 chuyến: route_id NULL = vé liên tuyến, khác NULL = vé theo tuyến
--     (khi tap_in phải trùng TRIP.route_id của chuyến đang quẹt).
CREATE TABLE TICKET (
    ticket_id INT AUTO_INCREMENT,
    ticket_code VARCHAR(32) NOT NULL UNIQUE,
    passenger_id INT NULL,
    ticket_type VARCHAR(20) NOT NULL,
    route_id INT NULL,
    seat_number VARCHAR(5) NULL,
    original_price INT NOT NULL,
    discount_rate FLOAT DEFAULT 0,
    valid_from DATETIME NULL,
    valid_to DATETIME NULL,
    max_rides INT NULL,
    rides_used INT DEFAULT 0,
    -- active: dùng được; in_transit: khách đang ở trên xe (đã tap_in, chưa tap_out); inactive: khóa / hết lượt / hết hạn
    status ENUM('active', 'inactive', 'in_transit') NOT NULL DEFAULT 'active',
    payment_method VARCHAR(30) NULL,
    paid_at DATETIME NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (ticket_id),
    CONSTRAINT chk_ticket_price CHECK (original_price >= 0),
    CONSTRAINT chk_ticket_discount CHECK (discount_rate BETWEEN 0 AND 1),
    CONSTRAINT chk_ticket_rides CHECK (rides_used >= 0 AND (max_rides IS NULL OR rides_used <= max_rides)),
    CONSTRAINT chk_ticket_valid_period CHECK (valid_to IS NULL OR valid_from IS NULL OR valid_to >= valid_from)
);

-- 13) TICKET_SCAN (Lịch sử quẹt vé lên/xuống). Là nguồn duy nhất của lượt khách lên (tap_in) và xuống (tap_out).
CREATE TABLE TICKET_SCAN (
    scan_id INT AUTO_INCREMENT,
    ticket_id INT NULL,                          -- NULL khi mã vé không tồn tại (INVALID_CODE)
    scanned_code VARCHAR(32) NOT NULL,
    bus_id INT NOT NULL,
    trip_id INT NULL,                            -- chuyến thực tế tại thời điểm quẹt
    stop_id INT NOT NULL,                        -- trạm dừng nơi quẹt
    scan_type ENUM('tap_in', 'tap_out') NOT NULL,
    scanned_at DATETIME NOT NULL,
    result VARCHAR(30) NOT NULL,                 -- VALID, AUTO_CLOSED (tap_out cưỡng bức) hoặc mã từ chối
    PRIMARY KEY (scan_id),
    -- chặn đầu đọc gửi lặp gói tin khi mạng 4G chập chờn: không cộng/trừ 2 lần vào BUS_STATE.passenger_count
    UNIQUE KEY uq_scan_ticket_trip_type_time (ticket_id, trip_id, scan_type, scanned_at),
    KEY idx_scan_code_time (scanned_code, scanned_at),  -- thủ tục quẹt vé tra lượt gửi lại của cùng mã
    KEY idx_scan_time (scanned_at)                      -- truy vấn theo khung giờ (dashboard: 5 phút gần nhất)
);

-- Phân hệ 5: Giám sát Thời gian thực và Dự đoán Độ đông

-- 14) GPS_LOG (Lịch sử định vị GPS)
CREATE TABLE GPS_LOG (
    gps_id BIGINT AUTO_INCREMENT,  -- bảng ghi nhiều nhất, INT tràn sau ~2,1 tỉ dòng
    bus_id INT NOT NULL,
    trip_id INT NULL,
    recorded_at DATETIME NOT NULL,
    lat FLOAT NOT NULL,
    lng FLOAT NOT NULL,
    speed_kmh FLOAT NULL,
    heading INT NULL,
    PRIMARY KEY (gps_id),
    UNIQUE KEY uq_gps_bus_time (bus_id, recorded_at),  -- 1 xe không có 2 bản ghi cùng thời điểm (chống trùng khi phát lại)
    CONSTRAINT chk_gps_coords CHECK (lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180),
    CONSTRAINT chk_gps_speed CHECK (speed_kmh IS NULL OR speed_kmh >= 0),
    CONSTRAINT chk_gps_heading CHECK (heading IS NULL OR heading BETWEEN 0 AND 360)
);

-- 15) BUS_STATE (Trạng thái tức thời của xe buýt). passenger_count do thủ tục quẹt vé cộng/trừ, hiển thị ngay lên bản đồ.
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
    vehicle_count INT NULL,  -- tổng số phương tiện trên đoạn ở lần đo (mật độ = vehicle_count / length_m * 1000)
    measured_at DATETIME NOT NULL,
    PRIMARY KEY (segment_id),
    CONSTRAINT chk_traffic_speed CHECK (avg_speed >= 0),
    CONSTRAINT chk_traffic_buses CHECK (active_buses >= 0),
    CONSTRAINT chk_traffic_vehicles CHECK (vehicle_count >= 0)
);

-- 17) CROWD_FORECAST (Dự đoán độ đông chuyến xe, theo từng cặp chuyến - trạm)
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

-- 18) REVIEW (Đánh giá chuyến đi)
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

-- 19) MAINTENANCE (Nhật ký bảo dưỡng)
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

-- 20) INCIDENT (Sự cố vận hành)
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
    ADD CONSTRAINT fk_ticket_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id);

-- 13) TICKET_SCAN
ALTER TABLE TICKET_SCAN
    ADD CONSTRAINT fk_scan_ticket FOREIGN KEY (ticket_id) REFERENCES TICKET(ticket_id),
    ADD CONSTRAINT fk_scan_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_scan_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_scan_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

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

-- 17) CROWD_FORECAST
ALTER TABLE CROWD_FORECAST
    ADD CONSTRAINT fk_forecast_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_forecast_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

-- 18) REVIEW
ALTER TABLE REVIEW
    ADD CONSTRAINT fk_review_user FOREIGN KEY (user_id) REFERENCES APP_USER(user_id),
    ADD CONSTRAINT fk_review_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id);

-- 19) MAINTENANCE
ALTER TABLE MAINTENANCE
    ADD CONSTRAINT fk_maint_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id);

-- 20) INCIDENT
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
    VALUES (p_bus_id, p_trip_id, p_recorded_at, p_lat, p_lng, p_speed_kmh, p_heading)
    ON DUPLICATE KEY UPDATE gps_id = gps_id;  -- gói tin gửi lại (cùng xe, cùng thời điểm) thì bỏ qua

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


-- Thủ tục 2: Soát vé lên/xuống xe trong 1 transaction (đầu đọc QR trên xe gọi mỗi lần quẹt)
--   tap_in : tra TRIP lấy tuyến thực tế của chuyến (chuyến phải còn 'active'); vé phải 'active', còn hạn, còn lượt và đúng tuyến
--            (TICKET.route_id NULL = liên tuyến, hoặc = tuyến của chuyến). Đạt: ghi VALID, rides_used + 1,
--            vé chuyển 'in_transit', BUS_STATE.passenger_count + 1.
--   tap_out: vé phải 'in_transit' và lượt tap_in VALID gần nhất của vé thuộc đúng chuyến p_trip_id. Đạt: ghi VALID,
--            tính cước chặng, vé về 'active' ('inactive' nếu hết lượt/hết hạn), passenger_count - 1 (không âm).
--   Gói tin gửi lại (cùng mã, xe, loại quẹt, thời điểm) trả kết quả cũ, không ghi thêm, không cộng/trừ khách lần 2.
--   Mã từ chối: INVALID_CODE; tap_in: TRIP_NOT_FOUND, TRIP_CLOSED, ALREADY_IN_TRANSIT, TICKET_INACTIVE, EXPIRED,
--   NO_RIDES_LEFT, WRONG_ROUTE; tap_out: NOT_IN_TRANSIT, TRIP_MISMATCH. Chuyến không tồn tại thì lịch sử ghi trip_id NULL.
--   p_fare: cước chặng (đồng) của lượt tap_out VALID = giá vé sau giảm x số chặng đã đi / tổng số chặng của chiều tuyến,
--           làm tròn lên bội 1.000 đ (không vượt giá vé). Vé không giới hạn lượt (vé tháng) đã trả trước nên bằng 0.
CREATE PROCEDURE sp_validate_and_scan_ticket(
    IN p_ticket_code VARCHAR(32),
    IN p_bus_id INT,
    IN p_trip_id INT,
    IN p_stop_id INT,
    IN p_scan_type VARCHAR(10),
    IN p_scanned_at DATETIME,
    OUT p_scan_result VARCHAR(30),
    OUT p_fare INT
)
BEGIN
    DECLARE v_ticket_id INT DEFAULT NULL;
    DECLARE v_status VARCHAR(20);
    DECLARE v_route_id INT;
    DECLARE v_price INT;
    DECLARE v_discount FLOAT;
    DECLARE v_valid_from DATETIME;
    DECLARE v_valid_to DATETIME;
    DECLARE v_max_rides INT;
    DECLARE v_rides_used INT;
    DECLARE v_actual_route_id INT DEFAULT NULL;
    DECLARE v_trip_id INT DEFAULT NULL;          -- p_trip_id nếu chuyến tồn tại, NULL nếu không (ghi lịch sử không vướng khóa ngoại)
    DECLARE v_trip_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_in_trip_id INT DEFAULT NULL;
    DECLARE v_in_stop_id INT DEFAULT NULL;
    DECLARE v_legs INT DEFAULT NULL;
    DECLARE v_total_legs INT DEFAULT NULL;
    DECLARE v_final_price INT;
    DECLARE v_prev_result VARCHAR(30) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET p_fare = 0;
    IF p_scan_type IS NULL OR p_scan_type NOT IN ('tap_in', 'tap_out') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'p_scan_type phải là tap_in hoặc tap_out';
    END IF;

    START TRANSACTION;
    -- FOR UPDATE: 2 đầu đọc quẹt cùng 1 vé phải xếp hàng, nếu không cả 2 cùng đọc trạng thái cũ và cùng ra VALID
    SELECT ticket_id, status, route_id, original_price, discount_rate, valid_from, valid_to, max_rides, rides_used
    INTO v_ticket_id, v_status, v_route_id, v_price, v_discount, v_valid_from, v_valid_to, v_max_rides, v_rides_used
    FROM TICKET
    WHERE ticket_code = p_ticket_code
    LIMIT 1
    FOR UPDATE;

    SELECT result INTO v_prev_result
    FROM TICKET_SCAN
    WHERE scanned_code = p_ticket_code AND bus_id = p_bus_id AND scan_type = p_scan_type AND scanned_at = p_scanned_at
    ORDER BY scan_id
    LIMIT 1;

    SELECT trip_id, route_id, status INTO v_trip_id, v_actual_route_id, v_trip_status FROM TRIP WHERE trip_id = p_trip_id;

    IF v_prev_result IS NOT NULL THEN
        SET p_scan_result = v_prev_result;
    ELSEIF v_ticket_id IS NULL THEN
        SET p_scan_result = 'INVALID_CODE';
    ELSEIF p_scan_type = 'tap_in' THEN
        IF v_actual_route_id IS NULL THEN
            SET p_scan_result = 'TRIP_NOT_FOUND';
        ELSEIF v_trip_status <> 'active' THEN
            -- chuyến đã completed/inactive: trigger chốt vé đã chạy xong, nhận lên xe nữa thì vé kẹt in_transit mãi
            SET p_scan_result = 'TRIP_CLOSED';
        ELSEIF v_status = 'in_transit' THEN
            SET p_scan_result = 'ALREADY_IN_TRANSIT';
        ELSEIF v_status <> 'active' THEN
            SET p_scan_result = 'TICKET_INACTIVE';
        ELSEIF (v_valid_from IS NOT NULL AND p_scanned_at < v_valid_from)
            OR (v_valid_to IS NOT NULL AND p_scanned_at > v_valid_to) THEN
            SET p_scan_result = 'EXPIRED';
        ELSEIF v_max_rides IS NOT NULL AND v_rides_used >= v_max_rides THEN
            SET p_scan_result = 'NO_RIDES_LEFT';
        ELSEIF v_route_id IS NOT NULL AND v_route_id <> v_actual_route_id THEN
            SET p_scan_result = 'WRONG_ROUTE';
        ELSE
            SET p_scan_result = 'VALID';
            UPDATE TICKET SET rides_used = rides_used + 1, status = 'in_transit' WHERE ticket_id = v_ticket_id;
            UPDATE BUS_STATE SET passenger_count = COALESCE(passenger_count, 0) + 1 WHERE bus_id = p_bus_id;
        END IF;
    ELSE
        -- tap_out: đối chiếu lượt tap_in hợp lệ gần nhất của vé
        SELECT trip_id, stop_id INTO v_in_trip_id, v_in_stop_id
        FROM TICKET_SCAN
        WHERE ticket_id = v_ticket_id AND scan_type = 'tap_in' AND result = 'VALID'
        ORDER BY scanned_at DESC, scan_id DESC
        LIMIT 1;

        IF v_status <> 'in_transit' THEN
            SET p_scan_result = 'NOT_IN_TRANSIT';
        ELSEIF v_in_trip_id IS NULL OR p_trip_id IS NULL OR v_in_trip_id <> p_trip_id THEN
            SET p_scan_result = 'TRIP_MISMATCH';
        ELSE
            SET p_scan_result = 'VALID';
            -- Số chặng đã đi và tổng số chặng, trên chiều tuyến chứa cả trạm lên lẫn trạm xuống
            SELECT b.stop_order - a.stop_order,
                   (SELECT MAX(x.stop_order) - 1 FROM ROUTE_STOP x WHERE x.route_id = a.route_id AND x.direction = a.direction)
            INTO v_legs, v_total_legs
            FROM TRIP t
            JOIN ROUTE_STOP a ON a.route_id = t.route_id AND a.stop_id = v_in_stop_id
            JOIN ROUTE_STOP b ON b.route_id = a.route_id AND b.direction = a.direction AND b.stop_id = p_stop_id
            WHERE t.trip_id = p_trip_id
            ORDER BY b.stop_order >= a.stop_order DESC
            LIMIT 1;

            IF v_max_rides IS NOT NULL THEN
                SET v_final_price = fn_calc_final_ticket_price(v_price, v_discount);
                SET p_fare = IF(v_legs IS NULL OR v_total_legs IS NULL OR v_total_legs <= 0, v_final_price,
                    LEAST(v_final_price, CEIL(v_final_price * GREATEST(v_legs, 0) / v_total_legs / 1000) * 1000));
            END IF;

            UPDATE TICKET
            SET status = IF((v_max_rides IS NOT NULL AND v_rides_used >= v_max_rides)
                            OR (v_valid_to IS NOT NULL AND p_scanned_at > v_valid_to), 'inactive', 'active')
            WHERE ticket_id = v_ticket_id;
            UPDATE BUS_STATE SET passenger_count = GREATEST(0, COALESCE(passenger_count, 0) - 1) WHERE bus_id = p_bus_id;
        END IF;
    END IF;

    -- Lưu lịch sử quẹt vé (lượt gửi lại thì không ghi thêm)
    IF v_prev_result IS NULL THEN
        INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result)
        VALUES (v_ticket_id, p_ticket_code, p_bus_id, v_trip_id, p_stop_id, p_scan_type, p_scanned_at, p_scan_result);
    END IF;
    COMMIT;
END //

-- Thủ tục 3: Chốt các vé quên quẹt xuống khi chuyến về bến cuối (TRIP.status = 'completed', gọi từ trigger bên dưới).
-- Vé đang 'in_transit' có lượt tap_in hợp lệ gần nhất thuộc p_trip_id được sinh 1 lượt tap_out cưỡng bức (result
-- 'AUTO_CLOSED') tại trạm cuối của chiều tuyến (ROUTE_STOP), vé mở khóa cho chuyến sau, BUS_STATE.passenger_count = 0.
-- Không tự mở transaction: chạy trong transaction của câu UPDATE TRIP đã kích hoạt trigger (trigger cấm COMMIT).
CREATE PROCEDURE sp_close_unclosed_tap_ins(IN p_trip_id INT)
BEGIN
    DECLARE v_bus_id INT DEFAULT NULL;
    DECLARE v_route_id INT DEFAULT NULL;
    DECLARE v_closed_at DATETIME;
    DECLARE v_direction VARCHAR(10) DEFAULT NULL;
    DECLARE v_end_stop_id INT DEFAULT NULL;

    SELECT bus_id, route_id, COALESCE(actual_arr_time, NOW())
    INTO v_bus_id, v_route_id, v_closed_at
    FROM TRIP
    WHERE trip_id = p_trip_id;

    -- TRIP không lưu chiều chạy: lấy chiều chứa nhiều trạm tap_in nhất của chuyến
    SELECT rs.direction INTO v_direction
    FROM TICKET_SCAN s
    JOIN ROUTE_STOP rs ON rs.route_id = v_route_id AND rs.stop_id = s.stop_id
    WHERE s.trip_id = p_trip_id AND s.scan_type = 'tap_in'
    GROUP BY rs.direction
    ORDER BY COUNT(*) DESC
    LIMIT 1;

    SELECT stop_id INTO v_end_stop_id
    FROM ROUTE_STOP
    WHERE route_id = v_route_id AND direction = COALESCE(v_direction, 'outbound')
    ORDER BY stop_order DESC
    LIMIT 1;

    INSERT INTO TICKET_SCAN (ticket_id, scanned_code, bus_id, trip_id, stop_id, scan_type, scanned_at, result)
    SELECT t.ticket_id, t.ticket_code, v_bus_id, p_trip_id, COALESCE(v_end_stop_id, s.stop_id), 'tap_out',
           GREATEST(v_closed_at, s.scanned_at), 'AUTO_CLOSED'
    FROM TICKET_SCAN s
    JOIN TICKET t ON t.ticket_id = s.ticket_id AND t.status = 'in_transit'
    WHERE s.trip_id = p_trip_id AND s.scan_type = 'tap_in' AND s.result = 'VALID'
      AND NOT EXISTS (   -- chỉ lấy lượt tap_in hợp lệ gần nhất của vé
          SELECT 1 FROM TICKET_SCAN n
          WHERE n.ticket_id = s.ticket_id AND n.scan_type = 'tap_in' AND n.result = 'VALID'
            AND (n.scanned_at > s.scanned_at OR (n.scanned_at = s.scanned_at AND n.scan_id > s.scan_id)));

    UPDATE TICKET t
    JOIN TICKET_SCAN s ON s.ticket_id = t.ticket_id AND s.trip_id = p_trip_id
                      AND s.scan_type = 'tap_out' AND s.result = 'AUTO_CLOSED'
    SET t.status = IF((t.max_rides IS NOT NULL AND t.rides_used >= t.max_rides)
                      OR (t.valid_to IS NOT NULL AND s.scanned_at > t.valid_to), 'inactive', 'active')
    WHERE t.status = 'in_transit';

    -- Xe đã nhận chuyến mới (BUS_STATE.trip_id khác) thì không xóa số khách của chuyến mới
    UPDATE BUS_STATE
    SET passenger_count = 0
    WHERE bus_id = v_bus_id AND (trip_id IS NULL OR trip_id = p_trip_id);
END //

-- Thủ tục 4: Dự đoán độ đông hành khách cho toàn bộ chuyến xe trong ngày mục tiêu
CREATE PROCEDURE sp_generate_crowd_predictions(IN p_target_date DATE)
BEGIN
    -- Xóa dữ liệu dự đoán cũ của ngày mục tiêu nếu chạy lại
    DELETE FROM CROWD_FORECAST
    WHERE trip_id IN (
        SELECT trip_id FROM TRIP WHERE DATE(sched_dep_time) = p_target_date
    );

    -- Dự báo = trung bình số khách ĐANG Ở TRÊN XE sau mỗi trạm, 30 ngày gần nhất, theo tuyến, trạm & giờ xuất bến.
    -- Nguồn: TICKET_SCAN (VALID và tap_out cưỡng bức AUTO_CLOSED). Số khách sau 1 trạm = cộng dồn theo thời gian trong
    -- từng chuyến lịch sử của (+1 mỗi tap_in, -1 mỗi tap_out): hàm cửa sổ SUM(...) OVER (PARTITION BY trip_id
    -- ORDER BY scanned_at) chạy trên các lượt quẹt đã gộp theo (chuyến, trạm).
    INSERT INTO CROWD_FORECAST (trip_id, stop_id, predicted_count, predicted_at)
    SELECT
        t.trip_id,
        rs.stop_id,
        COALESCE(ROUND(hist.avg_load), 0) AS predicted_count,
        NOW() AS predicted_at
    FROM TRIP t
    JOIN ROUTE_STOP rs ON t.route_id = rs.route_id
    LEFT JOIN (
        SELECT route_id, stop_id, dep_hour, AVG(load_after) AS avg_load
        FROM (
            SELECT
                t_old.route_id,
                s.stop_id,
                HOUR(t_old.sched_dep_time) AS dep_hour,
                GREATEST(0, SUM(SUM(CASE WHEN s.scan_type = 'tap_in' THEN 1 ELSE -1 END))
                    OVER (PARTITION BY s.trip_id ORDER BY MIN(s.scanned_at))) AS load_after
            FROM TICKET_SCAN s
            JOIN TRIP t_old ON s.trip_id = t_old.trip_id
            WHERE s.result IN ('VALID', 'AUTO_CLOSED')
              AND s.scanned_at >= DATE_SUB(p_target_date, INTERVAL 30 DAY)
            GROUP BY s.trip_id, s.stop_id, t_old.route_id, HOUR(t_old.sched_dep_time)
        ) per_stop
        GROUP BY route_id, stop_id, dep_hour
    ) hist ON hist.route_id = t.route_id
          AND hist.stop_id = rs.stop_id
          AND hist.dep_hour = HOUR(t.sched_dep_time)
    WHERE DATE(t.sched_dep_time) = p_target_date;
END //

-- ============================================================================
-- PHẦN 4: TRIGGER
-- ============================================================================

-- Chuyến chuyển sang 'completed' (xe về bến cuối): chốt vé quên tap_out và đưa số khách trên xe về 0 trước chuyến kế tiếp
CREATE TRIGGER trg_trip_completed_reset_bus
AFTER UPDATE ON TRIP
FOR EACH ROW
BEGIN
    IF NEW.status = 'completed' AND OLD.status <> 'completed' THEN
        CALL sp_close_unclosed_tap_ins(NEW.trip_id);
    END IF;
END //

DELIMITER ;
>>>>>>> Stashed changes

CREATE DATABASE smart_bus_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE smart_bus_db;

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
    PRIMARY KEY (user_id)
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
    PRIMARY KEY (bus_id)
);

-- 5) ROAD (Tuyến đường vật lý)
CREATE TABLE ROAD (
    road_id INT AUTO_INCREMENT,
    road_name VARCHAR(150) NOT NULL,
    road_type VARCHAR(30) NULL,
    speed_limit INT NULL,
    lanes_count INT NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (road_id)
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
    PRIMARY KEY (segment_id)
);

-- 7) STOP (Điểm dừng / Trạm xe buýt)
CREATE TABLE STOP (
    stop_id INT AUTO_INCREMENT,
    segment_id INT NULL,
    stop_name VARCHAR(100) NOT NULL,
    address VARCHAR(255) NULL,
    lat DECIMAL(10,7) NOT NULL,
    lng DECIMAL(10,7) NOT NULL,
    PRIMARY KEY (stop_id)
);

-- 8) ROUTE (Tuyến xe buýt)
CREATE TABLE ROUTE (
    route_id INT AUTO_INCREMENT,
    route_name VARCHAR(100) NOT NULL,
    start_point VARCHAR(150) NOT NULL,
    end_point VARCHAR(150) NOT NULL,
    distance_km DECIMAL(8,2) NULL,
    status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
    PRIMARY KEY (route_id)
);

-- 9) ROUTE_STOP (Chi tiết lộ trình tuyến)
CREATE TABLE ROUTE_STOP (
    route_id INT NOT NULL,
    direction ENUM('outbound', 'inbound') NOT NULL DEFAULT 'outbound',
    stop_id INT NOT NULL,
    stop_order INT NOT NULL,
    PRIMARY KEY (route_id, direction, stop_id)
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
    PRIMARY KEY (schedule_id)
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
    PRIMARY KEY (trip_id)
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
    PRIMARY KEY (ticket_id)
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
    PRIMARY KEY (gps_id)
);

-- 15) BUS_STATE (Trạng thái tức thời của xe buýt)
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
    updated_at DATETIME NOT NULL,
    PRIMARY KEY (bus_id)
);

-- 16) TRAFFIC_STATUS (Tình trạng giao thông thời gian thực)
CREATE TABLE TRAFFIC_STATUS (
    segment_id INT NOT NULL,
    avg_speed FLOAT NOT NULL,
    congestion_level ENUM('smooth', 'moderate', 'heavy', 'blocked') NOT NULL,
    active_buses INT DEFAULT 0,
    measured_at DATETIME NOT NULL,
    PRIMARY KEY (segment_id)
);

-- 17) PASSENGER_LOG (Nhật ký đếm khách lên/xuống tại trạm)
CREATE TABLE PASSENGER_LOG (
    count_id INT AUTO_INCREMENT,
    trip_id INT NOT NULL,
    stop_id INT NOT NULL,
    boarded INT NOT NULL DEFAULT 0,
    alighted INT NOT NULL DEFAULT 0,
    recorded_at DATETIME NOT NULL,
    PRIMARY KEY (count_id)
);

-- 18) CROWD_FORECAST (Dự đoán độ đông chuyến xe)
CREATE TABLE CROWD_FORECAST (
    forecast_id INT AUTO_INCREMENT,
    trip_id INT NOT NULL,
    stop_id INT NOT NULL,
    predicted_count INT NOT NULL,
    predicted_at DATETIME NOT NULL,
    PRIMARY KEY (forecast_id)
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
    PRIMARY KEY (review_id)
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
    PRIMARY KEY (log_id)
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

-- Add foreign keys:

-- Phân hệ 1: Quản lý Người dùng và Nhân sự

-- 2) PASSENGER (Hành khách)
ALTER TABLE PASSENGER
    ADD CONSTRAINT fk_passenger_user FOREIGN KEY (user_id) REFERENCES APP_USER(user_id);

-- Phân hệ 2: Phương tiện và Hạ tầng Đường bộ

-- 6) SEGMENT (Phân đoạn đường)
ALTER TABLE SEGMENT
    ADD CONSTRAINT fk_segment_road FOREIGN KEY (road_id) REFERENCES ROAD(road_id);

-- 7) STOP (Điểm dừng / Trạm xe buýt)
ALTER TABLE STOP
    ADD CONSTRAINT fk_stop_segment FOREIGN KEY (segment_id) REFERENCES SEGMENT(segment_id);

-- 9) ROUTE_STOP (Chi tiết lộ trình tuyến)
ALTER TABLE ROUTE_STOP
    ADD CONSTRAINT fk_routestop_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_routestop_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

-- Phân hệ 3: Lập lịch và Điều hành Chuyến xe

-- 10) SCHEDULE (Lịch trình cố định)
ALTER TABLE SCHEDULE
    ADD CONSTRAINT fk_schedule_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_schedule_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_schedule_driver FOREIGN KEY (driver_id) REFERENCES DRIVER(driver_id);

-- 11) TRIP (Chuyến xe thực tế)
ALTER TABLE TRIP
    ADD CONSTRAINT fk_trip_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_trip_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_trip_driver FOREIGN KEY (driver_id) REFERENCES DRIVER(driver_id);

-- Phân hệ 4: Bán vé và Kiểm soát Soát vé

-- 12) TICKET (Vé xe)
ALTER TABLE TICKET
    ADD CONSTRAINT fk_ticket_passenger FOREIGN KEY (passenger_id) REFERENCES PASSENGER(passenger_id),
    ADD CONSTRAINT fk_ticket_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_ticket_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id);

-- 13) TICKET_SCAN (Lịch sử quẹt vé)
ALTER TABLE TICKET_SCAN
    ADD CONSTRAINT fk_scan_ticket FOREIGN KEY (ticket_id) REFERENCES TICKET(ticket_id),
    ADD CONSTRAINT fk_scan_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_scan_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id);

-- Phân hệ 5: Giám sát Thời gian thực và Dự đoán Độ đông

-- 14) GPS_LOG (Lịch sử định vị GPS)
ALTER TABLE GPS_LOG
    ADD CONSTRAINT fk_gps_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_gps_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id);

-- 15) BUS_STATE (Trạng thái tức thời của xe buýt)
ALTER TABLE BUS_STATE
    ADD CONSTRAINT fk_state_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id),
    ADD CONSTRAINT fk_state_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_state_segment FOREIGN KEY (segment_id) REFERENCES SEGMENT(segment_id),
    ADD CONSTRAINT fk_state_next_stop FOREIGN KEY (next_stop_id) REFERENCES STOP(stop_id);

-- 16) TRAFFIC_STATUS (Tình trạng giao thông thời gian thực)
ALTER TABLE TRAFFIC_STATUS
    ADD CONSTRAINT fk_traffic_segment FOREIGN KEY (segment_id) REFERENCES SEGMENT(segment_id);

-- 17) PASSENGER_LOG (Nhật ký đếm khách lên/xuống tại trạm)
ALTER TABLE PASSENGER_LOG
    ADD CONSTRAINT fk_paxlog_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_paxlog_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

-- 18) CROWD_FORECAST (Dự đoán độ đông chuyến xe)
ALTER TABLE CROWD_FORECAST
    ADD CONSTRAINT fk_forecast_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_forecast_stop FOREIGN KEY (stop_id) REFERENCES STOP(stop_id);

-- Phân hệ 6: Phản hồi, Bảo dưỡng và Sự cố

-- 19) REVIEW (Đánh giá chuyến đi)
ALTER TABLE REVIEW
    ADD CONSTRAINT fk_review_user FOREIGN KEY (user_id) REFERENCES APP_USER(user_id),
    ADD CONSTRAINT fk_review_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id);

-- 20) MAINTENANCE (Nhật ký bảo dưỡng)
ALTER TABLE MAINTENANCE
    ADD CONSTRAINT fk_maint_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id);

-- 21) INCIDENT (Sự cố vận hành)
ALTER TABLE INCIDENT
    ADD CONSTRAINT fk_incident_route FOREIGN KEY (route_id) REFERENCES ROUTE(route_id),
    ADD CONSTRAINT fk_incident_trip FOREIGN KEY (trip_id) REFERENCES TRIP(trip_id),
    ADD CONSTRAINT fk_incident_bus FOREIGN KEY (bus_id) REFERENCES BUS(bus_id);
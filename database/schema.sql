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

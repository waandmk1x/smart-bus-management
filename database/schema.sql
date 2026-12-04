-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: Dec 04, 2026 at 08:59 AM
-- Server version: 10.4.32-MariaDB
-- PHP Version: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `smart_bus_db`
--
CREATE DATABASE IF NOT EXISTS `smart_bus_db` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
USE `smart_bus_db`;

-- --------------------------------------------------------

--
-- Table structure for table `app_user`
--

CREATE TABLE `app_user` (
  `user_id` int(11) NOT NULL,
  `username` varchar(50) DEFAULT NULL,
  `password_hash` varchar(255) DEFAULT NULL,
  `full_name` varchar(100) DEFAULT NULL,
  `role` varchar(20) DEFAULT NULL,
  `is_active` int(11) DEFAULT NULL,
  `created_at` datetime DEFAULT NULL,
  `last_login_at` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `bus`
--

CREATE TABLE `bus` (
  `bus_id` int(11) NOT NULL,
  `license_plate` varchar(20) DEFAULT NULL,
  `bus_type` varchar(50) DEFAULT NULL,
  `seating_capacity` int(11) DEFAULT NULL,
  `standing_capacity` int(11) DEFAULT NULL,
  `manufacturer` varchar(100) DEFAULT NULL,
  `manufacture_year` int(11) DEFAULT NULL,
  `fuel_type` varchar(30) DEFAULT NULL,
  `registration_expiry_date` date DEFAULT NULL,
  `operational_status` varchar(30) DEFAULT NULL,
  `validator_device_id` varchar(50) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `bus_live_location`
--

CREATE TABLE `bus_live_location` (
  `gps_id` bigint(20) UNSIGNED NOT NULL,
  `bus_id` int(11) DEFAULT NULL,
  `trip_id` int(11) DEFAULT NULL,
  `recorded_at` datetime DEFAULT NULL,
  `latitude` float DEFAULT NULL,
  `longitude` float DEFAULT NULL,
  `speed_kmh` float DEFAULT NULL,
  `heading` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `bus_stop`
--

CREATE TABLE `bus_stop` (
  `stop_id` int(11) NOT NULL,
  `stop_name` varchar(100) DEFAULT NULL,
  `address` varchar(255) DEFAULT NULL,
  `latitude` decimal(10,7) DEFAULT NULL,
  `longitude` decimal(10,7) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `driver`
--

CREATE TABLE `driver` (
  `driver_id` int(11) NOT NULL,
  `full_name` varchar(100) DEFAULT NULL,
  `phone_number` varchar(15) DEFAULT NULL,
  `driving_license_number` varchar(30) DEFAULT NULL,
  `driving_license_expiry_date` date DEFAULT NULL,
  `status` enum('active','inactive') NOT NULL DEFAULT 'active'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `gps_record`
--

CREATE TABLE `gps_record` (
  `gps_id` bigint(20) UNSIGNED NOT NULL,
  `bus_id` int(11) NOT NULL,
  `trip_id` int(11) DEFAULT NULL,
  `recorded_at` datetime NOT NULL DEFAULT current_timestamp(),
  `latitude` decimal(9,6) NOT NULL,
  `longitude` decimal(9,6) NOT NULL,
  `speed_kmh` decimal(5,1) DEFAULT NULL,
  `heading` smallint(6) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `maintenance_log`
--

CREATE TABLE `maintenance_log` (
  `log_id` int(11) NOT NULL,
  `bus_id` int(11) DEFAULT NULL,
  `inspection_date` date DEFAULT NULL,
  `reported_issue` text DEFAULT NULL,
  `maintenance_type` varchar(30) DEFAULT NULL,
  `resolution_status` varchar(30) DEFAULT NULL,
  `cost` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `operational_incident`
--

CREATE TABLE `operational_incident` (
  `incident_id` int(11) NOT NULL,
  `route_id` int(11) DEFAULT NULL,
  `trip_id` int(11) DEFAULT NULL,
  `bus_id` int(11) DEFAULT NULL,
  `occurred_at` datetime DEFAULT NULL,
  `location_description` varchar(255) DEFAULT NULL,
  `incident_type` varchar(30) DEFAULT NULL,
  `severity_level` varchar(20) DEFAULT NULL,
  `status` varchar(20) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `passenger`
--

CREATE TABLE `passenger` (
  `passenger_id` int(11) NOT NULL,
  `full_name` varchar(100) DEFAULT NULL,
  `phone_number` varchar(15) DEFAULT NULL,
  `email_address` varchar(100) DEFAULT NULL,
  `passenger_type` varchar(30) DEFAULT NULL,
  `created_at` datetime DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `review`
--

CREATE TABLE `review` (
  `review_id` int(11) NOT NULL,
  `passenger_id` int(11) DEFAULT NULL,
  `trip_id` int(11) DEFAULT NULL,
  `rating` int(11) DEFAULT NULL,
  `comments` text DEFAULT NULL,
  `submission_date` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `ridership_stats`
--

CREATE TABLE `ridership_stats` (
  `window_start` datetime NOT NULL,
  `route_id` int(11) NOT NULL,
  `stop_id` int(11) NOT NULL,
  `boardings` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `road_segment`
--

CREATE TABLE `road_segment` (
  `segment_id` int(11) NOT NULL,
  `edge_id` varchar(64) DEFAULT NULL,
  `street_name` varchar(150) DEFAULT NULL,
  `road_type` varchar(40) DEFAULT NULL,
  `length_m` float DEFAULT NULL,
  `lanes` int(11) DEFAULT NULL,
  `free_flow_kmh` float DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `route`
--

CREATE TABLE `route` (
  `route_id` int(11) NOT NULL,
  `route_name` varchar(100) DEFAULT NULL,
  `starting_point` varchar(150) DEFAULT NULL,
  `ending_point` varchar(150) DEFAULT NULL,
  `distance_km` decimal(8,2) DEFAULT NULL,
  `status` enum('active','inactive') NOT NULL DEFAULT 'active'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `route_stop`
--

CREATE TABLE `route_stop` (
  `route_id` int(11) NOT NULL,
  `direction` enum('outbound','inbound') NOT NULL DEFAULT 'outbound',
  `stop_id` int(11) NOT NULL,
  `stop_order` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `schedule`
--

CREATE TABLE `schedule` (
  `schedule_id` int(11) NOT NULL,
  `route_id` int(11) DEFAULT NULL,
  `direction` varchar(20) DEFAULT NULL,
  `departure_time` time DEFAULT NULL,
  `arrival_time` time DEFAULT NULL,
  `days_of_week` varchar(50) DEFAULT NULL,
  `bus_id` int(11) DEFAULT NULL,
  `driver_id` int(11) DEFAULT NULL,
  `is_active` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `ticket`
--

CREATE TABLE `ticket` (
  `ticket_id` int(11) NOT NULL,
  `ticket_code` varchar(32) DEFAULT NULL,
  `passenger_id` int(11) DEFAULT NULL,
  `ticket_type` varchar(20) DEFAULT NULL,
  `trip_id` int(11) DEFAULT NULL,
  `route_id` int(11) DEFAULT NULL,
  `seat_number` varchar(5) DEFAULT NULL,
  `original_price` int(11) DEFAULT NULL,
  `discount_rate` float DEFAULT NULL,
  `final_price` int(11) DEFAULT NULL,
  `valid_from` datetime DEFAULT NULL,
  `valid_to` datetime DEFAULT NULL,
  `max_rides` int(11) DEFAULT NULL,
  `rides_used` int(11) DEFAULT NULL,
  `status` varchar(20) DEFAULT NULL,
  `payment_method` varchar(30) DEFAULT NULL,
  `paid_at` datetime DEFAULT NULL,
  `created_at` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `ticket_scan_record`
--

CREATE TABLE `ticket_scan_record` (
  `scan_id` int(11) NOT NULL,
  `ticket_id` int(11) DEFAULT NULL,
  `scanned_code` varchar(32) DEFAULT NULL,
  `bus_id` int(11) DEFAULT NULL,
  `trip_id` int(11) DEFAULT NULL,
  `scanned_at` datetime DEFAULT NULL,
  `result` varchar(30) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `traffic_segment_live`
--

CREATE TABLE `traffic_segment_live` (
  `segment_id` int(11) NOT NULL,
  `window_start` datetime NOT NULL,
  `vehicles` float DEFAULT NULL,
  `density_per_km_lane` float DEFAULT NULL,
  `avg_speed_kmh` float DEFAULT NULL,
  `los` varchar(5) DEFAULT NULL,
  `last_event_at` datetime DEFAULT NULL,
  `updated_at` datetime DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `traffic_segment_stats`
--

CREATE TABLE `traffic_segment_stats` (
  `segment_id` int(11) NOT NULL,
  `window_start` datetime NOT NULL,
  `vehicles` float DEFAULT NULL,
  `avg_speed_kmh` float DEFAULT NULL,
  `density_per_km_lane` float DEFAULT NULL,
  `los` varchar(5) DEFAULT NULL,
  `veh_moto` int(11) DEFAULT NULL,
  `veh_car` int(11) DEFAULT NULL,
  `veh_truck` int(11) DEFAULT NULL,
  `veh_bus` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `trip`
--

CREATE TABLE `trip` (
  `trip_id` int(11) NOT NULL,
  `route_id` int(11) DEFAULT NULL,
  `bus_id` int(11) DEFAULT NULL,
  `driver_id` int(11) DEFAULT NULL,
  `scheduled_departure_time` datetime DEFAULT NULL,
  `scheduled_arrival_time` datetime DEFAULT NULL,
  `actual_departure_time` datetime DEFAULT NULL,
  `actual_arrival_time` datetime DEFAULT NULL,
  `delay_minutes` int(11) DEFAULT NULL,
  `trip_status` varchar(30) DEFAULT NULL,
  `running_bus_id` int(11) DEFAULT NULL,
  `running_driver_id` int(11) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Indexes for dumped tables
--

--
-- Indexes for table `app_user`
--
ALTER TABLE `app_user`
  ADD PRIMARY KEY (`user_id`);

--
-- Indexes for table `bus`
--
ALTER TABLE `bus`
  ADD PRIMARY KEY (`bus_id`);

--
-- Indexes for table `bus_live_location`
--
ALTER TABLE `bus_live_location`
  ADD PRIMARY KEY (`gps_id`),
  ADD KEY `bus_id` (`bus_id`),
  ADD KEY `trip_id` (`trip_id`);

--
-- Indexes for table `bus_stop`
--
ALTER TABLE `bus_stop`
  ADD PRIMARY KEY (`stop_id`);

--
-- Indexes for table `driver`
--
ALTER TABLE `driver`
  ADD PRIMARY KEY (`driver_id`);

--
-- Indexes for table `gps_record`
--
ALTER TABLE `gps_record`
  ADD PRIMARY KEY (`bus_id`,`recorded_at`),
  ADD UNIQUE KEY `gps_id` (`gps_id`),
  ADD KEY `trip_id` (`trip_id`);

--
-- Indexes for table `maintenance_log`
--
ALTER TABLE `maintenance_log`
  ADD PRIMARY KEY (`log_id`),
  ADD KEY `bus_id` (`bus_id`);

--
-- Indexes for table `operational_incident`
--
ALTER TABLE `operational_incident`
  ADD PRIMARY KEY (`incident_id`),
  ADD KEY `route_id` (`route_id`),
  ADD KEY `trip_id` (`trip_id`),
  ADD KEY `bus_id` (`bus_id`);

--
-- Indexes for table `passenger`
--
ALTER TABLE `passenger`
  ADD PRIMARY KEY (`passenger_id`);

--
-- Indexes for table `review`
--
ALTER TABLE `review`
  ADD PRIMARY KEY (`review_id`),
  ADD KEY `passenger_id` (`passenger_id`),
  ADD KEY `trip_id` (`trip_id`);

--
-- Indexes for table `ridership_stats`
--
ALTER TABLE `ridership_stats`
  ADD PRIMARY KEY (`window_start`,`route_id`,`stop_id`),
  ADD KEY `route_id` (`route_id`),
  ADD KEY `stop_id` (`stop_id`);

--
-- Indexes for table `road_segment`
--
ALTER TABLE `road_segment`
  ADD PRIMARY KEY (`segment_id`);

--
-- Indexes for table `route`
--
ALTER TABLE `route`
  ADD PRIMARY KEY (`route_id`);

--
-- Indexes for table `route_stop`
--
ALTER TABLE `route_stop`
  ADD PRIMARY KEY (`route_id`,`direction`,`stop_id`),
  ADD KEY `stop_id` (`stop_id`);

--
-- Indexes for table `schedule`
--
ALTER TABLE `schedule`
  ADD PRIMARY KEY (`schedule_id`),
  ADD KEY `route_id` (`route_id`),
  ADD KEY `bus_id` (`bus_id`),
  ADD KEY `driver_id` (`driver_id`);

--
-- Indexes for table `ticket`
--
ALTER TABLE `ticket`
  ADD PRIMARY KEY (`ticket_id`),
  ADD KEY `passenger_id` (`passenger_id`),
  ADD KEY `trip_id` (`trip_id`),
  ADD KEY `route_id` (`route_id`);

--
-- Indexes for table `ticket_scan_record`
--
ALTER TABLE `ticket_scan_record`
  ADD PRIMARY KEY (`scan_id`),
  ADD KEY `ticket_id` (`ticket_id`),
  ADD KEY `bus_id` (`bus_id`),
  ADD KEY `trip_id` (`trip_id`);

--
-- Indexes for table `traffic_segment_live`
--
ALTER TABLE `traffic_segment_live`
  ADD PRIMARY KEY (`segment_id`,`window_start`);

--
-- Indexes for table `traffic_segment_stats`
--
ALTER TABLE `traffic_segment_stats`
  ADD PRIMARY KEY (`segment_id`,`window_start`);

--
-- Indexes for table `trip`
--
ALTER TABLE `trip`
  ADD PRIMARY KEY (`trip_id`),
  ADD KEY `route_id` (`route_id`),
  ADD KEY `bus_id` (`bus_id`),
  ADD KEY `driver_id` (`driver_id`);

--
-- AUTO_INCREMENT for dumped tables
--

--
-- AUTO_INCREMENT for table `app_user`
--
ALTER TABLE `app_user`
  MODIFY `user_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `bus`
--
ALTER TABLE `bus`
  MODIFY `bus_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `bus_stop`
--
ALTER TABLE `bus_stop`
  MODIFY `stop_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `driver`
--
ALTER TABLE `driver`
  MODIFY `driver_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `gps_record`
--
ALTER TABLE `gps_record`
  MODIFY `gps_id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `maintenance_log`
--
ALTER TABLE `maintenance_log`
  MODIFY `log_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `operational_incident`
--
ALTER TABLE `operational_incident`
  MODIFY `incident_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `passenger`
--
ALTER TABLE `passenger`
  MODIFY `passenger_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `review`
--
ALTER TABLE `review`
  MODIFY `review_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `road_segment`
--
ALTER TABLE `road_segment`
  MODIFY `segment_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `route`
--
ALTER TABLE `route`
  MODIFY `route_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `schedule`
--
ALTER TABLE `schedule`
  MODIFY `schedule_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `ticket`
--
ALTER TABLE `ticket`
  MODIFY `ticket_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `ticket_scan_record`
--
ALTER TABLE `ticket_scan_record`
  MODIFY `scan_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `trip`
--
ALTER TABLE `trip`
  MODIFY `trip_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `bus_live_location`
--
ALTER TABLE `bus_live_location`
  ADD CONSTRAINT `bus_live_location_ibfk_1` FOREIGN KEY (`gps_id`) REFERENCES `gps_record` (`gps_id`),
  ADD CONSTRAINT `bus_live_location_ibfk_2` FOREIGN KEY (`bus_id`) REFERENCES `bus` (`bus_id`),
  ADD CONSTRAINT `bus_live_location_ibfk_3` FOREIGN KEY (`trip_id`) REFERENCES `trip` (`trip_id`);

--
-- Constraints for table `gps_record`
--
ALTER TABLE `gps_record`
  ADD CONSTRAINT `gps_record_ibfk_1` FOREIGN KEY (`bus_id`) REFERENCES `bus` (`bus_id`),
  ADD CONSTRAINT `gps_record_ibfk_2` FOREIGN KEY (`trip_id`) REFERENCES `trip` (`trip_id`);

--
-- Constraints for table `maintenance_log`
--
ALTER TABLE `maintenance_log`
  ADD CONSTRAINT `maintenance_log_ibfk_1` FOREIGN KEY (`bus_id`) REFERENCES `bus` (`bus_id`);

--
-- Constraints for table `operational_incident`
--
ALTER TABLE `operational_incident`
  ADD CONSTRAINT `operational_incident_ibfk_1` FOREIGN KEY (`route_id`) REFERENCES `route` (`route_id`),
  ADD CONSTRAINT `operational_incident_ibfk_2` FOREIGN KEY (`trip_id`) REFERENCES `trip` (`trip_id`),
  ADD CONSTRAINT `operational_incident_ibfk_3` FOREIGN KEY (`bus_id`) REFERENCES `bus` (`bus_id`);

--
-- Constraints for table `review`
--
ALTER TABLE `review`
  ADD CONSTRAINT `review_ibfk_1` FOREIGN KEY (`passenger_id`) REFERENCES `passenger` (`passenger_id`),
  ADD CONSTRAINT `review_ibfk_2` FOREIGN KEY (`trip_id`) REFERENCES `trip` (`trip_id`);

--
-- Constraints for table `ridership_stats`
--
ALTER TABLE `ridership_stats`
  ADD CONSTRAINT `ridership_stats_ibfk_1` FOREIGN KEY (`route_id`) REFERENCES `route` (`route_id`),
  ADD CONSTRAINT `ridership_stats_ibfk_2` FOREIGN KEY (`stop_id`) REFERENCES `bus_stop` (`stop_id`);

--
-- Constraints for table `route_stop`
--
ALTER TABLE `route_stop`
  ADD CONSTRAINT `route_stop_ibfk_1` FOREIGN KEY (`route_id`) REFERENCES `route` (`route_id`),
  ADD CONSTRAINT `route_stop_ibfk_2` FOREIGN KEY (`stop_id`) REFERENCES `bus_stop` (`stop_id`);

--
-- Constraints for table `schedule`
--
ALTER TABLE `schedule`
  ADD CONSTRAINT `schedule_ibfk_1` FOREIGN KEY (`route_id`) REFERENCES `route` (`route_id`),
  ADD CONSTRAINT `schedule_ibfk_2` FOREIGN KEY (`bus_id`) REFERENCES `bus` (`bus_id`),
  ADD CONSTRAINT `schedule_ibfk_3` FOREIGN KEY (`driver_id`) REFERENCES `driver` (`driver_id`);

--
-- Constraints for table `ticket`
--
ALTER TABLE `ticket`
  ADD CONSTRAINT `ticket_ibfk_1` FOREIGN KEY (`passenger_id`) REFERENCES `passenger` (`passenger_id`),
  ADD CONSTRAINT `ticket_ibfk_2` FOREIGN KEY (`trip_id`) REFERENCES `trip` (`trip_id`),
  ADD CONSTRAINT `ticket_ibfk_3` FOREIGN KEY (`route_id`) REFERENCES `route` (`route_id`);

--
-- Constraints for table `ticket_scan_record`
--
ALTER TABLE `ticket_scan_record`
  ADD CONSTRAINT `ticket_scan_record_ibfk_1` FOREIGN KEY (`ticket_id`) REFERENCES `ticket` (`ticket_id`),
  ADD CONSTRAINT `ticket_scan_record_ibfk_2` FOREIGN KEY (`bus_id`) REFERENCES `bus` (`bus_id`),
  ADD CONSTRAINT `ticket_scan_record_ibfk_3` FOREIGN KEY (`trip_id`) REFERENCES `trip` (`trip_id`);

--
-- Constraints for table `traffic_segment_live`
--
ALTER TABLE `traffic_segment_live`
  ADD CONSTRAINT `traffic_segment_live_ibfk_1` FOREIGN KEY (`segment_id`) REFERENCES `road_segment` (`segment_id`);

--
-- Constraints for table `traffic_segment_stats`
--
ALTER TABLE `traffic_segment_stats`
  ADD CONSTRAINT `traffic_segment_stats_ibfk_1` FOREIGN KEY (`segment_id`) REFERENCES `road_segment` (`segment_id`);

--
-- Constraints for table `trip`
--
ALTER TABLE `trip`
  ADD CONSTRAINT `trip_ibfk_1` FOREIGN KEY (`route_id`) REFERENCES `route` (`route_id`),
  ADD CONSTRAINT `trip_ibfk_2` FOREIGN KEY (`bus_id`) REFERENCES `bus` (`bus_id`),
  ADD CONSTRAINT `trip_ibfk_3` FOREIGN KEY (`driver_id`) REFERENCES `driver` (`driver_id`);
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;

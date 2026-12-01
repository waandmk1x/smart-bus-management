#!/bin/bash
# Chạy 1 lần khi volume DB còn trống (docker-entrypoint-initdb.d), SAU 01-schema.sql.
# Dùng .sh thay vì .sql để đọc mật khẩu từ biến môi trường (.env), không ghi cứng vào file.
#   sim_writer : simulator + Spark (đọc/ghi dữ liệu, gọi thủ tục sp_scan_ticket)
#   dash_reader: dashboard (chỉ SELECT)
set -euo pipefail

docker_process_sql --database=mysql <<SQL
CREATE USER IF NOT EXISTS 'sim_writer'@'%' IDENTIFIED BY '${SIM_WRITER_PASSWORD}';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON \`${MARIADB_DATABASE}\`.* TO 'sim_writer'@'%';
CREATE USER IF NOT EXISTS 'dash_reader'@'%' IDENTIFIED BY '${DASH_READER_PASSWORD}';
GRANT SELECT ON \`${MARIADB_DATABASE}\`.* TO 'dash_reader'@'%';
FLUSH PRIVILEGES;
SQL

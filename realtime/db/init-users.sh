#!/bin/bash
# Chạy 1 lần khi volume DB còn trống (docker-entrypoint-initdb.d), SAU 01-schema.sql.
# Dùng .sh thay vì .sql để đọc mật khẩu từ biến môi trường (.env), không ghi cứng vào file.
#   sim_writer : simulator + Spark (đọc/ghi dữ liệu, gọi các thủ tục sp_*)
#   dash_reader: dashboard (SELECT đúng 10 bảng dashboard đọc + gọi 2 hàm tính toán; không ghi được gì,
#                không đọc được APP_USER.password_hash, PASSENGER, mã vé TICKET...)
# KHÔNG dùng `set -u`: entrypoint của image `source` file này, set -u sẽ rò sang entrypoint và làm nó chết
# ("$1: unbound variable") ngay sau file này. Thay bằng kiểm tra mật khẩu tường minh.
set -eo pipefail
: "${SIM_WRITER_PASSWORD:?chưa đặt SIM_WRITER_PASSWORD}" "${DASH_READER_PASSWORD:?chưa đặt DASH_READER_PASSWORD}"
DASH_GRANTS=$(for t in SEGMENT ROAD TRAFFIC_STATUS BUS_STATE BUS TRIP ROUTE STOP CROWD_FORECAST TICKET_SCAN; do
  echo "GRANT SELECT ON \`${MARIADB_DATABASE}\`.$t TO 'dash_reader'@'%';"; done)
# app_admin (tùy chọn, khi có APP_DB_PASSWORD): app quản lý backend/, ghi đúng 9 bảng nghiệp vụ + đọc/tạo tài khoản APP_USER,
# đọc TICKET_SCAN, ROUTE_STOP (thứ tự trạm) và gọi sp_validate_and_scan_ticket (máy quẹt vé trên web; thủ tục SQL SECURITY DEFINER tự ghi các bảng còn lại)
APP_SQL=""
if [ -n "${APP_DB_PASSWORD:-}" ]; then
  APP_SQL="CREATE USER IF NOT EXISTS 'app_admin'@'%' IDENTIFIED BY '${APP_DB_PASSWORD}';
GRANT SELECT, INSERT, UPDATE ON \`${MARIADB_DATABASE}\`.APP_USER TO 'app_admin'@'%';
GRANT SELECT ON \`${MARIADB_DATABASE}\`.TICKET_SCAN TO 'app_admin'@'%';
GRANT SELECT ON \`${MARIADB_DATABASE}\`.ROUTE_STOP TO 'app_admin'@'%';
GRANT EXECUTE ON PROCEDURE \`${MARIADB_DATABASE}\`.sp_validate_and_scan_ticket TO 'app_admin'@'%';"
  for t in BUS ROUTE STOP DRIVER SCHEDULE TRIP TICKET GPS_LOG REVIEW; do
    APP_SQL="${APP_SQL}
GRANT SELECT, INSERT, UPDATE, DELETE ON \`${MARIADB_DATABASE}\`.$t TO 'app_admin'@'%';"
  done
fi

docker_process_sql --database=mysql <<SQL
CREATE USER IF NOT EXISTS 'sim_writer'@'%' IDENTIFIED BY '${SIM_WRITER_PASSWORD}';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON \`${MARIADB_DATABASE}\`.* TO 'sim_writer'@'%';
CREATE USER IF NOT EXISTS 'dash_reader'@'%' IDENTIFIED BY '${DASH_READER_PASSWORD}';
${DASH_GRANTS}
GRANT EXECUTE ON FUNCTION \`${MARIADB_DATABASE}\`.fn_get_crowd_level TO 'dash_reader'@'%';
GRANT EXECUTE ON FUNCTION \`${MARIADB_DATABASE}\`.fn_calc_final_ticket_price TO 'dash_reader'@'%';
${APP_SQL}
FLUSH PRIVILEGES;
SQL

// 10 tab của frontend ánh xạ sang bảng trong schema 20 bảng (database/schema.sql).
// cols: chuỗi "tên" hoặc "tênApi:cột" (khi frontend dùng tên khác cột DB, ví dụ latitude:lat).
//       Chỉ các cột liệt kê ở đây mới đọc/ghi được qua API; tên cột không bao giờ lấy từ request.
// read / create / write / remove: vai trò được xem / thêm / sửa / xóa.
// owner: cột người tạo; hành khách thêm bản ghi thì cột này luôn là chính tài khoản đó.
// defaults: giá trị sinh ở server khi thêm mà form không gửi.
// limit: số dòng mới nhất trả về (TRIP, GPS_LOG, TICKET_SCAN tăng liên tục do mô phỏng realtime).
const crypto = require("crypto");

const STAFF = ["admin", "moderator"];
const ALL = [...STAFF, "passenger"];

function parseCols(spec) {
  return Object.fromEntries(spec.trim().split(/\s+/).map((s) => {
    const [api, col = api] = s.split(":");
    return [api, col];
  }));
}

const resource = (table, pk, cols, extra = {}) => ({
  table, pk, cols: parseCols(cols), read: ALL, create: STAFF, write: STAFF, remove: ["admin"], limit: 500, ...extra,
});

// Giờ Hà Nội dạng "YYYY-MM-DD HH:MM:SS" (khớp --default-time-zone=+07:00 của DB)
const nowHanoi = () => new Date().toLocaleString("sv-SE", { timeZone: "Asia/Ho_Chi_Minh" });

module.exports = {
  buses: resource("BUS", "bus_id",
    "license_plate bus_type seating_capacity standing_capacity manufacturer manufacture_year fuel_type status"),
  routes: resource("ROUTE", "route_id", "route_name start_point end_point distance_km status"),
  stops: resource("STOP", "stop_id", "stop_name address latitude:lat longitude:lng"),
  drivers: resource("DRIVER", "driver_id", "full_name phone license_number license_expiry status", { read: STAFF }),
  schedules: resource("SCHEDULE", "schedule_id",
    "route_id direction departure_time arrival_time days_of_week bus_id driver_id is_active"),
  trips: resource("TRIP", "trip_id",
    "route_id bus_id driver_id sched_dep_time sched_arr_time actual_dep_time actual_arr_time status"),
  tickets: resource("TICKET", "ticket_id",
    `ticket_code passenger_id ticket_type route_id seat_number price:original_price discount_rate
     valid_from valid_to max_rides rides_used status payment_method paid_at`,
    { read: STAFF, defaults: { ticket_code: () => "VE-" + crypto.randomBytes(5).toString("hex").toUpperCase() } }),
  gps: resource("GPS_LOG", "gps_id", "bus_id trip_id recorded_at latitude:lat longitude:lng speed:speed_kmh heading",
    { limit: 200, defaults: { recorded_at: nowHanoi } }),
  // Lượt quẹt vé chỉ sinh qua thủ tục sp_validate_and_scan_ticket (POST /api/scans trong crud-router.js), không sửa/xóa tay
  scans: resource("TICKET_SCAN", "scan_id", "ticket_id scanned_code bus_id trip_id stop_id scan_type scanned_at result",
    { read: STAFF, write: [], remove: [] }),
  reviews: resource("REVIEW", "review_id", "user_id trip_id rating comments submitted_at", { create: ALL, owner: "user_id" }),
};

// API cho app quản lý (frontend/): đăng nhập + CRUD 10 tab trên schema 20 bảng + máy quẹt vé (POST /api/scans).
// Phục vụ luôn frontend cùng origin với API để cookie phiên hoạt động (không cần CORS).
// Chạy: cp .env.example .env (điền DB + SESSION_SECRET) -> npm install -> npm start -> mở http://localhost:8888
require("dotenv").config();
const path = require("path");
const express = require("express");
const db = require("./db");
const auth = require("./auth");
const crudRouter = require("./crud-router");

const app = express();
app.disable("x-powered-by");
app.use((req, res, next) => {
  res.set({ "X-Content-Type-Options": "nosniff", "X-Frame-Options": "DENY", "Referrer-Policy": "strict-origin-when-cross-origin" });
  next();
});
app.use(express.json({ limit: "20kb" }));

app.post("/api/login", auth.login);
app.post("/api/logout", auth.logout);
app.use("/api", (req, res, next) => {
  res.set("Cache-Control", "no-store");
  next();
});
app.use("/api", auth.requireLogin);

// Thẻ số liệu đầu trang. COUNT(*) trên GPS_LOG (hàng triệu dòng) tốn, nên giữ kết quả 30 s cho mọi người dùng.
let stats = { at: 0, data: null };
app.get("/api/stats", auth.wrap(async (req, res) => {
  if (Date.now() - stats.at > 30000) {
    const [[s]] = await db.query(`SELECT (SELECT COUNT(*) FROM BUS) AS buses, (SELECT COUNT(*) FROM ROUTE) AS routes,
      (SELECT COUNT(*) FROM GPS_LOG) AS gps, (SELECT COUNT(*) FROM TICKET) AS tickets`);
    stats = { at: Date.now(), data: s };
  }
  res.json({ success: true, data: stats.data });
}));

app.use("/api", crudRouter);
app.use("/api", (req, res) => res.status(404).json({ success: false, message: "Không có API này." }));

app.use(express.static(path.join(__dirname, process.env.FRONTEND_DIR || "../frontend"), { index: "login.html" }));

// Lỗi ràng buộc từ DB -> 400/409 kèm thông báo gốc của DB (nêu rõ cột nào sai); lỗi khác -> 500.
// Tra theo số errno: từ 3000 trở lên MariaDB và MySQL đánh số khác nhau, tên err.code của mysql2 theo
// bảng MySQL nên sai với MariaDB (4025 = CHECK của MariaDB, mysql2 lại gọi là ER_INNODB_AUTOEXTEND_...).
const DB_ERRORS = {
  1062: [409, "Giá trị bị trùng với bản ghi đã có"],
  1452: [400, "ID tham chiếu không tồn tại"],
  1451: [409, "Bản ghi đang được bảng khác dùng, không xóa được"],
  1048: [400, "Thiếu trường bắt buộc"],
  1364: [400, "Thiếu trường bắt buộc"],
  4025: [400, "Giá trị vi phạm ràng buộc"],   // CHECK trên MariaDB
  3819: [400, "Giá trị vi phạm ràng buộc"],   // CHECK trên MySQL 8
  1292: [400, "Giá trị sai kiểu"],
  1366: [400, "Giá trị sai kiểu"],
  1265: [400, "Giá trị không hợp lệ"],
  1406: [400, "Giá trị quá dài"],
  1264: [400, "Giá trị vượt giới hạn"],
  1644: [400, "Dữ liệu không hợp lệ"],   // SIGNAL trong thủ tục
};

// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  if (err.type === "entity.parse.failed" || err.type === "entity.too.large") {
    return res.status(400).json({ success: false, message: "Dữ liệu gửi lên không hợp lệ." });
  }
  const known = err.sqlMessage && DB_ERRORS[err.errno];
  if (known) {
    // Nhân viên thấy thông báo gốc của DB (nêu cột sai); hành khách chỉ thấy câu chung, không lộ tên bảng/ràng buộc
    const detail = req.user && req.user.role !== "passenger" ? `: ${err.sqlMessage}` : ".";
    return res.status(known[0]).json({ success: false, message: known[1] + detail });
  }
  console.error(err);
  res.status(500).json({ success: false, message: "Lỗi máy chủ." });
});

if (require.main === module) {
  if ((process.env.SESSION_SECRET || "").length < 32) {
    console.error("Cần SESSION_SECRET dài ít nhất 32 ký tự (xem .env.example).");
    process.exit(1);
  }
  const port = Number(process.env.PORT || 8888);
  app.listen(port, () => console.log(`App quản lý chạy tại http://localhost:${port}`));
}

module.exports = app;

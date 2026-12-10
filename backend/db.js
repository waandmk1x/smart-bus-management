// Pool kết nối MariaDB/MySQL dùng chung cho cả app.
// dateStrings: DATETIME/DATE/TIME trả về đúng chuỗi trong DB (không bị đổi sang UTC khi ra JSON).
// decimalNumbers: DECIMAL (tọa độ, km) trả về số thay vì chuỗi.
const mysql = require("mysql2/promise");

module.exports = mysql.createPool({
  host: process.env.DB_HOST || "localhost",
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || "root",
  password: process.env.DB_PASSWORD || "",
  database: process.env.DB_NAME || "smart_bus_db",
  connectionLimit: 5,
  dateStrings: true,
  decimalNumbers: true,
});

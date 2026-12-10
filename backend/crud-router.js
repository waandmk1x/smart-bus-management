// CRUD chung cho 10 tab: GET/POST /api/:tab, PUT/DELETE /api/:tab/:id. Riêng POST /api/scans là máy quẹt vé (gọi thủ tục).
// Tên bảng/cột chỉ lấy từ resources.js; giá trị luôn đi qua tham số ? của mysql2.
// Ràng buộc dữ liệu (NOT NULL, CHECK, khóa ngoại, UNIQUE) để DB kiểm; server.js đổi mã lỗi DB thành 400/409.
const express = require("express");
const db = require("./db");
const RESOURCES = require("./resources");
const { wrap } = require("./auth");

const router = express.Router();
const fail = (res, status, message) => res.status(status).json({ success: false, message });

function allow(action) {
  return (req, res, next) => {
    const r = Object.hasOwn(RESOURCES, req.params.tab) ? RESOURCES[req.params.tab] : null;   // chặn __proto__, toString...
    if (!r) return fail(res, 404, "Không có mục này.");
    if (!r[action].includes(req.user.role)) return fail(res, 403, "Tài khoản không có quyền thao tác này.");
    req.resource = r;
    next();
  };
}

// Lấy các trường hợp lệ từ body, đổi tên API -> tên cột.
// Ô để trống: khi thêm thì bỏ qua (để DB dùng giá trị mặc định), khi sửa thì ghi NULL.
function pick(r, body, creating) {
  const out = {};
  for (const [api, col] of Object.entries(r.cols)) {
    if (!body || !Object.prototype.hasOwnProperty.call(body, api)) continue;
    const v = body[api];
    if (v !== null && typeof v === "object") return null;   // mảng/object: mysql2 sẽ dịch thành SQL lạ
    if (v === "" || v === null) {
      if (!creating) out[col] = null;
      continue;
    }
    out[col] = v;
  }
  return out;
}

router.get("/:tab", allow("read"), wrap(async (req, res) => {
  const r = req.resource;
  const cols = Object.entries(r.cols).map(([api, col]) => `\`${col}\` AS \`${api}\``).join(", ");
  // Lọc bằng nhau theo cột, vd ?bus_id=5; chỉ nhận tên cột trong resources.js và giá trị là chuỗi.
  const where = [], args = [];
  for (const [api, v] of Object.entries(req.query)) {
    if (!Object.hasOwn(r.cols, api)) continue;
    if (typeof v !== "string") return fail(res, 400, "Bộ lọc không hợp lệ.");
    where.push(`\`${r.cols[api]}\` = ?`);
    args.push(v);
  }
  const cond = where.length ? `WHERE ${where.join(" AND ")}` : "";
  const [rows] = await db.query(
    `SELECT \`${r.pk}\` AS id, ${cols} FROM \`${r.table}\` ${cond} ORDER BY \`${r.pk}\` DESC LIMIT ?`, [...args, r.limit]);
  res.json({ success: true, data: rows.reverse() });   // N dòng mới nhất, xếp tăng dần theo id
}));

// Máy quẹt vé trên web: sp_validate_and_scan_ticket kiểm tra vé, ghi TICKET_SCAN, cập nhật TICKET và BUS_STATE trong 1 transaction.
// Biến phiên @r/@f chỉ đọc được trên cùng kết nối nên mượn riêng 1 kết nối của pool.
const SCAN_TYPES = ["tap_in", "tap_out"];
const posInt = (v) => ["string", "number"].includes(typeof v) && /^[1-9]\d{0,8}$/.test(String(v));
router.post("/:tab(scans)", allow("create"), wrap(async (req, res) => {
  const { ticket_code: code, bus_id: bus, trip_id: trip, stop_id: stop, scan_type: type } = req.body || {};
  if (typeof code !== "string" || !code.trim() || code.length > 32) return fail(res, 400, "Mã vé không hợp lệ.");
  if (!SCAN_TYPES.includes(type)) return fail(res, 400, "Loại quẹt phải là tap_in hoặc tap_out.");
  if (![bus, trip, stop].every(posInt)) return fail(res, 400, "ID xe, chuyến, trạm phải là số nguyên dương.");
  const conn = await db.getConnection();
  try {
    await conn.query("CALL sp_validate_and_scan_ticket(?, ?, ?, ?, ?, NOW(), @r, @f)", [code.trim(), bus, trip, stop, type]);
    const [[out]] = await conn.query("SELECT @r AS result, @f AS fare");
    res.status(201).json({ success: true, result: out.result, fare: out.fare });
  } finally {
    conn.release();
  }
}));

router.post("/:tab", allow("create"), wrap(async (req, res) => {
  const r = req.resource, data = pick(r, req.body, true);
  if (!data) return fail(res, 400, "Dữ liệu gửi lên không hợp lệ.");
  if (r.owner && req.user.role === "passenger") data[r.cols[r.owner]] = req.user.id;
  for (const [col, make] of Object.entries(r.defaults || {})) if (!(col in data)) data[col] = make();
  if (!Object.keys(data).length) return fail(res, 400, "Chưa nhập dữ liệu.");
  const [out] = await db.query(`INSERT INTO \`${r.table}\` SET ?`, [data]);
  res.status(201).json({ success: true, id: out.insertId });
}));

router.put("/:tab/:id(\\d+)", allow("write"), wrap(async (req, res) => {
  const r = req.resource, data = pick(r, req.body, false);
  if (!data) return fail(res, 400, "Dữ liệu gửi lên không hợp lệ.");
  if (!Object.keys(data).length) return fail(res, 400, "Không có trường nào để cập nhật.");
  const [out] = await db.query(`UPDATE \`${r.table}\` SET ? WHERE \`${r.pk}\` = ?`, [data, req.params.id]);
  if (!out.affectedRows) return fail(res, 404, "Không tìm thấy bản ghi.");
  res.json({ success: true });
}));

router.delete("/:tab/:id(\\d+)", allow("remove"), wrap(async (req, res) => {
  const r = req.resource;
  const [out] = await db.query(`DELETE FROM \`${r.table}\` WHERE \`${r.pk}\` = ?`, [req.params.id]);
  if (!out.affectedRows) return fail(res, 404, "Không tìm thấy bản ghi.");
  res.json({ success: true });
}));

module.exports = router;

// Hạ tầng chung cho test tích hợp (CSDL thật, không mock): dựng server ở cổng ngẫu nhiên, tạo tài khoản thử,
// gọi API kèm cookie phiên. node --test chạy các file song song nên mỗi file dùng tài khoản có tiền tố riêng (t_, s_...).
const assert = require("node:assert/strict");
const crypto = require("node:crypto");

if (!/test/i.test(process.env.DB_NAME || "")) throw new Error("DB_NAME phải là DB thử (tên chứa 'test')");
process.env.SESSION_SECRET ||= crypto.randomBytes(32).toString("hex");
const app = require("../server");
const db = require("../db");
const { hashPassword } = require("../auth");

const PW = crypto.randomBytes(12).toString("hex");
const jar = {};
const uniq = () => crypto.randomBytes(3).toString("hex").toUpperCase();
const one = async (sql, args) => (await db.query(sql, args))[0][0];
let base, server, prefix;

async function call(method, path, body, who, rawBody) {
  const res = await fetch(base + path, {
    method,
    headers: { "Content-Type": "application/json", ...(jar[who] ? { Cookie: jar[who] } : {}) },
    body: rawBody ?? (body === undefined ? undefined : JSON.stringify(body)),
  });
  const text = await res.text();
  let json = null;
  try { json = JSON.parse(text); } catch {}
  return { status: res.status, json, text, cookie: res.headers.get("set-cookie") };
}

async function loginAs(who) {
  const r = await call("POST", "/api/login", { username: prefix + who, password: PW });
  assert.equal(r.status, 200, r.text);
  jar[who] = r.cookie.split(";")[0];
  return r.json.user;
}

// accounts: [[tên không kèm tiền tố, vai trò, is_active]]; tạo lại mật khẩu PW mỗi lần chạy
async function start(pfx, accounts) {
  prefix = pfx;
  for (const [name, role, active] of accounts) {
    await db.query(`INSERT INTO APP_USER (username, password_hash, full_name, role, is_active) VALUES (?, ?, ?, ?, ?)
      ON DUPLICATE KEY UPDATE password_hash = VALUES(password_hash), role = VALUES(role), is_active = VALUES(is_active)`,
      [pfx + name, hashPassword(PW), pfx + name, role, active]);
  }
  server = app.listen(0, "127.0.0.1");
  await new Promise((ok) => server.once("listening", ok));
  base = `http://127.0.0.1:${server.address().port}`;
}

async function stop() {
  server.close();
  await db.end();
}

module.exports = { PW, jar, uniq, one, call, loginAs, start, stop, db, hashPassword };

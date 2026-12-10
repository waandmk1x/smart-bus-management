// Đăng nhập bằng bảng APP_USER.
// - Mật khẩu băm scrypt (thư viện chuẩn của Node), dạng "scrypt$<salt hex>$<hash hex>".
//   Hash mẫu "$2b$..." trong database/data.sql không phải mật khẩu thật nên không đăng nhập được: tạo bằng create-user.js.
// - Phiên: cookie HttpOnly + SameSite=Strict, nội dung {id, exp} ký HMAC-SHA256 bằng SESSION_SECRET.
//   Mỗi request đọc lại vai trò/trạng thái từ DB, nên khóa tài khoản hay đổi vai trò có hiệu lực ngay.
const crypto = require("crypto");
const { promisify } = require("util");
const db = require("./db");

const scrypt = promisify(crypto.scrypt);
const COOKIE = "sb_session";
const TTL_MS = 8 * 3600 * 1000;
const MAX_FAILS = 10;
const FAIL_WINDOW_MS = 15 * 60 * 1000;

const wrap = (fn) => (req, res, next) => fn(req, res, next).catch(next);

function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  return `scrypt$${salt.toString("hex")}$${crypto.scryptSync(password, salt, 64).toString("hex")}`;
}

// Hash giả: username không tồn tại hoặc hash không phải scrypt vẫn băm 1 lần, để thời gian trả lời không lộ username
const DUMMY_HASH = hashPassword(crypto.randomBytes(16).toString("hex"));

async function verifyPassword(password, stored) {
  let [kind, salt, hash] = String(stored).split("$");
  const usable = kind === "scrypt" && salt && hash;
  if (!usable) [, salt, hash] = DUMMY_HASH.split("$");
  const got = await scrypt(password, Buffer.from(salt, "hex"), 64);
  const want = Buffer.from(hash, "hex");
  return Boolean(usable) && got.length === want.length && crypto.timingSafeEqual(got, want);
}

// Dấu vân tay của password_hash trong token: đổi mật khẩu (create-user.js) là mọi phiên cũ hết hiệu lực
const pwTag = (passwordHash) => crypto.createHash("sha256").update(String(passwordHash)).digest("base64url").slice(0, 16);

function sign(body) {
  const secret = process.env.SESSION_SECRET;
  if (!secret) throw new Error("Chưa đặt SESSION_SECRET");
  return crypto.createHmac("sha256", secret).update(body).digest("base64url");
}

function makeToken(u) {
  const body = Buffer.from(JSON.stringify({ id: u.user_id, pv: pwTag(u.password_hash), exp: Date.now() + TTL_MS }))
    .toString("base64url");
  return `${body}.${sign(body)}`;
}

function readToken(req) {
  const pair = (req.headers.cookie || "").split(/;\s*/).find((c) => c.startsWith(COOKIE + "="));
  const [body, sig] = (pair ? pair.slice(COOKIE.length + 1) : "").split(".");
  if (!body || !sig) return null;
  const want = Buffer.from(sign(body)), got = Buffer.from(sig);
  if (got.length !== want.length || !crypto.timingSafeEqual(got, want)) return null;
  try {
    const s = JSON.parse(Buffer.from(body, "base64url").toString());
    return Number.isInteger(s.id) && s.exp > Date.now() ? s : null;
  } catch {
    return null;
  }
}

const cookieOpts = () => ({ httpOnly: true, sameSite: "strict", secure: process.env.COOKIE_SECURE === "1", path: "/" });

// ponytail: đếm lần sai theo IP trong bộ nhớ (mất khi khởi động lại, không chia sẻ giữa nhiều tiến trình).
// Đủ chặn dò mật khẩu cho 1 tiến trình; chạy nhiều bản thì chuyển sang bảng DB hoặc Redis.
const fails = new Map();
const clientIp = (req) => req.headers["cf-connecting-ip"] || req.socket.remoteAddress;

function noteFail(ip, now) {
  const f = fails.get(ip);
  const cur = f && f.until > now ? f : { n: 0, until: now + FAIL_WINDOW_MS };
  cur.n += 1;
  fails.set(ip, cur);
  if (fails.size > 10000) for (const [k, v] of fails) if (v.until <= now) fails.delete(k);
  if (fails.size > 10000) fails.clear();   // vẫn đầy (header IP giả hàng loạt): xóa hết còn hơn để tràn RAM
}

async function login(req, res) {
  const ip = clientIp(req), now = Date.now(), f = fails.get(ip);
  if (f && f.until > now && f.n >= MAX_FAILS) {
    return res.status(429).json({ success: false, message: "Sai quá nhiều lần, thử lại sau 15 phút." });
  }
  const { username, password } = req.body || {};
  if (typeof username !== "string" || typeof password !== "string" || !username || !password) {
    return res.status(400).json({ success: false, message: "Thiếu tên đăng nhập hoặc mật khẩu." });
  }
  noteFail(ip, now);   // ghi trước khi kiểm, để gửi dồn song song cũng không vượt quá MAX_FAILS lần thử
  const [[u]] = await db.query(
    "SELECT user_id, username, password_hash, full_name, role, is_active FROM APP_USER WHERE username = ?", [username]);
  const ok = await verifyPassword(password, u ? u.password_hash : DUMMY_HASH);
  if (!u || !ok) {
    return res.status(401).json({ success: false, message: "Sai tên đăng nhập hoặc mật khẩu." });
  }
  if (!u.is_active) return res.status(403).json({ success: false, message: "Tài khoản đã bị khóa." });
  fails.delete(ip);
  await db.query("UPDATE APP_USER SET last_login_at = NOW() WHERE user_id = ?", [u.user_id]);
  res.cookie(COOKIE, makeToken(u), { ...cookieOpts(), maxAge: TTL_MS });
  res.json({ success: true, user: { id: u.user_id, username: u.username, full_name: u.full_name, role: u.role } });
}

function logout(req, res) {
  res.clearCookie(COOKIE, cookieOpts());
  res.json({ success: true });
}

async function requireLogin(req, res, next) {
  const s = readToken(req);
  if (s) {
    const [[u]] = await db.query("SELECT user_id, role, is_active, password_hash FROM APP_USER WHERE user_id = ?", [s.id]);
    if (u && u.is_active && s.pv === pwTag(u.password_hash)) {
      req.user = { id: u.user_id, role: u.role };
      return next();
    }
  }
  res.status(401).json({ success: false, message: "Chưa đăng nhập hoặc phiên đã hết hạn." });
}

module.exports = { wrap, hashPassword, login: wrap(login), logout, requireLogin: wrap(requireLogin) };

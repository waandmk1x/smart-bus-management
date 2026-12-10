// Tạo tài khoản APP_USER, hoặc đặt lại mật khẩu + vai trò nếu username đã có (mở khóa luôn tài khoản).
//   node create-user.js <username> <admin|moderator|passenger> ["Họ tên"]
// Mật khẩu nhập ẩn từ bàn phím (không nằm trong lịch sử shell); chạy không có terminal thì đọc từ stdin.
require("dotenv").config();
const db = require("./db");
const { hashPassword } = require("./auth");

const ROLES = ["admin", "moderator", "passenger"];

function readPassword() {
  const stdin = process.stdin;
  if (!stdin.isTTY) {
    return new Promise((done) => {
      let s = "";
      stdin.setEncoding("utf8").on("data", (d) => (s += d)).on("end", () => done(s));
    });
  }
  process.stdout.write("Mật khẩu (ẩn, ít nhất 10 ký tự): ");
  stdin.setRawMode(true);
  stdin.setEncoding("utf8");
  return new Promise((done) => {
    let s = "";
    stdin.on("data", function onKey(chunk) {
      for (const ch of chunk) {
        if (ch === "\u0003") process.exit(130);                        // Ctrl+C
        if (ch === "\r" || ch === "\n" || ch === "\u0004") {           // Enter, Ctrl+D
          stdin.setRawMode(false);
          stdin.pause();
          stdin.off("data", onKey);
          process.stdout.write("\n");
          return done(s);
        }
        s = ch === "\u007f" || ch === "\b" ? s.slice(0, -1) : s + ch;  // Backspace
      }
    });
    stdin.resume();
  });
}

async function main() {
  const [username, role, fullName = username] = process.argv.slice(2);
  if (!username || !ROLES.includes(role)) {
    console.error(`Cách dùng: node create-user.js <username> <${ROLES.join("|")}> ["Họ tên"]`);
    process.exit(2);
  }
  // Trang đăng nhập cắt khoảng trắng 2 đầu mật khẩu, nên ở đây cũng cắt cho khớp
  const password = (await readPassword()).trim();
  if (password.length < 10) throw new Error("Mật khẩu cần ít nhất 10 ký tự.");
  await db.query(
    `INSERT INTO APP_USER (username, password_hash, full_name, role) VALUES (?, ?, ?, ?)
     ON DUPLICATE KEY UPDATE password_hash = VALUES(password_hash), role = VALUES(role), is_active = 1`,
    [username, hashPassword(password), fullName, role]);
  console.log(`Đã lưu tài khoản "${username}" (${role}).`);
}

main()
  .catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
  })
  .finally(() => db.end());

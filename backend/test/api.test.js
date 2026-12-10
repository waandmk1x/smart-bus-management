// Kiểm thử tích hợp với CSDL thật (không mock), trên DB thử đã nạp database/schema.sql + data.sql:
//   DB_HOST=... DB_USER=app_admin DB_PASSWORD=... DB_NAME=smart_bus_test npm test
// Test tạo tài khoản t_admin/t_mod/t_pax/t_locked (mật khẩu ngẫu nhiên) và thêm/sửa/xóa vài dòng; chỉ chạy trên DB tên có "test".
const { test, before, after } = require("node:test");
const assert = require("node:assert/strict");
const { PW, jar, uniq, one, call, loginAs, start, stop, db, hashPassword } = require("./test-helpers");

before(() => start("t_", [["admin", "admin", 1], ["mod", "moderator", 1], ["pax", "passenger", 1], ["locked", "passenger", 0]]));
after(stop);

test("chưa đăng nhập: API trả 401, trang đăng nhập vẫn mở; cookie giả bị từ chối", async () => {
  assert.equal((await call("GET", "/api/buses")).status, 401);
  const page = await call("GET", "/");
  assert.equal(page.status, 200);
  assert.match(page.text, /Đăng nhập/);
  jar.fake = "sb_session=" + Buffer.from('{"id":1,"exp":9999999999999}').toString("base64url") + ".abc";
  assert.equal((await call("GET", "/api/buses", undefined, "fake")).status, 401);
});

test("đăng nhập: sai mật khẩu 401, tài khoản khóa 403, hash mẫu của data.sql không vào được, thiếu trường 400", async () => {
  assert.equal((await call("POST", "/api/login", { username: "t_admin", password: "sai" })).status, 401);
  assert.equal((await call("POST", "/api/login", { username: "t_locked", password: PW })).status, 403);
  assert.equal((await call("POST", "/api/login", { username: "admin", password: "bat-ky" })).status, 401);
  assert.equal((await call("POST", "/api/login", { username: "t_admin" })).status, 400);
  const user = await loginAs("admin");
  assert.equal(user.role, "admin");
  assert.equal(user.password_hash, undefined);
});

test("admin đọc được cả 10 tab và thẻ số liệu", async () => {
  for (const tab of ["buses", "routes", "stops", "drivers", "schedules", "trips", "tickets", "scans", "gps", "reviews"]) {
    const r = await call("GET", "/api/" + tab, undefined, "admin");
    assert.equal(r.status, 200, tab + ": " + r.text);
    assert.ok(Array.isArray(r.json.data), tab);
    if (r.json.data.length) assert.ok(Number.isInteger(r.json.data[0].id), tab);
  }
  const s = await call("GET", "/api/stats", undefined, "admin");
  assert.ok(s.json.data.buses > 0 && Number.isInteger(s.json.data.gps));
});

test("lọc theo cột: ?bus_id chỉ trả GPS của xe đó; cột lạ bị bỏ qua; giá trị mảng 400", async () => {
  const g = await one("SELECT bus_id, COUNT(*) n FROM GPS_LOG GROUP BY bus_id ORDER BY n DESC LIMIT 1");
  const r = await call("GET", `/api/gps?bus_id=${g.bus_id}`, undefined, "admin");
  assert.equal(r.status, 200, r.text);
  assert.equal(r.json.data.length, Math.min(Number(g.n), 200));
  assert.ok(r.json.data.every((p) => p.bus_id === g.bus_id));
  assert.equal((await call("GET", "/api/gps?bus_id=999999999", undefined, "admin")).json.data.length, 0);
  assert.equal((await call("GET", "/api/gps?password_hash=x&gps_id=1", undefined, "admin")).status, 200);
  assert.equal((await call("GET", "/api/gps?bus_id=1&bus_id=2", undefined, "admin")).status, 400);
  assert.equal((await call("GET", "/api/gps?bus_id[a]=1", undefined, "admin")).status, 400);
});

test("admin thêm/sửa/xóa xe buýt; lỗi ràng buộc DB thành 400/409", async () => {
  const plate = "TEST-" + uniq();
  const c = await call("POST", "/api/buses", { license_plate: plate, seating_capacity: "30", bus_type: "", validator_id: "HACK" }, "admin");
  assert.equal(c.status, 201, c.text);
  const row = await one("SELECT * FROM BUS WHERE bus_id = ?", [c.json.id]);
  assert.equal(row.status, "active");          // ô trống khi thêm -> giá trị mặc định của DB
  assert.equal(row.validator_id, null);         // cột không có trong resources.js bị bỏ qua
  assert.equal((await call("PUT", "/api/buses/" + c.json.id, { seating_capacity: "35", bus_type: "" }, "admin")).status, 200);
  assert.equal((await one("SELECT seating_capacity FROM BUS WHERE bus_id = ?", [c.json.id])).seating_capacity, 35);
  assert.equal((await call("POST", "/api/buses", { license_plate: plate }, "admin")).status, 409);
  const miss = await call("POST", "/api/buses", { bus_type: "x" }, "admin");
  assert.equal(miss.status, 400);
  assert.match(miss.json.message, /license_plate/);
  assert.equal((await call("PUT", "/api/buses/" + c.json.id, { manufacture_year: "1980" }, "admin")).status, 400);
  assert.equal((await call("POST", "/api/buses", { license_plate: { x: 1 } }, "admin")).status, 400);
  assert.equal((await call("POST", "/api/buses", undefined, "admin", "{hỏng")).status, 400);
  assert.equal((await call("DELETE", "/api/buses/" + c.json.id, undefined, "admin")).status, 200);
  assert.equal((await call("DELETE", "/api/buses/" + c.json.id, undefined, "admin")).status, 404);
  assert.equal((await call("PUT", "/api/buses/999999999", { bus_type: "x" }, "admin")).status, 404);
});

test("đổi tên cột (latitude->lat, price->original_price), mã vé và giờ GPS sinh ở server", async () => {
  const st = await call("POST", "/api/stops", { stop_name: "Trạm thử " + uniq(), latitude: "21.0371", longitude: "105.7826" }, "admin");
  assert.equal(st.status, 201, st.text);
  const got = (await call("GET", "/api/stops", undefined, "admin")).json.data.find((s) => s.id === st.json.id);
  assert.equal(got.latitude, 21.0371);
  const tk = await call("POST", "/api/tickets", { ticket_type: "Vé lượt", price: "7000" }, "admin");
  assert.equal(tk.status, 201, tk.text);
  const t = await one("SELECT ticket_code, original_price FROM TICKET WHERE ticket_id = ?", [tk.json.id]);
  assert.match(t.ticket_code, /^VE-[0-9A-F]{10}$/);
  assert.equal(t.original_price, 7000);
  const bus = await one("SELECT bus_id FROM BUS ORDER BY bus_id LIMIT 1");
  const g = await call("POST", "/api/gps", { bus_id: bus.bus_id, latitude: "21.03", longitude: "105.78", speed: "20" }, "admin");
  assert.equal(g.status, 201, g.text);
  const gr = await one("SELECT recorded_at FROM GPS_LOG WHERE gps_id = ?", [g.json.id]);
  assert.ok(Math.abs(new Date(gr.recorded_at.replace(" ", "T") + "+07:00") - Date.now()) < 120000, "giờ Hà Nội");
  for (const [tab, id] of [["stops", st.json.id], ["tickets", tk.json.id], ["gps", g.json.id]]) {
    assert.equal((await call("DELETE", `/api/${tab}/${id}`, undefined, "admin")).status, 200);
  }
});

test("khóa ngoại: ID không tồn tại 400, xóa bản ghi đang được dùng 409", async () => {
  const bad = await call("POST", "/api/trips", { route_id: 999999, bus_id: 1, driver_id: 1,
    sched_dep_time: "2026-12-07 08:00", sched_arr_time: "2026-12-07 09:00" }, "admin");
  assert.equal(bad.status, 400, bad.text);
  const used = await one("SELECT route_id FROM TRIP LIMIT 1");
  assert.equal((await call("DELETE", "/api/routes/" + used.route_id, undefined, "admin")).status, 409);
});

test("moderator thêm/sửa được nhưng không xóa", async () => {
  await loginAs("mod");
  const r = await call("POST", "/api/routes", { route_name: "Tuyến thử " + uniq(), start_point: "A", end_point: "B" }, "mod");
  assert.equal(r.status, 201, r.text);
  assert.equal((await call("PUT", "/api/routes/" + r.json.id, { distance_km: "12.5" }, "mod")).status, 200);
  assert.equal((await call("DELETE", "/api/routes/" + r.json.id, undefined, "mod")).status, 403);
  assert.equal((await call("DELETE", "/api/routes/" + r.json.id, undefined, "admin")).status, 200);
});

test("hành khách: chỉ xem tab công khai, đánh giá luôn ghi tên chính mình", async () => {
  const me = await loginAs("pax");
  assert.equal((await call("GET", "/api/drivers", undefined, "pax")).status, 403);
  assert.equal((await call("GET", "/api/tickets", undefined, "pax")).status, 403);
  assert.equal((await call("GET", "/api/buses", undefined, "pax")).status, 200);
  assert.equal((await call("POST", "/api/buses", { license_plate: "X" }, "pax")).status, 403);
  const trip = await one("SELECT trip_id FROM TRIP LIMIT 1");
  const rv = await call("POST", "/api/reviews", { user_id: 1, trip_id: trip.trip_id, rating: "5", comments: "<img src=x onerror=alert(1)>" }, "pax");
  assert.equal(rv.status, 201, rv.text);
  assert.equal((await one("SELECT user_id FROM REVIEW WHERE review_id = ?", [rv.json.id])).user_id, me.id);
  assert.equal((await call("PUT", "/api/reviews/" + rv.json.id, { rating: "1" }, "pax")).status, 403);
  assert.equal((await call("DELETE", "/api/reviews/" + rv.json.id, undefined, "pax")).status, 403);
  assert.equal((await call("DELETE", "/api/reviews/" + rv.json.id, undefined, "admin")).status, 200);
});

test("tab lạ, id không phải số -> 404; khóa tài khoản có hiệu lực ngay; đăng xuất xóa cookie", async () => {
  assert.equal((await call("GET", "/api/khong-co", undefined, "admin")).status, 404);
  assert.equal((await call("DELETE", "/api/buses/abc", undefined, "admin")).status, 404);
  await db.query("UPDATE APP_USER SET is_active = 0 WHERE username = 't_mod'");
  assert.equal((await call("GET", "/api/buses", undefined, "mod")).status, 401);
  await db.query("UPDATE APP_USER SET is_active = 1 WHERE username = 't_mod'");
  const out = await call("POST", "/api/logout", undefined, "admin");
  assert.equal(out.status, 200);
  assert.match(out.cookie, /sb_session=;.*Expires=Thu, 01 Jan 1970/);
});

test("chặn __proto__; hành khách không thấy chi tiết lỗi DB; đổi mật khẩu làm phiên cũ hết hiệu lực", async () => {
  assert.equal((await call("GET", "/api/__proto__", undefined, "admin")).status, 404);
  assert.equal((await call("GET", "/api/toString", undefined, "admin")).status, 404);
  const bad = await call("POST", "/api/reviews", { trip_id: 999999, rating: "5" }, "pax");
  assert.equal(bad.status, 400);
  assert.doesNotMatch(bad.json.message, /smart_bus|CONSTRAINT|fk_/i);
  assert.equal((await call("GET", "/api/buses", undefined, "pax")).status, 200);
  await db.query("UPDATE APP_USER SET password_hash = ? WHERE username = 't_pax'", [hashPassword(PW + "x")]);
  assert.equal((await call("GET", "/api/buses", undefined, "pax")).status, 401);
});

test("sai mật khẩu quá 10 lần thì bị chặn 429 (kể cả nhập đúng)", async () => {
  let last;
  for (let i = 0; i < 12; i++) last = await call("POST", "/api/login", { username: "t_admin", password: "sai" + i });
  assert.equal(last.status, 429);
  assert.equal((await call("POST", "/api/login", { username: "t_admin", password: PW })).status, 429);
});

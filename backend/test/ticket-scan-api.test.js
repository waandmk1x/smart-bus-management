// Máy quẹt vé trên web (POST /api/scans -> sp_validate_and_scan_ticket) và trigger chốt vé khi chuyến completed.
// Chạy cùng api.test.js (node --test "test/*.test.js"), trên DB thử đã nạp schema.sql + data.sql. Tài khoản tiền tố s_.
const { test, before, after } = require("node:test");
const assert = require("node:assert/strict");
const { uniq, one, call, loginAs, start, stop, db } = require("./test-helpers");

// Quẹt cùng mã, cùng loại trong cùng 1 giây bị thủ tục coi là gói gửi lặp (trả kết quả cũ), nên các lần quẹt lại cách nhau > 1 s
const nextSecond = () => new Promise((ok) => setTimeout(ok, 1100));
let trip, stops;   // chuyến riêng của file test (tuyến/xe/tài xế mượn của 1 chuyến có sẵn) và các trạm chiều đi theo thứ tự

const scan = (code, type, stop, who = "mod", t = trip) =>
  call("POST", "/api/scans", { ticket_code: code, bus_id: t.bus_id, trip_id: t.trip_id, stop_id: stop, scan_type: type }, who);

async function newTicket(extra = {}) {
  const code = "S-" + uniq() + uniq();
  const f = { route_id: null, max_rides: 2, original_price: 7000, ...extra };
  await db.query(`INSERT INTO TICKET (ticket_code, ticket_type, route_id, original_price, valid_from, valid_to, max_rides, status)
    VALUES (?, 'Vé lượt', ?, ?, NOW() - INTERVAL 1 DAY, NOW() + INTERVAL 1 DAY, ?, 'active')`, [code, f.route_id, f.original_price, f.max_rides]);
  return code;
}

before(async () => {
  await start("s_", [["mod", "moderator", 1], ["pax", "passenger", 1]]);
  await loginAs("mod");
  await loginAs("pax");
  const base = await one("SELECT route_id, bus_id, driver_id FROM TRIP ORDER BY trip_id LIMIT 1");
  const [ins] = await db.query(`INSERT INTO TRIP (route_id, bus_id, driver_id, sched_dep_time, sched_arr_time, actual_dep_time, status)
    VALUES (?, ?, ?, NOW(), NOW() + INTERVAL 1 HOUR, NOW(), 'active')`, [base.route_id, base.bus_id, base.driver_id]);
  trip = { trip_id: ins.insertId, ...base };
  [stops] = await db.query("SELECT stop_id FROM ROUTE_STOP WHERE route_id = ? AND direction = 'outbound' ORDER BY stop_order", [base.route_id]);
  stops = stops.map((r) => r.stop_id);
  assert.ok(stops.length >= 3, "tuyến mẫu cần >= 3 trạm");
});
after(stop);

test("quẹt lên rồi quẹt xuống: VALID, vé in_transit rồi trả về, có cước chặng, lượt quẹt hiện ở tab scans", async () => {
  const code = await newTicket();
  const tin = await scan(code, "tap_in", stops[0]);
  assert.equal(tin.status, 201, tin.text);
  assert.equal(tin.json.result, "VALID");
  assert.equal((await one("SELECT status FROM TICKET WHERE ticket_code = ?", [code])).status, "in_transit");
  await nextSecond();
  assert.equal((await scan(code, "tap_in", stops[1])).json.result, "ALREADY_IN_TRANSIT");

  const tout = await scan(code, "tap_out", stops[2]);
  assert.equal(tout.json.result, "VALID");
  assert.ok(tout.json.fare > 0 && tout.json.fare <= 7000 && tout.json.fare % 1000 === 0, `cước ${tout.json.fare}`);
  assert.deepEqual(await one("SELECT status, rides_used FROM TICKET WHERE ticket_code = ?", [code]), { status: "active", rides_used: 1 });
  await nextSecond();
  assert.equal((await scan(code, "tap_out", stops[2])).json.result, "NOT_IN_TRANSIT");

  const list = await call("GET", `/api/scans?scanned_code=${code}`, undefined, "mod");
  assert.deepEqual(list.json.data.map((r) => `${r.scan_type}:${r.result}`), ["tap_in:VALID", "tap_in:ALREADY_IN_TRANSIT", "tap_out:VALID", "tap_out:NOT_IN_TRANSIT"]);
});

test("mã sai, vé sai tuyến bị từ chối nhưng vẫn ghi lượt quẹt", async () => {
  assert.equal((await scan("KHONG-CO-" + uniq(), "tap_in", stops[0])).json.result, "INVALID_CODE");
  const other = await one("SELECT route_id FROM ROUTE WHERE route_id <> ? LIMIT 1", [trip.route_id]);
  const wrong = await newTicket({ route_id: other.route_id });
  assert.equal((await scan(wrong, "tap_in", stops[0])).json.result, "WRONG_ROUTE");
  const right = await newTicket({ route_id: trip.route_id });
  assert.equal((await scan(right, "tap_in", stops[0])).json.result, "VALID");
});

test("chuyến chuyển completed qua API: trigger sinh tap_out AUTO_CLOSED cho vé quên quẹt xuống", async () => {
  const code = await newTicket({ max_rides: 1 });
  assert.equal((await scan(code, "tap_in", stops[1])).json.result, "VALID");
  assert.equal((await call("PUT", `/api/trips/${trip.trip_id}`, { status: "completed" }, "mod")).status, 200);
  const auto = await one(`SELECT stop_id, result FROM TICKET_SCAN WHERE scanned_code = ? AND scan_type = 'tap_out'`, [code]);
  assert.deepEqual(auto, { stop_id: stops.at(-1), result: "AUTO_CLOSED" });
  assert.equal((await one("SELECT status FROM TICKET WHERE ticket_code = ?", [code])).status, "inactive");
  assert.equal((await one("SELECT COUNT(*) AS n FROM TICKET t JOIN TICKET_SCAN s ON s.ticket_id = t.ticket_id " +
    "WHERE s.trip_id = ? AND t.status = 'in_transit'", [trip.trip_id])).n, 0);
  assert.equal((await scan(await newTicket({}), "tap_in", stops[0])).json.result, "TRIP_CLOSED");
});

test("kiểm tra đầu vào và quyền: hành khách 403, thiếu/sai trường 400, lượt quẹt không sửa/xóa được", async () => {
  assert.equal((await scan("X", "tap_in", stops[0], "pax")).status, 403);
  assert.equal((await call("GET", "/api/scans", undefined, "pax")).status, 403);
  assert.equal((await scan("X", "tap_sideways", stops[0])).status, 400);
  assert.equal((await scan("", "tap_in", stops[0])).status, 400);
  assert.equal((await scan("X".repeat(33), "tap_in", stops[0])).status, 400);
  assert.equal((await scan("X", "tap_in", "1; DROP TABLE TICKET")).status, 400);
  assert.equal((await scan("X", "tap_in", ["1"])).status, 400);
  const row = await one("SELECT scan_id FROM TICKET_SCAN ORDER BY scan_id DESC LIMIT 1");
  assert.equal((await call("PUT", `/api/scans/${row.scan_id}`, { result: "VALID" }, "mod")).status, 403);
  assert.equal((await call("DELETE", `/api/scans/${row.scan_id}`, undefined, "mod")).status, 403);
});

// Hằng số, bảng màu và hàm dùng chung. Mọi chữ lấy từ DB đều đi qua textContent, không đưa vào innerHTML.
const LEVEL = { smooth: ["#34d399", "Thông thoáng"], moderate: ["#fbbf24", "Hơi đông"],
                heavy: ["#fb923c", "Ùn tắc"], blocked: ["#f43f5e", "Tắc nghẽn"] };
const CROWD = { low: ["#34d399", "Vắng"], medium: ["#fbbf24", "Vừa"], high: ["#fb923c", "Đông"],
                full: ["#f43f5e", "Quá tải"], unknown: ["#94a3b8", "Chưa rõ"] };
const SIGNAL = { online: "Trực tuyến (GPS mới)", estimated: "Ước lượng (GPS trễ)", offline: "Mất tín hiệu" };
const SCAN = { VALID_TAP_IN: ["#34d399", "Lên xe"], VALID_TAP_OUT: ["#38bdf8", "Xuống xe"],
               AUTO_CLOSED: ["#a78bfa", "Tự chốt (quên quẹt xuống)"], EXPIRED: ["#fbbf24", "Hết hạn"],
               NO_RIDES_LEFT: ["#fb923c", "Hết lượt"], TICKET_INACTIVE: ["#fb923c", "Vé đã khóa"],
               WRONG_ROUTE: ["#f97316", "Sai tuyến"], ALREADY_IN_TRANSIT: ["#fb7185", "Đang trên xe khác"],
               NOT_IN_TRANSIT: ["#fb7185", "Chưa quẹt lên"], TRIP_MISMATCH: ["#fb7185", "Sai chuyến"],
               TRIP_NOT_FOUND: ["#94a3b8", "Không rõ chuyến"], TRIP_CLOSED: ["#94a3b8", "Chuyến đã kết thúc"],
               INVALID_CODE: ["#f43f5e", "Mã sai"] };
const NONE = "#475569", POLL_MS = 2000, STALE_S = 10;

const $ = (id) => document.getElementById(id);
const fmt = (v, d = 1) => (v == null ? "-" : Number(v).toFixed(d));

// Tạo phần tử: el("div", "lớp", "chữ")
function el(tag, cls, text) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
}

function svgEl(tag, attrs) {
  const e = document.createElementNS("http://www.w3.org/2000/svg", tag);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  return e;
}

// Chấm màu + chữ (dùng cho chú giải và chip)
function dot(color) {
  const d = el("i"); d.style.background = color; return d;
}

async function getJson(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(url + " " + r.status);
  return r.json();
}

// Số nhảy mượt tới giá trị mới (tab ẩn thì gán thẳng vì trình duyệt tạm dừng animation)
const shown = new Map();
function tween(node, to, d = 0) {
  if (to == null) { node.textContent = "-"; shown.delete(node.id); return; }
  const from = shown.get(node.id) ?? to, t0 = performance.now();
  shown.set(node.id, to);
  if (document.hidden || from === to) { node.textContent = to.toFixed(d); return; }
  const step = (t) => {
    const p = Math.min(1, (t - t0) / 600);
    node.textContent = (from + (to - from) * p).toFixed(d);
    if (p < 1) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

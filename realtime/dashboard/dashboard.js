// Dashboard Leaflet: hình học tải 1 lần, mỗi 2 s chỉ tải số liệu và setStyle.
// Mọi chữ lấy từ DB đều qua textContent hoặc esc() - không đưa dữ liệu thô vào innerHTML.
const LOS = { A:["#16a34a","Thông thoáng"], B:["#65a30d","Ổn định"], C:["#eab308","Đông"],
              D:["#f97316","Chậm"], E:["#dc2626","Tắc"], F:["#7f1d1d","Tắc nặng"] };
const NONE = "#94a3b8", POLL_MS = 2000, STALE_S = 10;

const map = L.map("map").setView([21.035, 105.79], 14);
L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png",
  { maxZoom: 19, attribution: "&copy; OpenStreetMap" }).addTo(map);

const $ = (id) => document.getElementById(id);
const fmt = (v, d = 1) => (v == null ? "-" : Number(v).toFixed(d));

const lines = new Map(), info = new Map(), buses = new Map();
let lastOk = 0;

for (const [k, [c, t]] of Object.entries(LOS)) {
  const el = document.createElement("span"), sw = document.createElement("i");
  sw.style.background = c;
  el.append(sw, `${k} ${t}`);
  $("legend").append(el);
}
const none = document.createElement("span"), nsw = document.createElement("i");
nsw.style.background = NONE; none.append(nsw, "Chưa có dữ liệu"); $("legend").append(none);

async function getJson(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(url + " " + r.status);
  return r.json();
}

async function loadSegments() {
  const segs = await getJson("/api/segments");
  if (!segs.length) { setTimeout(() => loadSegments().catch(console.warn), 5000); return; }  // chưa seed -> thử lại
  for (const s of segs) {
    const pl = L.polyline(s.geo, { color: NONE, weight: 5, opacity: 0.85 }).addTo(map);
    pl.bindPopup(() => segPopup(s.id));
    lines.set(s.id, pl);
    info.set(s.id, s);
  }
}

function segPopup(id) {  // popup dựng bằng DOM, không dùng innerHTML
  const s = info.get(id), d = s.live, box = document.createElement("div");
  const b = document.createElement("b"); b.textContent = s.name || ("Đoạn #" + id);
  box.append(b, document.createElement("br"),
    d ? `LOS ${d[4]} - ${fmt(d[3])} km/h - ${fmt(d[1])} xe - ${fmt(d[2])} xe/km/làn` : "Chưa có dữ liệu");
  return box;
}

function applyTraffic(rows) {
  const seen = new Set();
  for (const r of rows) {
    const pl = lines.get(r[0]); if (!pl) continue;
    seen.add(r[0]); info.get(r[0]).live = r;
    pl.setStyle({ color: (LOS[r[4]] || [NONE])[0], weight: r[4] >= "E" ? 7 : 5 });
  }
  for (const [id, pl] of lines) if (!seen.has(id) && info.get(id).live) {
    info.get(id).live = null; pl.setStyle({ color: NONE, weight: 5 });
  }
}

function applyBuses(list) {
  const ids = new Set();
  for (const b of list) {
    if (b.lat == null) continue;
    ids.add(b.id);
    const tip = `${b.route || "?"}`;
    let m = buses.get(b.id);
    if (!m) {
      m = L.marker([b.lat, b.lon], { icon: L.divIcon({ className: "", html: '<div class="bus-icon"></div>', iconSize: [22, 22] }) }).addTo(map);
      m.bindPopup(() => busPopup(m._bus));
      buses.set(b.id, m);
    }
    m._bus = b; m.setLatLng([b.lat, b.lon]);
    const el = m.getElement(); if (el) el.firstChild.textContent = tip.slice(0, 3);
  }
  for (const [id, m] of buses) if (!ids.has(id)) { m.remove(); buses.delete(id); }
}

function busPopup(b) {
  const box = document.createElement("div"), t = document.createElement("b");
  t.textContent = `Xe ${b.code} (${b.plate})`;
  box.append(t, document.createElement("br"),
    `Tuyến: ${b.route || "chưa chạy chuyến"}`, document.createElement("br"),
    `Tốc độ: ${fmt(b.speed)} km/h`, document.createElement("br"), `Tín hiệu cách đây ${b.age ?? "?"} s`);
  return box;
}

function applyKpi(k) {
  $("k-veh").textContent = fmt(k.vehicles, 0);
  $("k-speed").textContent = fmt(k.avg_speed);
  $("k-ef").textContent = `${(k.los.E || 0) + (k.los.F || 0)} (${fmt(k.pct_ef)}%)`;
  $("k-bus").textContent = k.buses_online;
  $("k-board").textContent = k.boardings_5m;
  $("k-lag").textContent = fmt(k.data_lag_s);
  const top = $("top-congested"); top.replaceChildren();
  for (const t of k.top_congested) {
    const li = document.createElement("li");
    li.textContent = `${t.name || "Đoạn #" + t.id} - LOS ${t.los}, ${fmt(t.speed)} km/h`;
    top.append(li);
  }
  const rt = $("top-routes"); rt.replaceChildren();
  for (const r of k.top_routes) {
    const li = document.createElement("li"); li.textContent = `Tuyến ${r.route}: ${r.boardings} lượt`; rt.append(li);
  }
  return k.data_lag_s;
}

function setStatus(lag, err) {
  const el = $("status"), stale = err || lag == null || lag > STALE_S;
  el.className = stale ? "stale" : "";
  el.textContent = err ? "Mất kết nối máy chủ" : lag == null ? "Chưa có dữ liệu" :
    stale ? `Dữ liệu cũ ${fmt(lag, 0)} s` : "Trực tuyến";
}

async function poll() {
  try {
    const [t, b, k] = await Promise.all([getJson("/api/traffic"), getJson("/api/buses"), getJson("/api/kpi")]);
    applyTraffic(t.rows); applyBuses(b.buses); setStatus(applyKpi(k), false);
  } catch (e) { setStatus(null, true); console.warn(e); }
  setTimeout(poll, POLL_MS);
}

loadSegments().catch((e) => console.warn(e)).finally(poll);

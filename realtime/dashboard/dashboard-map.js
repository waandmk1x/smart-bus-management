// Bản đồ Leaflet nền tối: đoạn đường tải 1 lần, mỗi 2 s chỉ tải số liệu rồi setStyle; xe buýt trượt mượt giữa các lần cập nhật.
const map = L.map("map", { zoomControl: false }).setView([21.035, 105.79], 14);
L.control.zoom({ position: "topleft" }).addTo(map);
map.attributionControl.setPosition("bottomleft");
// Tile OSM miễn phí; nền tối do bộ lọc CSS ở dashboard-map.css (tile tối của CARTO nay cần API key)
L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", { maxZoom: 19, attribution: "&copy; OpenStreetMap" }).addTo(map);

const lines = new Map(), info = new Map(), buses = new Map();

// Popup dựng bằng DOM: tiêu đề + các dòng [nhãn, giá trị]
function popup(title, rows) {
  const box = el("div", "pop");
  box.append(el("b", "pop-title", title));
  for (const [k, v] of rows) {
    const r = el("div", "pop-row"); r.append(el("span", "", k), el("em", "", v)); box.append(r);
  }
  return box;
}

const retrySegments = () => setTimeout(() => loadSegments().catch(retrySegments), 5000);

async function loadSegments() {
  const segs = await getJson("/api/segments");
  if (!segs.length) { retrySegments(); return; }  // chưa seed -> thử lại
  for (const s of segs) {
    const pl = L.polyline(s.geo, { color: NONE, weight: 3, opacity: 0.6, className: "seg" }).addTo(map);
    pl.bindPopup(() => segPopup(s.id));
    lines.set(s.id, pl); info.set(s.id, s);
  }
}

function segPopup(id) {
  const s = info.get(id), d = s.live;  // d = [id, tốc độ, mức, số xe, mật độ, active_buses, measured_at]
  const title = s.name || "Đoạn #" + id;
  if (!d) return popup(title, [["Trạng thái", "Chưa có dữ liệu mới"]]);
  return popup(title, [["Mức", LEVEL[d[2]][1]], ["Tốc độ TB", `${fmt(d[1])} km/h (giới hạn ${s.limit ?? "-"})`],
    ["Số xe", `${d[3] ?? "-"} (${fmt(d[4])} xe/km)`], ["Xe buýt", d[5] ?? 0], ["Đo lúc", d[6]]]);
}

// Đoạn càng tắc càng dày, sáng và nổi lên trên; đoạn tắc nghẽn nhấp nháy (lớp CSS seg-blocked)
const STYLE = { smooth: [3, 0.6, "seg"], moderate: [4, 0.85, "seg"], heavy: [5, 0.95, "seg seg-heavy"],
                blocked: [6, 1, "seg seg-blocked"] };

function applyTraffic(rows) {
  const seen = new Set();
  for (const r of rows) {
    const pl = lines.get(r[0]); if (!pl) continue;
    seen.add(r[0]); const prev = info.get(r[0]).live; info.get(r[0]).live = r;
    if (prev && prev[2] === r[2]) continue;  // mức không đổi thì khỏi vẽ lại
    const [w, o, cls] = STYLE[r[2]] || STYLE.smooth;
    pl.setStyle({ color: (LEVEL[r[2]] || [NONE])[0], weight: w, opacity: o, className: cls });
    if (r[2] === "heavy" || r[2] === "blocked") pl.bringToFront();
  }
  for (const [id, pl] of lines) if (!seen.has(id) && info.get(id).live) {
    info.get(id).live = null; pl.setStyle({ color: NONE, weight: 3, opacity: 0.4, className: "seg" });
  }
}

// Biểu tượng xe buýt (Material "directions_bus"), hằng số tĩnh
const BUS_SVG = '<svg viewBox="0 0 24 24" width="14" height="14"><path fill="#0b1120" d="M4 16c0 .88.39 1.67 1 2.22V20c0 .55.45 1 1 1h1c.55 0 1-.45 1-1v-1h8v1c0 .55.45 1 1 1h1c.55 0 1-.45 1-1v-1.78c.61-.55 1-1.34 1-2.22V6c0-3.5-3.58-4-8-4s-8 .5-8 4v10zm3.5 1c-.83 0-1.5-.67-1.5-1.5S6.67 14 7.5 14s1.5.67 1.5 1.5S8.33 17 7.5 17zm9 0c-.83 0-1.5-.67-1.5-1.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5-.67 1.5-1.5 1.5zm1.5-6H6V6h12v5z"/></svg>';
// Biểu tượng xe: màu theo độ đông, vòng sáng nhấp nháy khi còn tín hiệu (chỉ chứa tên lớp CSS, không có chữ từ DB)
function busIcon(b) {
  const crowd = CROWD[b.crowd] ? b.crowd : "unknown", sig = SIGNAL[b.signal] ? b.signal : "offline";
  return L.divIcon({ className: "bus-marker", iconSize: [26, 26],
    html: `<div class="bus-dot crowd-${crowd} sig-${sig}">${BUS_SVG}</div>` });
}

function applyBuses(list) {
  const ids = new Set();
  for (const b of list) {
    if (b.lat == null) continue;
    ids.add(b.id);
    let m = buses.get(b.id);
    if (!m) {
      m = L.marker([b.lat, b.lon], { icon: busIcon(b) }).addTo(map);
      m.bindPopup(() => busPopup(m._bus));
      buses.set(b.id, m);
    } else if (m._bus.crowd !== b.crowd || m._bus.signal !== b.signal) m.setIcon(busIcon(b));
    m._bus = b; m.setLatLng([b.lat, b.lon]);
  }
  for (const [id, m] of buses) if (!ids.has(id)) { m.remove(); buses.delete(id); }
}

function busPopup(b) {
  const fc = b.forecast == null ? "chưa có" : `${b.forecast} khách (${(CROWD[b.forecast_level] || ["", "?"])[1]})`;
  return popup(`${b.plate} · ${b.route}`, [["Tốc độ", `${fmt(b.speed)} km/h`],
    ["Khách", `${b.pax} (${(CROWD[b.crowd] || ["", "?"])[1]})`],
    ["Trạm kế", `${b.stop || "chưa rõ"}${b.eta == null ? "" : ` · ${b.eta} s`}`],
    ["Dự báo trạm kế", fc], ["Tín hiệu", `${SIGNAL[b.signal] || "?"} (${b.age ?? "?"} s trước)`]]);
}

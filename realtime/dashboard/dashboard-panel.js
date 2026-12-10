// Bảng số liệu bên phải: thẻ KPI có đường xu hướng, thanh phân bố ùn tắc, xếp hạng, biểu đồ thanh, chú giải.
// [id, biểu tượng, nhãn, đơn vị, màu đường xu hướng (null = không vẽ)]
const KPI = [["veh", "🚗", "Xe trên mạng đường", "", "#22d3ee"], ["speed", "⚡", "Tốc độ trung bình", "km/h", "#a78bfa"],
             ["ef", "🚦", "Ùn tắc / tắc nghẽn", "đoạn", null], ["bus", "🚌", "Xe buýt / chuyến chạy", "", null],
             ["board", "🧑", "Khách lên xe 5 phút", "", null], ["lag", "⏱", "Độ trễ dữ liệu", "giây", null]];
const HIST_MAX = 90, hist = { veh: [], speed: [] };  // 90 mẫu x 2 s = 3 phút

function buildKpis() {
  for (const [id, icon, label, unit, color] of KPI) {
    const card = el("div", "kpi"), body = el("div", "kpi-body"), val = el("div", "kpi-val");
    const b = el("b", "", "-"); b.id = "k-" + id;
    val.append(b, el("span", "", unit));
    body.append(el("small", "", label), val);
    card.append(el("div", "kpi-ico", icon), body);
    if (color) {
      const svg = svgEl("svg", { viewBox: "0 0 100 28", preserveAspectRatio: "none", class: "spark" });
      svg.id = "s-" + id; card.append(svg);
    }
    $("kpis").append(card);
  }
}

function spark(id, arr, color) {
  const svg = $("s-" + id);
  if (!svg || arr.length < 2) return;
  const lo = Math.min(...arr), r = Math.max(...arr) - lo || 1;
  const pts = arr.map((v, i) => `${(i / (arr.length - 1) * 100).toFixed(1)},${(25 - (v - lo) / r * 21).toFixed(1)}`).join(" ");
  svg.replaceChildren(svgEl("polygon", { points: `0,28 ${pts} 100,28`, fill: color, opacity: 0.16 }),
    svgEl("polyline", { points: pts, fill: "none", stroke: color, "stroke-width": 1.8, "vector-effect": "non-scaling-stroke" }));
}

function push(key, v) {
  if (v == null) return;
  hist[key].push(v); if (hist[key].length > HIST_MAX) hist[key].shift();
}

function chip(color, label, count) {
  const c = el("span", "chip"); c.append(dot(color), label, el("b", "", count)); return c;
}

function applyLevels(levels) {
  const n = (k) => levels[k] || 0, total = Object.keys(LEVEL).reduce((a, k) => a + n(k), 0) || 1;
  const bar = $("level-bar"), leg = $("level-legend"); bar.replaceChildren(); leg.replaceChildren();
  for (const [key, [color, label]] of Object.entries(LEVEL)) {
    const seg = el("span"); seg.style.background = color; seg.style.flexGrow = n(key); seg.title = `${label}: ${n(key)}`;
    bar.append(seg); leg.append(chip(color, label, n(key)));
  }
  bar.dataset.total = total;
}

function applyRank(top) {
  const ol = $("top-congested"); ol.replaceChildren();
  if (!top.length) { ol.append(el("li", "empty", "Chưa có đoạn nào ùn tắc")); return; }
  top.forEach((t, i) => {
    const li = el("li"), pill = el("span", "pill", `${fmt(t.speed)} km/h`);
    pill.style.color = LEVEL[t.level][0]; pill.style.borderColor = LEVEL[t.level][0];
    li.append(el("span", "rank-no", i + 1), el("span", "rank-name", t.name || "Đoạn #" + t.id), pill);
    ol.append(li);
  });
}

function applyRoutes(routes) {
  const ul = $("top-routes"); ul.replaceChildren();
  const max = Math.max(1, ...routes.map((r) => r.boarded));
  for (const r of routes) {
    const li = el("li"), track = el("div", "track"), fill = el("div", "fill");
    fill.style.width = (r.boarded / max * 100) + "%";
    track.append(fill);
    const head = el("div", "bar-head"); head.append(el("span", "", r.route), el("b", "", `${r.boarded} khách`));
    li.append(head, track); ul.append(li);
  }
}

function applyScans(scans) {
  const box = $("scans"); box.replaceChildren();
  const entries = Object.entries(scans);
  if (!entries.length) box.append(el("span", "empty", "Chưa có lượt quẹt nào"));
  for (const [res, c] of entries) { const [color, label] = SCAN[res] || ["#94a3b8", res]; box.append(chip(color, label, c)); }
}

function applyKpi(k) {
  const n = (x) => k.levels[x] || 0;
  tween($("k-veh"), k.vehicles); tween($("k-speed"), k.avg_speed, 1);
  $("k-ef").textContent = `${n("heavy")} / ${n("blocked")}`;
  $("k-bus").textContent = `${k.buses_online} / ${k.trips_running}`;
  tween($("k-board"), k.boardings_5m); tween($("k-lag"), k.data_lag_s);
  push("veh", k.vehicles); push("speed", k.avg_speed);
  spark("veh", hist.veh, KPI[0][4]); spark("speed", hist.speed, KPI[1][4]);
  applyLevels(k.levels); applyRank(k.top_congested); applyRoutes(k.top_routes); applyScans(k.scans_5m);
  return k.data_lag_s;
}

// Chú giải ở góc dưới bên trái
function buildLegend() {
  for (const [c, t] of Object.values(LEVEL)) $("legend-road").append(chip(c, t, ""));
  for (const [key, [c, t]] of Object.entries(CROWD)) if (key !== "unknown") $("legend-bus").append(chip(c, t, ""));
  $("legend-bus").append(chip("#64748b", "Mất tín hiệu", ""));
}
buildKpis(); buildLegend();

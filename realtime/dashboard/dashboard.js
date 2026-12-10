// Vòng lặp chính: mỗi 2 s tải giao thông, xe buýt, KPI rồi vẽ lên bản đồ và bảng số liệu.
function setStatus(lag, err) {
  const badge = $("status"), stale = err || lag == null || lag > STALE_S;
  badge.className = "badge " + (err ? "down" : stale ? "stale" : "live");
  badge.lastChild.textContent = err ? "Mất kết nối" : lag == null ? "Chưa có dữ liệu" :
    stale ? `Dữ liệu cũ ${fmt(lag, 0)} s` : "Trực tiếp";
}

async function poll() {
  try {
    const [t, b, k] = await Promise.all([getJson("/api/traffic"), getJson("/api/buses"), getJson("/api/kpi")]);
    applyTraffic(t.rows); applyBuses(b.buses); setStatus(applyKpi(k), false);
  } catch (e) { setStatus(null, true); console.warn(e); }
  setTimeout(poll, POLL_MS);
}

const tick = () => { $("clock").textContent = new Date().toLocaleTimeString("vi-VN", { hour12: false }); };
tick(); setInterval(tick, 1000);
$("toggle").addEventListener("click", () => $("panel").classList.toggle("collapsed"));

loadSegments().catch((e) => { console.warn(e); retrySegments(); }).finally(poll);

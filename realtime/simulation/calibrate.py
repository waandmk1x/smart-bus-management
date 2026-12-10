"""Chạy SUMO headless (libsumo, không Kafka), đo tốc độ theo trục / lưu lượng cắt / cơ cấu xe / teleport,
in bảng đo vs mục tiêu. Chỉnh demand-profile.json (hoặc --scale) rồi chạy lại.
Dùng: python calibrate.py --profile peak-am [--scale 1.0] [--out report.md]"""
import argparse
import collections
import importlib
import os
import tempfile
import time
import xml.etree.ElementTree as ET
import libsumo
import sumolib

cfg = importlib.import_module("scenario-config")
TARGET_MIX = {"moto": 85.0, "car": 12.0, "truck": 1.2, "bus": 0.7, "other": 1.1}


def run_sim(profile, scale, warm, window, tmp):
    ed, st = os.path.join(tmp, "ed.xml"), os.path.join(tmp, "stat.xml")
    add = os.path.join(tmp, "ed.add.xml")
    open(add, "w").write(f'<additional><edgeData id="e" file="{ed}" begin="{warm}" end="{warm + window}"/></additional>')
    args = cfg.sumo_args(profile, scale, {"--statistic-output": st}, add=[add])
    libsumo.start(args)
    cfg.apply_scale(scale)
    mix, samples, step_t, conc = collections.Counter(), 0, [], []
    for t in range(warm + window):
        t0 = time.time()
        libsumo.simulationStep()
        if t >= warm:
            step_t.append(time.time() - t0)
            if (t - warm) % 60 == 0:
                conc.append(libsumo.vehicle.getIDCount())
            # cơ cấu đo theo xe được chèn trong cửa sổ (không lệch do xe kẹt trong mạng)
            mix.update(cfg.vehicle_class(libsumo.vehicle.getTypeID(v)) for v in libsumo.simulation.getDepartedIDList())
        elif t % 300 == 0:
            print(f"  warm-up t={t}s xe={libsumo.vehicle.getIDCount()}", flush=True)
    libsumo.close()
    return ed, st, mix, step_t, conc


def edge_stats(ed, net):
    """Tốc độ TB theo tên đường = quãng đường / thời gian xe (SUMO edgeData: speed x sampledSeconds)."""
    by, per_edge = collections.defaultdict(lambda: [0.0, 0.0]), {}
    for e in ET.parse(ed).getroot().iter("edge"):
        if not e.get("speed"):
            continue
        sec, sp = float(e.get("sampledSeconds")), float(e.get("speed"))
        name = net.getEdge(e.get("id")).getName() or "(không tên)"
        by[name][0] += sp * sec; by[name][1] += sec
        per_edge[e.get("id")] = float(e.get("left", 0))
    return {n: (d / s * 3.6 if s else 0, s) for n, (d, s) in by.items()}, per_edge


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", default="peak-am")
    ap.add_argument("--scale", type=float, default=1.0)
    ap.add_argument("--out")
    ap.add_argument("--warmup", type=int)
    ap.add_argument("--window", type=int)
    a = ap.parse_args()
    prof = cfg.load_profile()
    cal = prof["calibration"]
    warm, window = a.warmup or cal["warmup_s"], a.window or cal["window_s"]
    net = sumolib.net.readNet(os.path.join(cfg.SCEN, "net.net.xml.gz"))
    with tempfile.TemporaryDirectory() as tmp:
        t0 = time.time()
        ed, st, mix, step_t, conc = run_sim(a.profile, a.scale, warm, window, tmp)
        wall = time.time() - t0
        speeds, left = edge_stats(ed, net)
        stat = ET.parse(st).getroot()
        tp, veh = stat.find("teleports"), stat.find("vehicles")
    inserted = int(veh.get("inserted"))
    tele_pct = 100 * int(tp.get("total")) / max(inserted, 1)
    cut_req = next(cfg.flow_veh_h(f, a.profile, prof) for f in prof["flows"] if f["id"] == cal["cut"]["flow"]) * a.scale
    cut_meas = left.get(cal["cut"]["edge"], 0) * 3600 / window
    tot = sum(mix.values())
    L = [f"# Hiệu chỉnh: profile={a.profile} scale={a.scale} (warm-up {warm}s, cửa sổ đo {window}s)", "",
         f"- Thời gian thật: {wall:.0f}s cho {warm + window}s mô phỏng = {(warm + window) / wall:.1f}x realtime",
         f"- Step time cửa sổ đo: TB {1000 * sum(step_t) / len(step_t):.0f} ms, max {1000 * max(step_t):.0f} ms",
         f"- Xe đồng thời (cửa sổ đo): TB {sum(conc) / len(conc):.0f}, max {max(conc)}",
         f"- Đã chèn {inserted} xe, chờ chèn {veh.get('waiting')}; teleport {tp.get('total')} = {tele_pct:.2f}% "
         f"(jam {tp.get('jam')}, yield {tp.get('yield')}, wrongLane {tp.get('wrongLane')}); va chạm {stat.find('safety').get('collisions')}",
         f"- Lưu lượng cắt {cal['cut']['edge']}: đo {cut_meas:.0f} xe/h vs yêu cầu {cut_req:.0f} ({100 * cut_meas / cut_req:.0f}%)", "",
         "| Trục | km/h | xe-giây | Mục tiêu | Kết quả |", "|---|---|---|---|---|"]
    ok = tele_pct < cal["teleport_max_pct"] and cut_meas >= 0.8 * cut_req
    for ax in cal["axes"]:
        v = speeds.get(ax, (0, 0))[0]
        good = (cal["peak_kmh"][0] <= v <= cal["peak_kmh"][1]) if a.profile != "offpeak" else v >= cal["offpeak_min_kmh"]
        ok &= good
        goal = f"{cal['peak_kmh'][0]}-{cal['peak_kmh'][1]}" if a.profile != "offpeak" else f">= {cal['offpeak_min_kmh']}"
        L.append(f"| {ax} | {v:.1f} | {speeds.get(ax, (0, 0))[1]:.0f} | {goal} | {'ĐẠT' if good else 'KHÔNG'} |")
    for n, (v, s) in sorted(speeds.items(), key=lambda x: -x[1][1])[:10]:
        if n not in cal["axes"]:
            L.append(f"| {n} | {v:.1f} | {s:.0f} | (tham khảo) | |")
    L += ["", "| Loại xe | Đo % | Mục tiêu % | Lệch |", "|---|---|---|---|"]
    priv_t = sum(v for k, v in TARGET_MIX.items() if k != "bus")
    priv = tot - mix["bus"]
    for k, tv in TARGET_MIX.items():
        if k == "bus":  # buýt chạy theo tuyến OSM, không thuộc nhu cầu tư nhân -> chỉ báo cáo
            L.append(f"| bus | {100 * mix[k] / tot:.1f} (của tổng) | 0.7 | không tính vào dung sai |")
            continue
        m, tv = 100 * mix[k] / priv, 100 * tv / priv_t   # cơ cấu xe tư nhân, mục tiêu chia lại phần buýt
        ok &= abs(m - tv) <= cal["mix_tol_pct"]
        L.append(f"| {k} | {m:.1f} | {tv:.1f} | {m - tv:+.1f} |")
    L += ["", f"**Tổng: {'ĐẠT' if ok else 'CHƯA ĐẠT'}** (teleport<{cal['teleport_max_pct']}%, cắt>=80%, cơ cấu lệch<={cal['mix_tol_pct']} điểm)"]
    text = "\n".join(L)
    print(text)
    if a.out:
        open(a.out, "w", encoding="utf-8").write(text + "\n")


if __name__ == "__main__":
    main()

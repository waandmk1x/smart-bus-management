"""Dựng kịch bản SUMO từ OSM (chạy lại được từ đầu): netconvert -> buýt -> nhu cầu -> freeflow.json.
Dùng: python build-scenario.py [--demand-only] [--no-freeflow]. OSM lấy từ scenario/caugiay.osm.xml.gz,
chỉ tải (mirror Overpass) khi file thiếu."""
import argparse
import gzip
import importlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

cfg = importlib.import_module("scenario-config")
flows = importlib.import_module("scenario-flows")
S = cfg.SCEN
BBOX = "21.0240,105.7720,21.0460,105.8000"  # S,W,N,E
OVERPASS = "https://maps.mail.ru/osm/tools/overpass/api/interpreter"
KEEP = ("highway.motorway,highway.motorway_link,highway.trunk,highway.trunk_link,highway.primary,"
        "highway.primary_link,highway.secondary,highway.secondary_link,highway.tertiary,highway.tertiary_link,"
        "highway.residential,highway.unclassified,highway.living_street")


def run(cmd, cwd=None):
    print("$", " ".join(cmd)[:160])
    subprocess.run(cmd, check=True, cwd=cwd)


def fetch_osm(path):
    if os.path.exists(path):
        return
    q = f'[out:xml][timeout:180];(node({BBOX});way({BBOX});relation({BBOX}););out meta;>;out meta qt;'
    req = urllib.request.Request(OVERPASS, urllib.parse.urlencode({"data": q}).encode(),
                                 headers={"User-Agent": "sumo-scenario-builder/1.0"})
    with urllib.request.urlopen(req, timeout=300) as r, gzip.open(path, "wb") as f:
        shutil.copyfileobj(r, f)


def build_network(tmp):
    osm = os.path.join(tmp, "caugiay.osm.xml")
    fetch_osm(os.path.join(S, "caugiay.osm.xml.gz"))
    with gzip.open(os.path.join(S, "caugiay.osm.xml.gz"), "rb") as src, open(osm, "wb") as dst:
        shutil.copyfileobj(src, dst)
    run(["netconvert", "--osm-files", osm, "--output-file", os.path.join(S, "net.net.xml.gz"),
         "--keep-edges.by-type", KEEP, "--geometry.remove", "--ramps.guess", "--junctions.join",
         "--roundabouts.guess", "--edges.join", "--tls.guess-signals", "--tls.discard-simple", "--tls.join",
         "--tls.default-type", "actuated", "--remove-edges.isolated", "--keep-edges.components", "1",
         "--ptstop-output", os.path.join(S, "bus-stops.add.xml"), "--ptline-output", os.path.join(tmp, "ptlines.xml"),
         "--output.street-names", "--no-warnings"])


def build_buses(tmp):
    """ptlines2flows cho từng nhịp (600 s giờ cao điểm, 900 s thấp điểm); bỏ vType trùng + 'until' (không hợp với flow)."""
    ptl = os.path.join(tmp, "ptlines.xml")
    for headway in sorted({p["bus_headway_s"] for p in cfg.load_profile()["profiles"].values()}):
        out = os.path.join(S, f"bus-flows-{headway}.rou.xml")
        run(["python", os.path.join(cfg.SUMO_HOME, "tools", "ptlines2flows.py"), "-n", os.path.join(S, "net.net.xml.gz"),
             "-s", os.path.join(S, "bus-stops.add.xml"), "-l", ptl, "-o", out, "-p", str(headway),
             "-b", "0", "-e", "86400", "--use-osm-routes", "--ignore-errors", "--vtype-prefix", "bus"], cwd=tmp)  # tool ghi file rác vào cwd
        txt = open(out, encoding="utf-8").read()
        txt = re.sub(r'\s*<vType [^>]*/>', "", txt)
        txt = re.sub(r' until="[^"]*"', "", txt)
        open(out, "w", encoding="utf-8").write(txt)
    shutil.copy(ptl, os.path.join(S, "ptlines.xml"))


def build_freeflow(tmp):
    """Chạy 600 s với 5% nhu cầu peak-am, lấy tốc độ TB mỗi edge (m/s -> km/h). Edge không có xe: dùng giới hạn tốc độ."""
    import sumolib
    ed, add = os.path.join(tmp, "edgedata.xml"), os.path.join(tmp, "ed.add.xml")
    open(add, "w").write(f'<additional><edgeData id="e" file="{ed}" freq="600" excludeEmpty="true"/></additional>')
    run(cfg.sumo_args("peak-am", 0.05, {"--end": "600"}, add=[add]))
    net = sumolib.net.readNet(os.path.join(S, "net.net.xml.gz"))
    out = {e.getID(): round(e.getSpeed() * 3.6, 1) for e in net.getEdges()}
    measured = 0
    for ev in ET.parse(ed).getroot().iter("edge"):
        if ev.get("speed") and ev.get("id") in out and float(ev.get("sampledSeconds", 0)) >= 5:
            out[ev.get("id")] = round(float(ev.get("speed")) * 3.6, 1); measured += 1
    json.dump(out, open(os.path.join(S, "freeflow.json"), "w"), separators=(",", ":"))
    print(f"freeflow: {len(out)} edge, {measured} có số đo, còn lại dùng tốc độ giới hạn")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--demand-only", action="store_true")
    ap.add_argument("--no-freeflow", action="store_true")
    a = ap.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        if not a.demand_only:
            build_network(tmp)
            build_buses(tmp)
        flows.build_demand()
        if not (a.demand_only or a.no_freeflow):
            build_freeflow(tmp)

"""Sinh vtypes.add.xml và demand-<profile>.rou.xml từ demand-profile.json (không cần tải lại OSM)."""
import importlib
import os
import sumolib

cfg = importlib.import_module("scenario-config")

# Tham số vType theo plans/reports/researcher-hanoi-traffic-calibration.md bảng 4 (nhiều giá trị là ước lượng)
VTYPES = {
    "motorbike": 'vClass="motorcycle" length="2.0" width="0.7" height="1.4" minGap="1.0" accel="2.0" decel="3.0" '
                 'sigma="0.5" tau="0.8" maxSpeed="16.7" latAlignment="arbitrary" minGapLat="0.15" '
                 'lcSublane="1.0" lcPushy="0.2" speedDev="0.1"',
    "car": 'vClass="passenger" length="4.5" width="1.8" minGap="2.5" accel="2.6" decel="4.5" sigma="0.5" '
           'tau="1.0" maxSpeed="13.9" minGapLat="0.6"',
    "truck": 'vClass="truck" length="7.5" width="2.3" minGap="2.5" accel="1.3" decel="4.0" sigma="0.5" '
             'tau="1.0" maxSpeed="11.1" minGapLat="0.6"',
    "other": 'vClass="bicycle" length="1.8" width="0.6" minGap="0.8" accel="1.2" decel="3.0" '
             'maxSpeed="5.5" latAlignment="right" minGapLat="0.2"',
}
# id "busbus" = tiền tố "bus" của ptlines2flows + loại "bus"
BUS_VTYPE = ('<vType id="busbus" vClass="bus" length="12.0" width="2.5" height="3.2" minGap="3.0" accel="1.0" '
             'decel="3.0" sigma="0.5" tau="1.0" maxSpeed="13.9" minGapLat="0.6" latAlignment="right"/>')


def write_vtypes(mix):
    rows = "\n".join(f'    <vType id="{k}" probability="{mix[k]}" {VTYPES[k]}/>' for k in VTYPES)
    with open(os.path.join(cfg.SCEN, "vtypes.add.xml"), "w", encoding="utf-8") as f:
        f.write(f'<additional>\n  <vTypeDistribution id="mix">\n{rows}\n  </vTypeDistribution>\n  {BUS_VTYPE}\n</additional>\n')


def route_edges(net, flow):
    """Đường ngắn nhất from -> via... -> to (cố định cho cả flow). Lỗi nếu không có đường."""
    pts = [flow["from"], *flow["via"], flow["to"]]
    edges = []
    for a, b in zip(pts, pts[1:]):
        path, _ = net.getOptimalPath(net.getEdge(a), net.getEdge(b), fastest=True, vClass="passenger")
        if not path:
            raise SystemExit(f"flow {flow['id']}: không có đường {a} -> {b}")
        edges += [e.getID() for e in path][1 if edges else 0:]
    return edges


def write_demand(net, prof):
    for name in prof["profiles"]:
        out = [f'<routes>']
        for fl in prof["flows"]:
            out.append(f'  <route id="r-{fl["id"]}" edges="{" ".join(route_edges(net, fl))}"/>')
            out.append(f'  <flow id="{fl["id"]}" type="mix" route="r-{fl["id"]}" begin="0" end="86400" '
                       f'vehsPerHour="{cfg.flow_veh_h(fl, name, prof)}" departLane="best" departSpeed="max"/>')
        out.append("</routes>")
        with open(os.path.join(cfg.SCEN, f"demand-{name}.rou.xml"), "w", encoding="utf-8") as f:
            f.write("\n".join(out) + "\n")


def build_demand():
    prof = cfg.load_profile()
    net = sumolib.net.readNet(os.path.join(cfg.SCEN, "net.net.xml.gz"))
    write_vtypes(prof["vtype_mix"])
    write_demand(net, prof)
    print("demand: ", len(prof["flows"]), "flows x", len(prof["profiles"]), "hồ sơ")

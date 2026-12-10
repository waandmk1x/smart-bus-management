"""Hằng số + hàm dùng chung: đường dẫn kịch bản, hồ sơ nhu cầu, tham số SUMO, phân loại xe."""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# có thể trỏ sang thư mục/hồ sơ khác để thử biến thể hiệu chỉnh song song
SCEN = os.environ.get("SIM_SCENARIO_DIR", os.path.join(HERE, "scenario"))
PROFILE_FILE = os.environ.get("SIM_DEMAND_PROFILE", os.path.join(HERE, "demand-profile.json"))
SUMO_HOME = os.environ.get("SUMO_HOME", "/usr/local/lib/python3.11/site-packages/sumo")
sys.path.append(os.path.join(SUMO_HOME, "tools"))

# vType id trong vtypes.add.xml -> mã loại xe trong hợp đồng Kafka
CLASS_CODE = {"motorbike": "moto", "car": "car", "truck": "truck", "busbus": "bus"}


def load_profile():
    with open(PROFILE_FILE, encoding="utf-8") as f:
        return json.load(f)


def flow_veh_h(flow, profile_name, prof):
    """Xe/giờ thực đưa vào SUMO = ref_veh_h x k x demand_factor của hồ sơ."""
    return round(flow["ref_veh_h"][profile_name] * flow["k"] * prof["profiles"][profile_name]["demand_factor"])


def vehicle_class(type_id):
    return CLASS_CODE.get(type_id, "other")


def sumo_args(profile, scale=1.0, extra=None, add=()):
    """Dòng lệnh sumo/libsumo cho 1 hồ sơ. extra = {"--opt": "giá trị"} ghi đè mặc định; add = file additional thêm.
    Cờ va chạm/teleport lấy từ hiệu chỉnh (xem README)."""
    headway = load_profile()["profiles"][profile]["bus_headway_s"]
    j = lambda names: ",".join(os.path.join(SCEN, f) for f in names)
    opt = {"-n": os.path.join(SCEN, "net.net.xml.gz"),
           "-a": ",".join([j(["vtypes.add.xml", "bus-stops.add.xml"]), *add]),
           "-r": j([f"bus-flows-{headway}.rou.xml", f"demand-{profile}.rou.xml"]),
           "--step-length": "1", "--scale": str(scale), "--lateral-resolution": "0.7",
           "--collision.action": "warn", "--collision.mingap-factor": "0",
           "--time-to-teleport": "300", "--max-depart-delay": "300", "--seed": "42", "--end": "86400"}
    opt.update(extra or {})
    flags = ["--no-step-log", "--no-warnings", "--ignore-route-errors"]
    return ["sumo"] + [x for kv in opt.items() for x in kv] + flags


def apply_scale(scale):
    """Đặt scale nhu cầu cho xe thường; buýt đi theo tuyến/giãn cách nên bù ngược (SUMO --scale cũng nhân cả buýt)."""
    import libsumo
    libsumo.simulation.setScale(scale)
    libsumo.vehicletype.setScale("busbus", 1.0 / scale)

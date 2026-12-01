"""Tính chỉ số giao thông 1 đoạn: mật độ, tốc độ, LOS (A-F theo tốc độ / tốc độ tự do)."""
DEFAULT_FREE_FLOW_KMH = 50.0  # ponytail: đoạn thiếu free_flow_kmh dùng 50 km/h; nên nạp đủ khi seed
_LEVELS = ((0.85, "A"), (0.67, "B"), (0.50, "C"), (0.40, "D"), (0.30, "E"))


def los(speed_kmh, free_flow_kmh):
    r = speed_kmh / (free_flow_kmh or DEFAULT_FREE_FLOW_KMH)
    for threshold, letter in _LEVELS:
        if r >= threshold:
            return letter
    return "F"


def metrics(count, avg_speed_ms, window_s, seg):
    """seg = (segment_id, length_km, lanes, free_flow_kmh). Trả (vehicles, density, speed_kmh, los).
    Mỗi xe phát 1 bản ghi/giây nên số bản ghi / độ dài cửa sổ = số xe trung bình trên đoạn."""
    _, length_km, lanes, free_flow = seg
    vehicles = count / window_s
    speed = min((avg_speed_ms or 0.0) * 3.6, 999.9)
    density = min(vehicles / (length_km * lanes), 99999.9)
    return round(vehicles, 1), round(density, 1), round(speed, 1), los(speed, free_flow)

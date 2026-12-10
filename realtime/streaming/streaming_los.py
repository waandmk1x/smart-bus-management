"""Mức độ ùn tắc của 1 đoạn đường theo hợp đồng: r = tốc độ TB / tốc độ giới hạn (ROAD.speed_limit)."""
DEFAULT_SPEED_LIMIT = 50.0  # ROAD.speed_limit NULL thì dùng 50 km/h
_LEVELS = ((0.5, "smooth"), (0.3, "moderate"), (0.15, "heavy"))  # r >= ngưỡng; thấp hơn nữa là 'blocked'


def congestion_level(avg_speed_kmh, speed_limit):
    r = avg_speed_kmh / (speed_limit or DEFAULT_SPEED_LIMIT)
    for threshold, level in _LEVELS:
        if r >= threshold:
            return level
    return "blocked"

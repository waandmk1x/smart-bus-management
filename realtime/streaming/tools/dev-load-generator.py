"""Phát message giả đúng hợp đồng ra stdout dạng 'key|json' để đưa vào kafka-console-producer.
Dùng thử job trên topic dev.* (KHÔNG dùng cho topic thật). Ví dụ:
  python3 dev-load-generator.py snapshot 8000 120 | docker exec -i <kafka> /opt/kafka/bin/kafka-console-producer.sh \
     --bootstrap-server kafka:19092 --topic dev.traffic.vehicle.snapshot --property parse.key=true --property key.separator='|' \
     --producer-property linger.ms=20 --producer-property compression.type=lz4
  mode: snapshot <số xe> <giây> | gps <số xe buýt> <giây> | scan <lượt/giây> <giây>"""
import json
import random
import sys
import time

mode, n, secs = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
EDGES, BUSES = 2000, 20
now_ms = lambda: int(time.time() * 1000)
out = sys.stdout
veh = [(f"car.{i}", f"e{1 + i % EDGES}", random.choice(["moto", "moto", "car", "truck", "bus"])) for i in range(n)]
end = time.time() + secs
tick = 0
while time.time() < end:
    t0 = time.time()
    if mode == "snapshot":
        for v, e, c in veh:
            out.write(f'{v}|{{"v":"{v}","e":"{e}","p":{random.random()*100:.1f},"s":{random.uniform(0, 14):.1f},"c":"{c}","ts":{now_ms()}}}\n')
    elif mode == "gps" and tick % 5 == 0:
        for b in range(1, BUSES + 1):
            d = {"bus_id": b, "trip_id": b, "ts": now_ms(), "lat": 21.03 + random.random() / 50, "lon": 105.78 + random.random() / 50,
                 "speed_kmh": random.uniform(0, 40), "heading": random.randint(0, 359),
                 "segment_id": None, "next_stop_id": None, "eta_seconds": random.randint(30, 600)}
            if tick % 25 == 0 and b <= 4:  # dòng lỗi: bus lạ (FK), tọa độ ngoài miền, giờ tương lai, thiếu lat
                d.update([{"bus_id": 9999}, {"lat": 200}, {"ts": d["ts"] + 3_600_000}, {"lat": None}][b - 1])
            out.write(f"{d['bus_id']}|{json.dumps(d)}\n")
    elif mode == "scan":
        for _ in range(n):
            d = {"code": f"tk{random.randint(1, 260)}", "bus_id": random.randint(1, BUSES), "trip_id": None,
                 "stop_id": random.randint(1, 3), "ts": now_ms()}
            out.write(f"{d['bus_id']}|{json.dumps(d)}\n")
    out.flush()
    tick += 1
    time.sleep(max(0, 1 - (time.time() - t0)))

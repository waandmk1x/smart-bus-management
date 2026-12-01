# Mô phỏng giao thông SUMO -> Kafka (Cầu Giấy - Xuân Thủy)

Dựng kịch bản SUMO đã hiệu chỉnh cho khu vực bbox (S 21.0240, W 105.7720, N 21.0460, E 105.8000), seed DB, rồi chạy mô phỏng
theo nhịp thời gian thật và phát dữ liệu lên Kafka. Chạy trong container (`simulator` của `realtime/docker-compose.yml`).

## Nguồn dữ liệu và giới hạn (đọc trước khi dùng số liệu)
- Mạng đường, trạm và tuyến buýt: OpenStreetMap (tải qua mirror Overpass, đã commit `scenario/caugiay.osm.xml.gz`). Một số tuyến chỉ đi qua bbox một đoạn.
- Nhu cầu giao thông: ước lượng từ `plans/reports/researcher-hanoi-traffic-calibration.md`, chưa đo thực. Đã giảm so với số liệu tài liệu
  (xem `demand-profile.json` và `plans/reports/calibration-run-*.md`) vì mạng SUMO không thông nổi 14.000 xe/h.
- Hành khách, vé, lượt quẹt vé là **dữ liệu sinh giả lập** (Poisson theo hồ sơ), không phải dữ liệu thật. Pool xe `SIM-0001..0300` là xe giả lập, 5.000 vé tháng + 100 vé unpaid/cancelled là vé sinh ngẫu nhiên.

## Cách chạy
```bash
cd realtime && cp .env.example .env        # đổi mật khẩu
docker compose up -d --build simulator     # seed DB nếu trống, warm-up, rồi phát Kafka
docker compose logs -f simulator           # log mỗi 10 s: xe, bước, lag_s, msg/s theo topic, số buýt
docker compose stop simulator              # SIGTERM: flush Kafka, đóng trip running
```
Biến môi trường: `SIM_PROFILE` (peak-am|peak-pm|offpeak), `SIM_SCALE` (hệ số nhu cầu xe thường, mặc định 1.0; buýt không bị nhân),
`SIM_SPEED` (1.0 = realtime), `SIM_WARMUP_S` (900), `SIM_MAX_VEHICLES` (2500, trần số xe trong mạng), cùng `DB_*`, `KAFKA_BOOTSTRAP`.

Chạy tay trong container: `python run-simulation.py --profile offpeak --scale 0.5 --warmup 300 --duration 600` (`--dry` = không Kafka/DB, đo step time).

## Dựng lại kịch bản và hiệu chỉnh
```bash
python build-scenario.py                  # OSM -> net, buýt, nhu cầu, freeflow.json (idempotent)
python build-scenario.py --demand-only    # chỉ sinh lại demand-*.rou.xml + vtypes sau khi sửa demand-profile.json
python calibrate.py --profile peak-am     # warm-up + đo 15 phút, in bảng đo vs mục tiêu
python seed-database.py                   # seed thủ công (idempotent; run-simulation tự seed khi road_segment trống)
```
Docker cục bộ nhanh: `docker build --build-arg BASE_IMAGE=sbm-python-sim:base -t sbm-simulator:dev .`

## Cấu trúc
| File | Việc |
|---|---|
| `scenario/` | net, vtypes, trạm, tuyến buýt (nhịp 600/900 s), nhu cầu theo hồ sơ, `freeflow.json` (đã sinh, đã commit) |
| `demand-profile.json` | flow theo trục: `ref_veh_h` (tài liệu) x `k` (hiệu chỉnh) x `demand_factor` của hồ sơ; ngưỡng hiệu chỉnh |
| `scenario-config.py`, `scenario-flows.py`, `build-scenario.py`, `calibrate.py` | dựng + hiệu chỉnh |
| `seed-database.py`, `sim-db.py` | seed DB (road_segment, bus_stop, route, route_stop, bus, ticket) |
| `run-simulation.py` | vòng chính: pacing 1 s, warm-up, giảm tải tự động, snapshot |
| `sim-kafka-producer.py`, `sim-bus-lifecycle.py`, `sim-ticket-generator.py` | producer, vòng đời buýt/GPS/trip, quẹt vé |

## Hợp đồng message (không đổi)
- `traffic.vehicle.snapshot` (key = id xe): `{"v","e","p","s"(m/s),"c"(moto|car|truck|bus|other),"ts"}`, mỗi xe 1 bản ghi/giây mô phỏng, bỏ xe ở edge nội bộ nút giao (id bắt đầu `:`; ~10% xe tại mọi thời điểm).
- `bus.gps` (key = bus_id): 5 s/lần/xe. `bus.ticket.scan`: `code,bus_id,trip_id,route_id,stop_id,ts`. `ts` = epoch ms đồng hồ thật.

## Ghi chú vận hành
- DB: mỗi buýt xuất bến lấy 1 bus từ pool (INSERT `trip` running), tới đích UPDATE completed và trả pool; thoát sạch thì trip còn chạy chuyển `cancelled`; khởi động đóng mọi trip running cũ của pool.
- `bus_stop` không có cột mã ngoài nên id busStop SUMO lưu ở `address` dạng `sumo:<id>`.
- Giảm tải tự động: bước > 0,8 s hoặc số xe > `SIM_MAX_VEHICLES` liên tiếp 10 lần thì giảm scale 10% (>= 0,3), nhẹ lại thì tăng dần về scale gốc. Lag > 10 s (host/VM đóng băng) thì bỏ nợ thời gian (`lag_resync`) thay vì phát dồn.
- Giờ cao điểm nhu cầu hơi vượt thông lượng bền vững nên số xe tăng dần (đo: 1.450 -> 2.300 xe sau 25 phút); trần `SIM_MAX_VEHICLES` giữ mạng khỏi tắc cứng khi chạy nhiều giờ.
- Kết quả hiệu chỉnh gắn với seed 42 và mạng chạy gần ngưỡng bão hòa; đổi nhu cầu/seed có thể gây tắc cứng, chạy lại `calibrate.py` sau mỗi thay đổi.

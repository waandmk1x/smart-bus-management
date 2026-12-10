# Mô phỏng giao thông SUMO -> Kafka (Cầu Giấy - Xuân Thủy)

Dựng kịch bản SUMO đã hiệu chỉnh cho khu vực bbox (S 21.0240, W 105.7720, N 21.0460, E 105.8000), seed DB, rồi chạy mô phỏng
theo nhịp thời gian thật và phát dữ liệu lên Kafka. Chạy trong container (`simulator` của `realtime/docker-compose.yml`).

## Nguồn dữ liệu và giới hạn (đọc trước khi dùng số liệu)
- Mạng đường, trạm và tuyến buýt: OpenStreetMap (tải qua mirror Overpass, đã commit `scenario/caugiay.osm.xml.gz`). Một số tuyến chỉ đi qua bbox một đoạn.
- Nhu cầu giao thông: ước lượng từ `plans/reports/researcher-hanoi-traffic-calibration.md`, chưa đo thực. Đã giảm so với số liệu tài liệu
  (xem `demand-profile.json` và `plans/reports/calibration-run-*.md`) vì mạng SUMO không thông nổi 14.000 xe/h.
- Hành khách, vé, lượt quẹt vé là **dữ liệu sinh giả lập** (Poisson theo hồ sơ), không phải dữ liệu thật. Pool 250 xe (biển `29B-1xx.xx`, `validator_id` = `SIM-VAL-xxxx`), 250 tài xế (`license_number` = `SIM-xxxx`), 200 hành khách (`sim_hanhkhach_xxxx`) và khoảng 10.560 vé (mã `TM/TR/TL/TE/TI/TN` + 6 chữ số; `TR` là vé tháng theo 1 tuyến) là dữ liệu sinh.

## Cách chạy
```bash
cd realtime && cp .env.example .env        # đổi mật khẩu
docker compose up -d --build simulator     # seed DB nếu trống, warm-up, rồi phát Kafka
docker compose logs -f simulator           # log mỗi 10 s: xe, bước, lag_s, msg/s theo topic, số buýt
docker compose stop simulator              # SIGTERM: flush Kafka, đóng chuyến đang chạy ('completed') / chưa chạy ('inactive')
```
Biến môi trường: `SIM_PROFILE` (peak-am|peak-pm|offpeak), `SIM_SCALE` (hệ số nhu cầu xe thường, mặc định 1.0; buýt không bị nhân),
`SIM_SPEED` (phải = 1.0: ts là giờ thật, mật độ chỉ đúng ở tốc độ thực), `SIM_WARMUP_S` (900), `SIM_MAX_VEHICLES` (2500, trần số xe trong mạng), cùng `DB_*`, `KAFKA_BOOTSTRAP`.

Chạy tay trong container: `python run-simulation.py --profile offpeak --scale 0.5 --warmup 300 --duration 600` (`--dry` = không Kafka/DB, đo step time).

## Dựng lại kịch bản và hiệu chỉnh
```bash
python build-scenario.py                  # OSM -> net, buýt, nhu cầu, freeflow.json (idempotent)
python build-scenario.py --demand-only    # chỉ sinh lại demand-*.rou.xml + vtypes sau khi sửa demand-profile.json
python calibrate.py --profile peak-am     # warm-up + đo 15 phút, in bảng đo vs mục tiêu
python seed-database.py                   # seed thủ công (idempotent; run-simulation tự seed mỗi lần khởi động)
```
Docker cục bộ nhanh: `docker build --build-arg BASE_IMAGE=sbm-python-sim:base -t sbm-simulator:dev .`

## Cấu trúc
| File | Việc |
|---|---|
| `scenario/` | net, vtypes, trạm, tuyến buýt (nhịp 600/900 s), nhu cầu theo hồ sơ, `freeflow.json` (đã sinh, đã commit) |
| `demand-profile.json` | flow theo trục: `ref_veh_h` (tài liệu) x `k` (hiệu chỉnh) x `demand_factor` của hồ sơ; ngưỡng hiệu chỉnh |
| `scenario-config.py`, `scenario-flows.py`, `build-scenario.py`, `calibrate.py` | dựng + hiệu chỉnh |
| `seed-database.py`, `seed-network.py`, `seed-fleet-tickets.py`, `sim-db.py` | seed DB schema 20 bảng: ROAD, SEGMENT, STOP, ROUTE, ROUTE_STOP, BUS, DRIVER, APP_USER, PASSENGER, TICKET |
| `run-simulation.py` | vòng chính: pacing 1 s, warm-up, giảm tải tự động, snapshot |
| `sim-trip-planner.py` | tạo TRIP trước giờ xuất bến 30 phút, gán bus/tài xế rảnh, ghi actual_dep/arr, hàng đợi UPDATE chịu lỗi DB |
| `sim-bus-lifecycle.py`, `sim-ticket-generator.py`, `sim-kafka-producer.py` | GPS, quẹt vé lên (tap_in) / xuống (tap_out), producer |

## Hợp đồng message
- `traffic.vehicle.snapshot` (key = id xe): `{"v","e","p","s"(m/s),"c"(moto|car|truck|bus|other),"ts"}`, mỗi xe 1 bản ghi/giây, bỏ xe ở edge nội bộ nút giao (id bắt đầu `:`).
- `bus.gps` (key = bus_id, 5 s/lần/xe): `{"bus_id","trip_id","segment_id","next_stop_id","lat","lon","speed_kmh","heading"(0-359),"eta_seconds","ts"}`.
  `segment_id`/`next_stop_id` là id DB (tra qua `external_ref`); edge nội bộ `:...` giữ đoạn gần nhất đã biết; `eta_seconds` = quãng đường lái tới trạm kế / max(tốc độ, 3 m/s).
- `bus.ticket.scan`: `{"code","bus_id","trip_id","stop_id","type","ts"}`, `type` là `tap_in` hoặc `tap_out`. Lên xe: mã lấy từ TICKET đã seed (đa số hợp lệ, ít hết hạn/inactive/hết lượt/sai tuyến, ~2% mã không tồn tại); chỉ mã hợp lệ mới thành khách trên xe, khách trên xe <= seating + standing. Xuống xe: ~25% khách mỗi trạm, trạm cuối xuống hết, 3% quên quẹt.
- `ts` = epoch ms đồng hồ thật.

## Ghi chú vận hành
- Chuyến: TRIP tạo trước giờ xuất bến 30 phút (status `active`, actual_* NULL, bus + tài xế gán sẵn, chọn bus/tài xế rảnh theo cửa sổ thời gian dự kiến). Xe SUMO xuất bến thì ghi `actual_dep_time` (bus/tài xế vẫn bận do chuyến trước chạy quá giờ thì đổi sang người rảnh); hết tuyến ghi `actual_arr_time` + `completed` sau 30 s (trigger chốt vé quên quẹt xuống). Kế hoạch quá 15 phút mà xe không xuất bến (SUMO bỏ vì kẹt) thì `inactive` không có actual. Khởi động/thoát: đóng mọi chuyến `active` chưa kết thúc của pool mô phỏng.
- DB chết: mô phỏng vẫn chạy, Kafka vẫn phát; UPDATE chuyến xếp hàng theo thứ tự (tối đa 5.000) và đồng bộ lại khi DB sống; ngắt mạch 30 s trong `sim-db.py`.
- Vé lượt (`TL`) mỗi mã phát 1 lần rồi cạn dần (3.000 vé, ~4% lượt quẹt); chạy lâu thì reseed không bù vé đã dùng (xóa DB hoặc UPDATE `rides_used=0`, `status='active'` để dùng lại).
- Giảm tải tự động: bước > 0,8 s hoặc số xe > `SIM_MAX_VEHICLES` liên tiếp 10 lần thì giảm scale 10% (>= 0,3), nhẹ lại thì tăng dần về scale gốc. Lag > 10 s (host/VM đóng băng) thì bỏ nợ thời gian (`lag_resync`) thay vì phát dồn.
- Giờ cao điểm nhu cầu hơi vượt thông lượng bền vững nên số xe tăng dần (đo: 1.450 -> 2.300 xe sau 25 phút); trần `SIM_MAX_VEHICLES` giữ mạng khỏi tắc cứng khi chạy nhiều giờ.
- Kết quả hiệu chỉnh gắn với seed 42 và mạng chạy gần ngưỡng bão hòa; đổi nhu cầu/seed có thể gây tắc cứng, chạy lại `calibrate.py` sau mỗi thay đổi.

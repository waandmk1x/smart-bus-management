# Phase 02 - Kịch bản SUMO, hiệu chỉnh, seed DB

## Context Links
- plans/reports/researcher-hanoi-traffic-calibration.md (cơ cấu xe, lưu lượng, vType, LOS)
- Dữ liệu mẫu đã chạy: scratchpad/osm/caugiay.osm.xml, scratchpad/netprobe/ (net, ptlines, ptstops)
- Dockerfile mẫu: scratchpad/sim-base/Dockerfile

## Overview
Priority P1. Status pending. Sinh net + nhu cầu + buýt, hiệu chỉnh tới khi tốc độ/mật độ khớp báo cáo, rồi seed DB. Commit file đã sinh.

## Key Insights (từ thử nghiệm thật)
- 900 s mô phỏng chạy 33 s thật (~27x) với ~2.500 xe, lateral-resolution 0,7: CPU không phải nút cổ chai; có thể tăng demand, scale 1,0 là mục tiêu.
- randomTrips rải đều: tốc độ TB 27-28 km/h, quá thoáng; 12.271 teleport, 12.091 do collision (sublane + xe máy) -> `--collision.action warn --collision.mingap-factor 0` (và `--time-to-teleport 300`).
- ptlines2flows tự đặt vType `busbus` (prefix "bus" + type) -> khai vType trùng id `busbus` để chỉnh xe buýt.
- Net: 1.262 edge, 20 TLS, 105 busStop, 114 ptLine (nhiều tuyến chỉ đi qua bbox một đoạn).

## Requirements
- Cơ cấu xe: xe máy 85, ô tô 12 (gồm taxi), tải 1,2, buýt 0,7 (buýt theo tuyến, phần còn lại chia lại).
- Nhu cầu theo trục chính bằng `<flow>` biên->biên, không randomTrips. Hồ sơ: peak-am (Xuân Thủy vào ~14.000 xe/h, trục khác 50-70%, ra ~8.000), peak-pm (~85%), offpeak (~45%).
- Mục tiêu hiệu chỉnh sau warm-up, cửa sổ 15 phút: tốc độ TB (trọng số xe) Xuân Thủy/Cầu Giấy giờ cao điểm 6-16 km/h; offpeak >= 20 km/h; lưu lượng đo tại cắt Xuân Thủy hướng vào >= 80% yêu cầu (không ùn ứ chèn quá mức ở cổng vào); cơ cấu đo được lệch <= 3 điểm % so với mục tiêu; teleport < 1% xe.
- Tham số vType theo báo cáo bảng 4 (xe máy length 2, width 0,7, minGap 1, tau 0,8, latAlignment arbitrary, minGapLat 0,15, maxSpeed 16,7).

## Architecture
`build-scenario.py` (OSM -> netconvert (lệnh đã xác minh) -> ptlines2flows -> flows theo hồ sơ -> `freeflow.json` đo bằng chạy 10 phút demand 5% lấy tốc độ TB mỗi edge, thiếu thì dùng tốc độ giới hạn). Đầu ra commit tại `realtime/simulation/scenario/`: `net.net.xml.gz`, `vtypes.add.xml`, `bus-stops.add.xml`, `bus-flows.rou.xml`, `demand-<profile>.rou.xml`, `freeflow.json`, `scenario.sumocfg`. Tham số demand gom 1 file `demand-profile.json` (trục, hướng, veh/h, giờ) để chỉnh không cần code.
Vòng lặp `calibrate.py`: chạy libsumo headless không Kafka 15-30 phút mô phỏng, xuất edgeData + tripinfo, in bảng đo vs mục tiêu, người chỉnh `demand-profile.json` (hoặc hệ số `--scale`).
`seed-database.py` (idempotent): road_segment (hình học qua sumolib.convertXY2LonLat, tên đường, freeflow), bus_stop từ busStop, route + route_stop từ ptLine (mỗi ptLine = 1 route outbound; code = ref, trùng thì ref-2), pool `bus` SIM-0001..0300 (validator_device_id riêng), vé: 5.000 vé tháng paid liên tuyến (max_rides NULL) mã hex ngẫu nhiên + 100 vé unpaid/cancelled để có kết quả từ chối.

## Related Code Files
Tạo: `realtime/simulation/Dockerfile` (từ sbm-python-sim:base, COPY code), `build-scenario.py`, `calibrate.py`, `seed-database.py`, `demand-profile.json`, `scenario/*`, `requirements.txt`. Mỗi .py < 200 dòng, chia module nhỏ nếu vượt (vd `scenario-osm-network.py`).

## Implementation Steps
1. Dockerfile simulation; build với `docker build`, smoke `sumo --version`.
2. build-scenario: tải OSM qua mirror maps.mail.ru với User-Agent chung (chỉ khi thiếu file), netconvert, ptlines2flows -p theo headway cấu hình (peak 600 s, offpeak 900 s).
3. Viết flows theo trục từ demand-profile.json; vType + collision flags trong sumocfg.
4. freeflow.json.
5. calibrate: lặp chỉnh tới khi đạt mục tiêu; lưu bảng kết quả vào `plans/.../reports/calibration-run-N.md`.
6. seed-database; kiểm tra số dòng và 1 truy vấn join route-route_stop-bus_stop.

## Todo List
- [ ] Dockerfile + build
- [ ] build-scenario chạy lại được từ đầu (idempotent)
- [ ] vType + collision flags; teleport < 1%
- [ ] calibrate đạt 4 tiêu chí
- [ ] seed-database idempotent (chạy 2 lần không nhân đôi)

## Success Criteria
- Số đo trong calibration report nằm trong dải ở mục Requirements, peak-am và offpeak.
- Benchmark: >= 5x realtime ở scale 1,0 (đủ dư cho warm-up nhanh và đồng hồ 1 s).
- seed: road_segment = số edge giữ lại; route/bus_stop khớp ptLine/busStop.

## Risk Assessment
- Demand 14.000 xe/h vượt công suất: ùn ở cổng vào -> đo insertion backlog, chấp nhận <= 20%; giảm bằng `--scale`.
- Tuyến buýt OSM thiếu/ sai: chấp nhận, ghi rõ nguồn là OSM.
- Mirror Overpass lỗi: đã có file OSM commit.

## Security Considerations
- Không gửi thông tin cá nhân khi tải OSM. Mã vé sinh bằng `secrets.token_hex(16)`. Seed ghi bằng sim_writer.

## Next Steps
Phase 03 dùng scenario + seed; phase 05 dùng road_segment.

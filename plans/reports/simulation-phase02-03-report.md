# Báo cáo phase 02 + 03 (kịch bản SUMO, seed DB, simulator Kafka)

Ngày 2026-12-01. Mã: `realtime/simulation/` (README.md có hướng dẫn). Hiệu chỉnh: `calibration-run-1.md`, `calibration-run-2.md`.

## Cách chạy
`cd realtime && docker compose up -d --build simulator` (mặc định peak-am, scale 1.0, warm-up 900 s ~35 s thật). Tự seed nếu DB trống (idempotent), đóng trip `running` kẹt khi khởi động, SIGTERM thì flush Kafka và hủy trip đang chạy.

## Số liệu hiệu chỉnh cuối (calibrate.py, warm-up 900 + đo 900 s, seed 42)
| | peak-am | peak-pm | offpeak |
|---|---|---|---|
| Xuân Thủy km/h (mục tiêu 6-16 / >=20) | 7,8 | 8,0 | 24,7 |
| Cầu Giấy km/h | 15,4 | 12,5 | 31,3 |
| Xe đồng thời TB / max | 1.693 / 1.912 | 1.648 / 1.849 | 550 / 600 |
| Teleport | 0,16% | 0,34% | 0,30% |
| Thông lượng cắt Xuân Thủy / yêu cầu | 97% | 88% | 118% |
| Step time TB (máy rảnh) | 49 ms | 56 ms | 11 ms |
Cơ cấu xe tư nhân lệch <= 3 điểm (chia lại phần buýt); buýt ~3% tổng xe (82 tuyến OSM, không chỉnh theo nhu cầu). Tốc độ mô phỏng 25-27x realtime khi máy rảnh.

## Chạy thật end-to-end (compose, streaming + dashboard đang chạy, ~5 phút sau warm-up)
- Xe đồng thời 1.450-1.580; snapshot 1.300-1.430 xe/giây (xe ở edge nội bộ nút giao bị bỏ theo hợp đồng nên ~90% tổng xe, tức 100% xe hợp lệ).
- Kafka (chênh offset 116 s): snapshot 1.400 msg/s, bus.gps 15,4 msg/s (~số buýt/5), bus.ticket.scan 1,1 msg/s.
- Step 58-65 ms (max < 130 ms), lag_s = 0,00, CPU container 6-13% của 1 core, RAM 124 MiB.
- DB tăng: gps_record 62.581 -> 64.582 (+1.900 trong ~2 phút), ticket_scan_record 5.023 -> 5.168, ridership_stats 1.784 -> 1.836, traffic_segment_live 451 dòng cập nhật mỗi giây; trip running 71-83 (mỗi xe tối đa 1, ràng buộc UNIQUE).
- Tốc độ đo từ traffic_segment_live: Xuân Thủy 13,9 km/h, Cầu Giấy 13,4 km/h. Dashboard `/api/kpi` trả 1.455 xe, 220 đoạn, tốc độ TB 15,4; `/api/buses` có vị trí buýt.

## Seed DB (sim_writer)
road_segment 1.262; bus_stop 105; route 82; route_stop 403; bus 300 (SIM-0001..0300); ticket 5.100 (5.000 paid liên tuyến + 50 unpaid + 50 cancelled). Chạy 2 lần không đổi số dòng.

## Lệch so với plan, việc còn mở
1. **Nhu cầu hạ mạnh so với tài liệu**: Xuân Thủy vào 14.000 xe/h làm SUMO tắc cứng (cổng vào chỉ qua <10%). Mạng thông ~1.500-2.500 xe/h mỗi hướng nút; dùng `ref_veh_h x k` (k 0,02-0,38), Xuân Thủy vào ~1.500 xe/h. offpeak thêm demand_factor 0,6. Msg/s thực ~1.400 thay vì dự kiến 3.000-6.000.
2. Kết quả nhạy với seed/nhu cầu (gần ngưỡng bão hòa): đổi k nhỏ có thể sập thông lượng. Chạy lại `calibrate.py` sau mỗi thay đổi.
3. Số xe tăng dần khi chạy dài (đo 1.450 -> 2.300 sau ~25 phút ở lần chạy trước); thêm trần `SIM_MAX_VEHICLES` (2500) giảm scale tự động. Cơ chế này mới chỉ chạy qua đường code, chưa thấy kích hoạt trong 5 phút; chưa chạy 30 phút bản cuối (theo yêu cầu điều phối).
4. Lần chạy 30 phút trước bị host/VM đóng băng ~29 phút (load 64, docker CLI treo) làm lag vọt; đã thêm `lag_resync` (lag > 10 s thì bỏ nợ thời gian). Chưa đo lại lag 30 phút sạch.
5. `scenario.sumocfg` không tạo; tham số sumo do `scenario-config.py` dựng (YAGNI). `--scale` của SUMO nhân cả buýt nên bù bằng `vehicletype.setScale("busbus", 1/scale)`.
6. `bus_stop` không có cột mã ngoài: id busStop SUMO lưu ở `address` = `sumo:<id>`. Đề nghị thêm cột `external_id` nếu muốn sạch.
7. Một số đường phụ tắc cục bộ (vd Phố Trần Quốc Vượng 1,1 km/h, Trần Đăng Ninh LOS F) do nhu cầu rẽ; chưa chỉnh. Nút Hồ Tùng Mậu x Phạm Hùng deadlock nếu tăng flow rẽ cắt nhau.
8. Buýt OSM: tuyến chỉ đi qua bbox một đoạn nên chuyến ngắn (TB ~1,5 phút); ETA trip = thời gian tự do x1,3 + dừng trạm. Hành khách/vé là dữ liệu sinh giả lập.
9. Không cần sửa docker-compose.yml/schema. Chưa cập nhật file phase trong plans (ngoài phạm vi sở hữu).

## Trạng thái cuối
Simulator đang chạy profile peak-am (container smart-bus-realtime-simulator-1), sẵn sàng nghiệm thu.

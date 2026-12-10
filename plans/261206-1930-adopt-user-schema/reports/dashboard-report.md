# Báo cáo phần Dashboard + công cụ nghiệm thu

## File đã đổi (không commit git)
- `realtime/dashboard/dashboard-queries.py` (viết lại, 120 dòng), `dashboard-server.py` (bỏ `/api/history`), `dashboard.js`, `index.html`, `dashboard.css` (bỏ biến màu LOS).
- `Dockerfile` giữ nguyên. Leaflet 1.9.4 + SRI giữ nguyên.
- `realtime/tools/verify-acceptance.py` (93 dòng) tách thêm 3 module cùng thư mục (mỗi file < 200 dòng, nạp bằng `importlib.import_module("verify-...")`):
  `verify-common.py`, `verify-checks-db.py`, `verify-checks-kafka.py`. Lệnh chạy trong docstring không đổi (đã mount cả thư mục `./tools`).
- Đã xóa mọi tham chiếu `road_segment`, `v_bus_realtime`, `traffic_segment_*`, `ridership_stats`, `bus_live_location`, `geometry_json`.

## Endpoint (chỉ GET, chỉ đọc, DB lỗi -> 503, lỗi khác -> 500, sai đường dẫn -> 404)
| Endpoint | Truy vấn |
|---|---|
| `/api/segments` | SEGMENT JOIN ROAD (đường thẳng start->end, giới hạn tốc độ, số làn), LIMIT 5000, cache 10 phút |
| `/api/traffic` | TRAFFIC_STATUS JOIN SEGMENT, `measured_at >= NOW() - 30 s`; mỗi dòng `[id, avg_speed, level, vehicle_count, mật độ xe/km = vehicle_count/(length_m/1000), active_buses, giờ đo]` |
| `/api/buses` | BUS_STATE JOIN BUS, TRIP, ROUTE, LEFT JOIN STOP; chỉ chuyến đang chạy (`status='active' AND actual_dep_time NOT NULL AND actual_arr_time IS NULL`); `fn_get_crowd_level(passenger_count, bus_id)`; dự báo trạm kế = `MAX(predicted_count)` của dòng CROWD_FORECAST có `predicted_at` mới nhất cho (trip_id, stop_id), kèm nhãn `fn_get_crowd_level(dự báo, bus_id)`; LIMIT 500 |
| `/api/kpi` | phân bố congestion_level, tổng xe, tốc độ TB (trọng số xe), độ trễ `TIMESTAMPDIFF(SECOND, MAX(measured_at), NOW())`, top 5 đoạn nặng nhất, số chuyến đang chạy + số xe `signal_status='online'`, khách lên 5 phút theo tuyến (PASSENGER_LOG JOIN TRIP JOIN ROUTE), kết quả quẹt vé 5 phút (TICKET_SCAN.result) |
| `/`, `/dashboard.js`, `/dashboard.css` | file tĩnh |
Giao diện: màu đoạn đường theo 4 mức (xanh/vàng/cam/đỏ, xám = không có dữ liệu mới), marker bus tô màu theo signal_status (online xanh dương, estimated tím, offline xám), popup đoạn đường và xe đủ các trường yêu cầu. Bỏ biểu đồ lịch sử theo đoạn.

## Công cụ nghiệm thu
- Giao thông: lấy mẫu TRAFFIC_STATUS 6 lần/60 s (`--traffic-window`): tốc độ TB mạng (tham khảo), tốc độ Xuân Thủy + Cầu Giấy (6-16), mật độ Xuân Thủy (tham khảo), lưu lượng q = k·v đoạn bận nhất Xuân Thủy (±25% của 14.000).
- Tỉ lệ xe máy: consume traffic.vehicle.snapshot 12 s, đếm xe phân biệt theo "v" theo loại "c" (85 ± 3 %).
- Độ trễ: traffic = NOW - MAX(measured_at), 30 mẫu (p50<=3, p95<=5); GPS = NOW - BUS_STATE.updated_at xe đang chạy.
- Kafka: thông lượng thêm bus.passenger.count; số xe trên đường = SUM(vehicle_count).
- Toàn vẹn: bus/tài xế > 1 chuyến đang chạy; rides_used > max_rides; PASSENGER_LOG số âm; số VALID so với rides_used.
- Giữ kiểm Spark (log) và dashboard phản hồi. Thiếu confluent_kafka, thiếu KAFKA_BOOTSTRAP hoặc broker không với tới -> SKIP, không crash.

## Kết quả kiểm (MariaDB 10.4 sbm-t-dash-db, schema.sql + dữ liệu mẫu tự chèn, user dash_reader chỉ SELECT + EXECUTE 2 hàm)
- Image build OK, chạy cổng 8095: `/`, `/api/segments|traffic|buses|kpi` đều 200 và đúng số liệu mẫu (đoạn cũ 5 phút bị lọc; chuyến chưa xuất bến và chuyến đã kết thúc bị loại; dự báo trùng lấy MAX 55 của dòng mới nhất, không lấy 20 cũ). `/api/history` giờ 404. Dừng DB -> `/api/kpi` 503, `/` vẫn 200.
- Trình duyệt: không có lỗi console; 4 đường, 2 marker, KPI/chú giải/danh sách điền đúng; popup đường và bus đúng nội dung.
- verify-acceptance chạy trong image sbm-simulator:dev: mọi truy vấn DB chạy được; các FAIL là do dữ liệu mẫu tĩnh (độ trễ, tốc độ) hoặc đúng ý (vé T2 có VALID nhưng rides_used=0 bị bắt). Kafka sai địa chỉ -> SKIP, tổng 53 s, không crash.
- Chưa kiểm: đọc Kafka thật (đo tỉ lệ xe máy, thông lượng) vì không có broker riêng; cần kiểm ở bước ghép.
- Đã xóa container sbm-t-dash-web, sbm-t-dash-db và image sbm-t-dashboard.

## Đề nghị về hợp đồng / lưu ý cho lead
1. dash_reader trong `init-users.sh` hiện chỉ `GRANT SELECT` (chưa có EXECUTE ON FUNCTION fn_get_crowd_level, fn_calc_final_ticket_price). Dashboard cần EXECUTE trên fn_get_crowd_level, nếu không `/api/buses` lỗi 503 (phần CSDL đang sửa theo hợp đồng).
2. Độ trễ GPS dùng BUS_STATE.updated_at nên gồm chu kỳ phát 5 s; ngưỡng đặt p50<=6 s, p95<=10 s (traffic giữ p50<=3, p95<=5). Cần đổi thì sửa `verify-checks-db.py`.
3. Kiểm "VALID khớp rides_used": FAIL khi số VALID > rides_used; vé có rides_used cấp sẵn trong data.sql chỉ ghi nhận, không FAIL.
4. Giờ đo của DB phải cùng múi giờ với NOW() (+07:00) vì độ cũ và độ trễ so với NOW(); Spark đã ghi +07:00 theo hợp đồng.
5. Compose: dashboard vẫn dùng cổng 8090 trong container, biến DB_HOST/DB_PORT/DB_USER/DB_PASSWORD/DB_NAME như cũ (không đổi).

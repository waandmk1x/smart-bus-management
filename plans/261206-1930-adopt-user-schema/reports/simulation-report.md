# Báo cáo phần MÔ PHỎNG (realtime/simulation)

## File đã đổi / thêm / xóa
- Thêm: `seed-network.py` (ROAD, SEGMENT, STOP, ROUTE, ROUTE_STOP), `seed-fleet-tickets.py` (BUS, DRIVER, APP_USER, PASSENGER, TICKET), `sim-trip-planner.py` (TRIP: lập kế hoạch trước giờ chạy, gán bus/tài xế, hàng đợi UPDATE chịu lỗi DB).
- Viết lại: `seed-database.py` (điều phối, chạy lại an toàn), `sim-bus-lifecycle.py` (GPS, quẹt vé, passenger.count), `sim-ticket-generator.py`, `run-simulation.py` (topic mới, seed mỗi lần khởi động, observe giờ xuất bến), `README.md`.
- Bỏ hẳn code bảng cũ: road_segment, bus_stop (address `sumo:`), pool `SIM-xxxx`/bus_code, trip running/completed/cancelled, vé unpaid/cancelled, route_code. Không còn file nào bị xóa (các file còn lại đều dùng). Tên bảng trong SQL viết HOA (chạy được cả lower_case_table_names=0 và 1).
- Không đổi: `sim-db.py`, `sim-kafka-producer.py`, `scenario/`, `demand-profile.json`, `Dockerfile`, `requirements.txt`.

## Số liệu seed (chạy lại lần 2: không đổi dòng nào)
ROAD 172 (gom theo tên OSM + loại; speed_limit = tốc độ lớn nhất của nhóm edge, km/h) | SEGMENT 1262 (= số edge `net.getEdges()`, đúng tiêu chí cũ) | STOP 105 (segment_id = edge của lane) | ROUTE 48 (`route_name` = "Tuyến <ref>") | ROUTE_STOP 403 (outbound từ ptLine `ref:0`, inbound từ `ref:1`; trạm lặp trong cùng chiều giữ lần đầu) | BUS 250 (biển 29B-1xx.xx, `validator_id` = SIM-VAL-xxxx, 30-40 chỗ ngồi + 20-35 đứng) | DRIVER 250 (`license_number` SIM-xxxx, hạn bằng +5 năm) | APP_USER 200 + PASSENGER 200 (password_hash ngẫu nhiên, không đăng nhập được) | TICKET 4620: TM 1500 vé tháng (200 gắn hành khách, sinh viên giảm 50%), TL 3000 vé lượt (max_rides=1), TE 40 hết hạn, TI 40 inactive, TN 40 hết lượt (active, rides_used=max_rides) | SCHEDULE 0 (bỏ, không code nào dùng; DB agent có thể bổ sung trong data.sql).

## Chuyến (TRIP)
- Tạo trước giờ xuất bến 30 phút (status 'active', actual_* NULL, bus + tài xế gán sẵn theo cửa sổ thời gian dự kiến); xe SUMO xuất bến -> ghi actual_dep_time, hết tuyến -> actual_arr_time + 'inactive'. Bus/tài xế đã gán còn bận lúc xuất bến thì đổi sang người rảnh (UPDATE TRIP).
- Kế hoạch quá 15 phút mà xe không xuất bến thì 'inactive' không có actual. Xe đang chạy từ warm-up được nhận (chuyến tạo ngay, sched = actual): chỉ xảy ra một lần lúc vào nhịp thật.
- Giờ xuất bến dự đoán lấy từ mốc quan sát trong warm-up (SUMO đổi pha xuất bến khi SIM_SCALE != 1, nên không suy từ begin + n x period). Sai lệch đo: -8..+5 s với chuyến theo kế hoạch.
- Khởi động/thoát: đóng ('inactive') mọi chuyến chưa kết thúc của pool mô phỏng.

## Message mẫu (lấy thật từ Kafka)
- traffic.vehicle.snapshot: `{"v":"bach-bac.5","e":"1558988762#2","p":28.0,"s":16.6,"c":"moto","ts":1796563547706}`
- bus.gps: `{"bus_id":1,"trip_id":1,"segment_id":1063,"next_stop_id":65,"lat":21.02812,"lon":105.784593,"speed_kmh":0.0,"heading":279,"eta_seconds":0,"ts":1796563546975}`
- bus.ticket.scan: `{"code":"TM000359","bus_id":2,"trip_id":2,"stop_id":70,"ts":1796563549744}`
- bus.passenger.count: `{"trip_id":52,"stop_id":61,"boarded":3,"alighted":0,"ts":1796563549744}`
- GPS phát ngay lúc xe xuất bến (để BUS_STATE có trước passenger.count đầu tiên). Sau trạm cuối `next_stop_id` và `eta_seconds` = null (khoảng 5%); edge không có trong SEGMENT hiếm (0,1% segment_id null, chỉ đầu chuyến).

## Kết quả kiểm (MariaDB 10.4 + Kafka 3.9.2 container riêng, SUMO 1.28, scale 0.5, warm-up 120 s, ~20 phút; DB cuối cùng chạy `--lower-case-table-names=0`)
- Định dạng 4 topic khớp hợp đồng (kiểm bằng script cho 15.296 gps, 1.295 scan, 551 count): heading int 0-359, segment_id/next_stop_id/stop_id đều tồn tại trong DB.
- Gọi thủ tục thật bằng message thật, không lỗi FK: sp_ingest_gps_signal (306 GPS_LOG, 126 BUS_STATE), sp_validate_and_scan_ticket (2000 lượt: VALID 1229, EXPIRED 17, INVALID_CODE 23, TICKET_INACTIVE 16, NO_RIDES_LEFT 10), sp_record_passenger_count (551 PASSENGER_LOG).
- Khách trên xe: 0 vi phạm (>= 0 và <= seating+standing, tối đa 17). boarded = số scan cùng (trip, stop) ở 541/551 bản ghi; 10 bản ghi lệch do script chỉ đọc scan trong 40 s (đọc dở), chưa xác nhận ngoài ra.
- Bất biến DB: 0 bus và 0 tài xế có > 1 chuyến đang chạy; 0 cặp chuyến thực tế chồng nhau theo bus hoặc tài xế; luôn có 246 chuyến 'active' chưa chạy được tạo trước (sched_dep trong 25 phút tới).
- DB chết 75 s (docker pause): SUMO + Kafka vẫn chạy, ngắt mạch hoạt động; DB sống lại thì UPDATE xếp hàng đồng bộ đủ (122 chuyến đang chạy trong DB = 122 xe trong simulator).
- Chạy lại seed lần 2 và restart (kể cả `rm -f` bỏ dở): chuyến dở được đóng, không nhân đôi. `docker stop`: flush Kafka 0 tin sót, mọi chuyến đóng.
- `python sim-ticket-generator.py` tự kiểm tra qua. Đã dọn container/network/image test.

## Đề nghị / lưu ý cho hợp đồng
1. TICKET status chỉ có active/inactive nên "hết lượt" = active + rides_used = max_rides (NO_RIDES_LEFT), "hết hạn" = valid_to quá khứ. Vé lượt dùng xong thành inactive (TICKET_INACTIVE).
2. Vé lượt (3000) mỗi mã phát 1 lần rồi cạn (~4% lượt quẹt) - chạy nhiều ngày thì cần reset DB hoặc UPDATE rides_used=0, status='active'.
3. boarded tính cả mã sai/hết hạn (theo yêu cầu "số lượt quẹt đã phát"), nên PASSENGER_LOG hơi cao hơn số khách hợp lệ.
4. SIM_SCALE != 1 làm mọi tuyến xuất bến cùng lúc theo đợt (mỗi 600 s) nên số buýt chạy dao động mạnh; SIM_SCALE=1.0 xuất bến rải đều.
5. ROAD.speed_limit lấy tốc độ lớn nhất trong nhóm edge cùng (tên, loại); Spark dùng r = avg/speed_limit nên đoạn chậm trong đường nhiều tốc độ sẽ bị coi đông hơn.
6. Chưa chạy SIM_SCALE=1.0 đầy đủ (máy dùng chung); chưa kiểm sp_generate_crowd_predictions (event DB của agent CSDL).

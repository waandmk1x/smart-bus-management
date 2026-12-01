# Phase 03 - Simulator và producer Kafka

## Context Links
- phase-02 (scenario), researcher-sumo-kafka-spark-stack.md mục 1.4, 3
- schema.sql: trip, trg_gps_record_before_insert, sp_scan_ticket

## Overview
Priority P1. Status pending. `run-simulation.py` chạy libsumo theo nhịp thật, đẩy 3 loại message lên Kafka, ghi vòng đời chuyến vào DB.

## Key Insights
- libsumo không có subscription có tham số; dùng `vehicle.getAllSubscriptionResults` hoặc `edge`/`vehicle` getter sau khi subscribe (đúng API cần xác nhận [U], fallback: traci-API qua `libsumo.vehicle.getIDList` + getter).
- Xe thường: không convertXY2LonLat. Buýt 5 s/lần: convert 1 lần/xe/5 s, tải thấp.
- Event time = `time.time()*1000`; Spark/DB dùng giờ thật nên chấp nhận được trigger 5 phút.
- Hợp đồng message (JSON gọn, key = id xe):
  - snapshot `{"v":"moto.123","e":"edge_id","p":12.3,"s":4.1,"c":"moto|car|truck|bus","ts":1764...}` s = m/s.
  - bus.gps `{"bus_id":12,"trip_id":345,"ts":...,"lat":21.03,"lon":105.78,"speed_kmh":18.2,"heading":90}`.
  - scan `{"code":"...","bus_id":12,"trip_id":345,"route_id":7,"stop_id":40,"ts":...}`.

## Requirements
- Chạy: warm-up `--warmup 900` (sim s, không phát, chạy hết tốc độ), sau đó 1 bước SUMO (step-length 1) mỗi 1 s thật; `--profile`, `--scale` (SUMO --scale), `--duration`.
- Giảm tải tự động: nếu thời gian tính 1 bước > 0,8 s trong 10 bước liên tiếp, giảm scale 10% (tối thiểu 0,3) và log; đọc lại khi nhẹ. Log `lag_s` mỗi 10 s.
- Buýt: pool bus DB cấp lúc xe xuất bến (INSERT trip running, scheduled_arrival = +ước lượng >= 1 phút), trả pool + UPDATE completed khi tới đích. Khởi động: đóng mọi trip running của pool bus cũ (cancelled).
- Quẹt vé: khi `isAtBusStop` bắt đầu, k ~ Poisson(lambda theo hồ sơ/giờ) lượt, rải đều trong thời gian dừng; chặn theo sức chứa, một phần xuống xe; 2% mã sai, 1% quẹt đúp trong 10 s. Hành khách là sinh giả lập (không phải dữ liệu thật), nói rõ trong README.
- Producer: confluent-kafka, idempotence, lz4, linger 20 ms; xử lý BufferError bằng poll; flush khi thoát/SIGTERM.

## Architecture
Vòng: `step -> thu snapshot -> produce (batch/ giây) -> sự kiện buýt (depart/arrive/gps/stop) -> sleep tới mốc 1 s`. DB chỉ ghi lúc depart/arrive (~vài lần/s tối đa), kết nối pymysql tự reconnect, autocommit.
Module: `run-simulation.py` (vòng chính), `sim-kafka-producer.py`, `sim-bus-lifecycle.py` (pool, trip, gps), `sim-ticket-generator.py`.

## Related Code Files
Tạo: 4 file trên trong `realtime/simulation/`; `realtime/docker-compose.yml` thêm service `simulator` (depends_on kafka, db healthy; mem_limit 2g; env profile/scale).

## Implementation Steps
1. Bản không Kafka (`--dry`) in số xe, thời gian bước: dùng chung cho calibrate.
2. Thêm producer + snapshot; kiểm tra bằng `kafka-console-consumer`.
3. Bus lifecycle + gps; kiểm tra `bus_live_location` khi gắn tạm consumer đơn giản.
4. Ticket generator.
5. Vòng giảm tải + log lag; thử `--scale` 0,3 / 1,0.
6. Thêm vào compose.

## Todo List
- [ ] Vòng chính + pacing + warm-up
- [ ] Snapshot producer
- [ ] Bus pool/trip/gps
- [ ] Ticket generator
- [ ] Giảm tải tự động
- [ ] Đóng trip rác khi khởi động

## Success Criteria
- Thông lượng snapshot đo được bằng chênh offset 60 s >= số xe đồng thời x 0,95 mỗi giây (peak-am dự kiến 3.000-6.000 msg/s); bus.gps ~ số buýt/5 msg/s.
- lag_s < 1 s ở scale mặc định trong 30 phút; CPU container < 1,5 core.
- Mọi trip running có đúng 1 bus; không còn trip running sau shutdown sạch.

## Risk Assessment
- Quá tải CPU ở demand 14.000/h + sublane: dùng scale tự động; hạ lateral-resolution là phương án cuối.
- Bus pool cạn: log `pool_exhausted`, xe vẫn chạy nhưng không phát GPS.
- Trigger từ chối: simulator chỉ phát bus_id/trip_id hợp lệ, Spark vẫn lọc.

## Security Considerations
- Kafka không công khai ra ngoài localhost. DB bằng sim_writer, mật khẩu từ env.

## Next Steps
Phase 04 tiêu thụ 3 topic; phase 05 đọc bảng.

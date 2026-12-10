---
title: "Mô phỏng và xử lý giao thông realtime Cầu Giấy - Xuân Thủy (SUMO + Kafka + Spark)"
description: "Pipeline SUMO -> Kafka -> Spark Structured Streaming -> MariaDB -> dashboard Leaflet, mô phỏng mật độ giao thông Hà Nội và gắn vào CSDL xe buýt."
status: done
priority: P1
effort: 26h
branch: khoi
tags: [sumo, kafka, spark, realtime, traffic, docker, dashboard]
created: 2026-11-30
---

# SUMO + Kafka + Spark: giao thông realtime Cầu Giấy - Xuân Thủy

Bbox S 21.0240, W 105.7720, N 21.0460, E 105.8000. Code mới nằm hết trong `realtime/`; chỉ sửa `database/schema.sql` (thêm 4 bảng). Không đụng `frontend/*`, `backend/server.js`.

## Luồng dữ liệu
```
SUMO (libsumo, 1 bước = 1 s thật) --Kafka--> Spark (local[3]) --pymysql foreachBatch--> MariaDB 10.4 <-- dashboard (poll 2 s)
 traffic.vehicle.snapshot  (mọi xe, 1 Hz)  -> cửa sổ 10 s => traffic_segment_live ; 1 phút => traffic_segment_stats
 bus.gps                   (buýt, 5 s)     -> gps_record (trigger lo bus_live_location)
 bus.ticket.scan           (khi buýt dừng) -> sp_scan_ticket + ridership_stats
```

## Phase
| # | File | Nội dung | Giờ | Trạng thái |
|---|------|----------|-----|-----------|
| 1 | [phase-01](phase-01-infra-compose-schema.md) | compose, Kafka, MariaDB, 4 bảng mới | 4 | done |
| 2 | [phase-02](phase-02-scenario-calibration-seed.md) | build kịch bản OSM, hiệu chỉnh lặp, seed DB | 7 | done |
| 3 | [phase-03](phase-03-simulator-kafka-producer.md) | run-simulation: vòng libsumo, producer, vòng đời chuyến, quẹt vé | 5 | done |
| 4 | [phase-04](phase-04-spark-streaming.md) | 3 query Spark, ghi DB, đo batch | 5 | done |
| 5 | [phase-05](phase-05-dashboard.md) | API JSON + Leaflet | 3 | done |
| 6 | [phase-06](phase-06-acceptance-docs.md) | script nghiệm thu, README, tuning RAM | 2 | done: 7 PASS / 4 FAIL có giải thích ([acceptance-run-1](reports/acceptance-run-1.md)) |

Thứ tự: 1 -> 2 -> (3 và 4 song song được khi hợp đồng message ở phase 3 đã chốt) -> 5 -> 6.

## Quyết định chính (chi tiết trong từng phase)
- Spark ghi DB bằng pymysql trong foreachBatch, KHÔNG dùng JDBC/staging: dữ liệu sau gộp nhỏ (<=1.3k dòng/batch). Chỉ cần jar Kafka (4 jar bake vào /opt/spark/jars lúc build).
- Xe thường chỉ gửi edge/pos/speed/class, không gửi lat/lon (tránh convertXY2LonLat hàng nghìn lần/s); chỉ buýt gửi tọa độ.
- Thời gian sự kiện = đồng hồ thật (epoch ms), vì trigger gps_record và sp_scan_ticket từ chối giờ lệch > 5 phút.
- Khởi động có bước warm-up chạy nhanh không phát (SUMO đo được ~27x realtime), rồi mới chạy theo nhịp 1 s.
- Hiệu chỉnh bằng vòng lặp headless 15-30 phút mô phỏng, so với dải mục tiêu, chỉnh demand/vType.
- DB riêng trong compose (cổng host 3307), nạp schema.sql, seed bằng script; không nạp data.sql giả để khỏi trùng mã tuyến.

## Dependencies / giới hạn
- Docker arm64 8 CPU 8 GB: mem_limit Kafka 1g (heap 512m), Spark 2.5g (driver 1.5g), simulator 2g, db 768m, dashboard 128m. Tắt sbm-mysql80 khi chạy.
- Số liệu lưu lượng trục ngoài Xuân Thủy là ước lượng (50-70%); tuyến buýt từ OSM, headway tự đặt; nhu cầu hành khách là sinh giả lập.

## Câu hỏi mở
1. Chốt `--lateral-resolution` (0,7 đã chạy được) và `--collision.action` sau benchmark phase 2.
2. Có tích hợp dashboard vào backend/server.js sau này không (hiện tách cổng 8090).
3. Mốc đối chiếu lưu lượng Xuân Thủy 14.000 xe/h là số 2014 trước metro; cần đếm thực tế nếu muốn kết luận chắc.

## Kết quả
- Review realtime: 0 critical, 11 important đã sửa (`../reports/realtime-review-fixes-report.md`).
- Nghiệm thu 30 phút: ổn định, RAM đỉnh 1,65 GB; FAIL ở tốc độ trôi (5,3 km/h sau 35 phút), lưu lượng (~8% số đếm,
  giới hạn SUMO), tỉ lệ xe máy 81,9% (buýt bị đội), trễ traffic p50 4 s. Chi tiết và hướng chỉnh trong báo cáo nghiệm thu.

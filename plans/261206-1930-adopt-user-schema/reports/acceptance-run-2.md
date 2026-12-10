# Nghiệm thu lần 2: schema 21 bảng (06/12/2026)

Stack dựng lại từ đầu lúc 21:15 (`docker compose down -v`, `up --build`), profile `peak-am`, chạy tới 21:49 (khoảng 34 phút
thời gian thực), MacBook 16 GB. Lệnh chạy: xem mục "Kiểm tra / nghiệm thu" trong `realtime/README.md`.

## Kết quả `verify-acceptance.py`: 16 PASS, 2 FAIL, 2 SKIP
```
Tiêu chí                                                    | Kết quả | Ngưỡng | Trạng thái
Tốc độ TB toàn mạng (tham khảo)                             | 8.1 km/h | ghi nhận | SKIP
Tốc độ giờ cao điểm Xuân Thủy + Cầu Giấy                    | 6.4 km/h | 6-16 km/h | PASS
Mật độ Xuân Thủy (tham khảo)                                | 167 xe/km | ghi nhận | SKIP
Lưu lượng đoạn bận nhất Xuân Thủy                           | 3329 xe/h | 14.000 ±25% (số đếm 2014) | FAIL
Độ trễ traffic (NOW - MAX(measured_at))                     | p50 2.0 s, p95 3.0 s | p50 <= 3 s, p95 <= 5 s | PASS
Độ trễ GPS buýt (NOW - BUS_STATE.updated_at)                | p50 4.0 s, p95 6.0 s | p50 <= 6 s, p95 <= 10 s | PASS
Tỉ lệ xe máy (Kafka, xe phân biệt)                          | 80.9 % (2376 xe) | 85 ± 3 % | FAIL
Thông lượng traffic.vehicle.snapshot                        | 2306 msg/s (~2292 xe trên đường) | >= 0,95 x số xe/s | PASS
Thông lượng bus.gps / bus.ticket.scan / bus.passenger.count | 24.1 / 0.50 / 0.35 msg/s | bus.gps > 0 | PASS
Bus có > 1 chuyến đang chạy                                 | 0 vi phạm | 0 | PASS
Tài xế có > 1 chuyến đang chạy                              | 0 vi phạm | 0 | PASS
TICKET.rides_used > max_rides                               | 0 vi phạm | 0 | PASS
PASSENGER_LOG có số âm                                      | 0 vi phạm | 0 | PASS
BUS_STATE.passenger_count lệch PASSENGER_LOG của chuyến     | 0 vi phạm | 0 | PASS
Số lượt quẹt VALID khớp TICKET.rides_used                   | 0 vé thiếu lượt trừ (0 vé rides_used cấp sẵn) | 0 vé thiếu | PASS
Thời gian batch Spark (gps)                                 | p95 749 ms (935 batch) | p95 < 2000 ms | PASS
Thời gian batch Spark (pax)                                 | p95 769 ms (630 batch) | p95 < 2000 ms | PASS
Thời gian batch Spark (scan)                                | p95 760 ms (794 batch) | p95 < 2000 ms | PASS
Thời gian batch Spark (traffic)                             | p95 1215 ms (934 batch) | p95 < 2000 ms | PASS
Dashboard cập nhật + thời gian phản hồi                     | đổi dữ liệu: True, max 19 ms | đổi trong <= 4 s, < 100 ms | PASS
Tổng: 16 PASS, 2 FAIL, 2 SKIP
```

## RAM từng container (`docker stats`, lúc kết thúc)
```
smart-bus-realtime-streaming-1 870.6MiB / 1.562GiB cpu=38.30%
smart-bus-realtime-simulator-1 136.7MiB / 1GiB cpu=12.65%
smart-bus-realtime-dashboard-1 16.18MiB / 128MiB cpu=4.86%
smart-bus-realtime-kafka-1 380.1MiB / 768MiB cpu=4.33%
smart-bus-realtime-db-1 101.4MiB / 512MiB cpu=13.20%
```

## Hai tiêu chí FAIL (giống lần 1, không do việc chuyển schema)
- Lưu lượng đoạn bận nhất Xuân Thủy 3.329 xe/h so với số đếm 14.000: SUMO chở được ít xe máy hơn thực tế (xem "Giới hạn đã biết").
- Tỉ lệ xe máy 80,9 % so với 85 ± 3 %: xe buýt chạy đúng tần suất thật nên chiếm tỉ trọng cao hơn thực tế.

## Số dòng các bảng sau khoảng 34 phút
APP_USER 200; PASSENGER 200; DRIVER 250; BUS 250; ROAD 172; SEGMENT 1262; STOP 105; ROUTE 48; ROUTE_STOP 403; SCHEDULE 0; TRIP 590; TICKET 4620; TICKET_SCAN 2441; GPS_LOG 46871; BUS_STATE 239; TRAFFIC_STATUS 1262; PASSENGER_LOG 1054; CROWD_FORECAST 5769; REVIEW 0; MAINTENANCE 0; INCIDENT 0; 

Bốn bảng `SCHEDULE`, `REVIEW`, `MAINTENANCE`, `INCIDENT` rỗng: pipeline realtime không ghi vào đó (thuộc ứng dụng web).

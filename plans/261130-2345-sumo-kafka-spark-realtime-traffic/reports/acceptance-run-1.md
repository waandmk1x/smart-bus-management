# Nghiệm thu lần 1: peak-am, 30 phút (2026-12-01 18:18 -> 18:49)

Bản code TRƯỚC khi sửa lỗi review (xem `../../reports/code-reviewer-realtime-report.md`). Máy: MacBook 16 GB, OrbStack
arm64 8 vCPU. macOS đang nén ~6,7 GB bộ nhớ do nhiều ứng dụng khác mở, nên số đo hiệu năng mang tính tham khảo.

## Trước lượt chạy
Lần thử đầu bị hủy: máy ảo Docker đóng băng nhiều lần (load average 35–50, lệnh `docker` treo) vì macOS hết RAM.
Đã khởi động lại OrbStack và hạ trần RAM stack ~6,4 GB -> ~4 GB (Spark heap 1g, Kafka heap 384m, MariaDB buffer 128M).

## Tài nguyên (31 mẫu, mỗi phút)
- Không có lệnh docker nào treo, 0 restart, 0 OOMKilled. Load average 1 phút: 2,7–6,2.
- RAM đỉnh: streaming 970 MiB (cgroup memory.peak 986 MiB / trần 1,56 GiB), kafka 419, simulator 140, db 104,
  dashboard 18. Tổng đỉnh 1,65 GB (tiêu chí < 7 GB: ĐẠT). Spark tăng 817 -> 970 MiB trong 30 phút.

## Kết quả `realtime/tools/verify-acceptance.py`
Lần chạy script đầu dùng 2 cách đo sai, đã sửa trong script:
- Lưu lượng = "số xe khác nhau mỗi phút x 60" cho ra 13.484 xe/h (PASS giả): khi tắc, 1 xe nằm trên đoạn nhiều phút nên bị
  đếm lặp. Đã đổi sang q = mật độ/làn x số làn x tốc độ.
- Trễ = `updated_at - last_event_at` từng đoạn cho p95 11,3 s (FAIL giả): `last_event_at` là lúc xe cuối có mặt trên đoạn
  trong cửa sổ 10 s, nên đoạn vắng "trễ" tới ~10 s dù pipeline tức thì. Đã đổi sang tuổi của sự kiện mới nhất trong DB,
  lấy mẫu mỗi giây trong 30 giây; giữ số cũ ở dạng tham khảo.

Kết quả với script đã sửa (chạy lúc ~35 phút):

| Tiêu chí | Đo được | Ngưỡng | KQ |
|---|---|---|---|
| Tốc độ giờ cao điểm Xuân Thủy + Cầu Giấy | 5,3 km/h (lúc 30 phút: 6,4) | 6–16 km/h | FAIL |
| Mật độ Xuân Thủy | 56 xe/km/làn | tham khảo | – |
| Lưu lượng đoạn bận nhất Xuân Thủy | 1.116 xe/h | 14.000 ± 25% (số đếm 2014) | FAIL |
| Tỉ lệ xe máy | 81,9% (84,4% nếu bỏ buýt) | 85 ± 3% | FAIL |
| Độ cũ theo từng đoạn | p50 3,3 s, p95 11,3 s | tham khảo | – |
| Trễ sự kiện -> DB, traffic | p50 4,0 s, p95 4,0 s | p50 ≤ 3 s, p95 ≤ 5 s | FAIL (p95 đạt) |
| Trễ sự kiện -> DB, GPS buýt | p50 2,0 s, p95 3,0 s | như trên | PASS |
| Thông lượng traffic.vehicle.snapshot | 2.397 msg/s (~2.410 xe) | ≥ 0,95 x số xe | PASS |
| bus.gps / bus.ticket.scan | 27,8 / 1,75 msg/s | > 0 | PASS |
| Batch Spark p95: gps / scan / traffic | 653 / 652 / 1.127 ms | < 2.000 ms | PASS |
| Dashboard | dữ liệu đổi mỗi lần poll, tối đa 13 ms | ≤ 4 s, < 100 ms | PASS |
| Ổn định 30 phút | 0 treo / 0 restart / 0 OOM, RAM đỉnh 1,65 GB | < 7 GB | PASS |

## Giải thích các FAIL
1. **Tốc độ trôi xuống dưới dải sau 30 phút.** Nhu cầu peak-am hơi vượt sức chứa bền vững, nên số xe tăng dần
   1.470 -> 2.410 và tốc độ giảm 7,8 -> 6,4 -> 5,3 km/h. Hướng sửa: hạ `SIM_MAX_VEHICLES` (~1.900) hoặc giảm `k` của
   peak-am ~10%, rồi chạy lại `calibrate.py` dài 45 phút.
2. **Lưu lượng chỉ ~8% số đếm 2014.** Đây là giới hạn đã biết: mô hình len làn của SUMO cho xe máy thông kém xe máy
   Hà Nội. Ở 14.000 xe/h, mạng SUMO tắc cứng, nên nhu cầu đã được hạ để tốc độ khớp thực tế. Mật độ và tốc độ dùng được,
   lưu lượng tuyệt đối thì không.
3. **Tỉ lệ xe máy 81,9%.** Xe buýt chạy theo tần suất thật trên 82 tuyến OSM, còn xe thường bị hạ ~10 lần, nên buýt
   chiếm ~3% (thực tế ~0,7%). Bỏ buýt ra thì xe máy là 84,4%, nằm trong dải.
4. **Trễ traffic p50 4 s.** Trigger Spark 2 s cộng thùng gộp 2 s cho trễ ~4 s ổn định. p95 đạt 5 s. Muốn p50 ≤ 3 s
   thì cần trigger 1 s, nhưng batch traffic hiện mất 1,1 s nên máy này không theo kịp.

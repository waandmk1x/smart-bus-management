# Hiệu chỉnh SUMO - lần 1 (dò ngưỡng nhu cầu)

Ngày 2026-12-01. Công cụ: `realtime/simulation/calibrate.py` (libsumo headless, không Kafka). Mỗi lần: warm-up 900 s rồi đo 900 s
(trừ khi ghi khác). Tốc độ = quãng đường / thời gian xe theo edgeData, gộp theo tên đường. Seed SUMO 42.
Lưu ý: máy đang chạy song song Spark (~4-5 core) nên "x realtime" của các lần đầu thấp hơn thực tế.

## Kết quả chính
Nhu cầu theo tài liệu (Xuân Thủy vào 14.000 xe/h, tổng ~86.500 xe/h, `k = 1`) làm mạng SUMO tắc cứng; mạng chỉ thông được
~1.500-2.500 xe/h mỗi hướng nút giao (đèn actuated + sublane). Do đó đã giảm nhu cầu bằng hệ số `k` theo từng flow.

| Lần chạy | Nhu cầu | Xuân Thủy km/h | Cầu Giấy km/h | Thông lượng cắt / yêu cầu | Teleport | Ghi chú |
|---|---|---|---|---|---|---|
| A | k = 1,0 (tài liệu), 1800 s | 4,7 | 3,6 | 832 / 14.000 (6%) | 1,44% | 7.558 xe đồng thời, chờ chèn 7.103; 2,4x realtime (có tranh CPU) |
| B | k = 0,15 đồng loạt (600+600 s) | 7,0 | 31,4 | 51% | 0,47% | |
| C | k = 0,25 (600+600 s) | 9,8 | 19,1 | 34% | 0,35% | |
| D | k = 0,40 (600+600 s) | 8,3 | 8,4 | 30% | 0,50% | cổng vào tắc |
| E | k = 0,08 đồng loạt | 21,7 | 32,3 | 100% | 0,83% | thông thoáng |
| F | k = 0,11 đồng loạt | 8,2 | 31,6 | 63% | 0,99% | |
| G | k = 0,14 đồng loạt | 8,4 | 26,4 | 62% | 1,06% | |

Nhận xét: tốc độ chuyển từ thông thoáng (k 0,08) sang bão hòa (k 0,11) rất đột ngột; cổng vào Xuân Thủy (nút Hồ Tùng Mậu x Phạm Hùng)
chỉ qua ~1.000-1.700 xe/h. Cầu Giấy chỉ chậm khi tăng riêng các flow xuất phát từ cổng Cầu Giấy (đông nam).

## Điều chỉnh theo từng flow (biến thể v1-v18, k theo flow, phương pháp thử và sai)
- Teleport "jam" dồn ở Phạm Văn Đồng (`pvd-nam`, `pvd-hoang`) và khóa cứng ở nút Hồ Tùng Mậu x Phạm Hùng (flow cắt nhau
  `htm-phamhung`, `phamhung-htm`): hạ k các flow này (0,08 / 0,02) đưa teleport từ 1,4-2,0% xuống 0,16-0,36%.
- Tăng k của `nps-bac`, `camgiay-huyen` (xuất phát cổng Cầu Giấy) làm Cầu Giấy chậm lại mà không ảnh hưởng cổng Xuân Thủy.
- Kết quả chạy rất nhạy: đổi `xuan-thuy-in` 0,09 -> 0,085 làm sập thông lượng cắt (15%); 0,10 -> 0,11 thì ổn. Chọn biến thể **v16** (đạt đủ 4 tiêu chí):

| Biến thể | Xuân Thủy | Cầu Giấy | Cắt/yêu cầu | Teleport | Kết luận |
|---|---|---|---|---|---|
| v4 | 7,3 | 11,9 | 108% | 1,45% | teleport vượt |
| v7 | 5,5 | 11,3 | 116% | 0,63% | Xuân Thủy < 6 |
| v14 | 6,8 | 19,0 | 118% | 0,24% | Cầu Giấy > 16 |
| v17 | 12,1 | 14,8 | 65% | 0,67% | thông lượng cắt thấp |
| **v16** | **7,8** | **15,4** | **97%** | **0,16%** | đạt (đã ghi vào demand-profile.json) |

Giá trị k cuối: xuan-thuy-in 0,11; xuan-thuy-out 0,17; nps-bac, camgiay-huyen 0,38; pvd-nam, pvd-hoang 0,08; pvd-bac 0,10;
htm-phamhung, phamhung-htm 0,02; còn lại 0,12. offpeak thêm `demand_factor` 0,6 (ở 1,0 Xuân Thủy chỉ 16,5 km/h).

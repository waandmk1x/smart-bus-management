# Hiệu chỉnh SUMO - lần 2 (kết quả cuối, 3 hồ sơ)

Ngày 2026-12-01. `python calibrate.py --profile <p>` với `demand-profile.json` đã chốt, scale 1,0, warm-up 900 s + đo 900 s, seed 42.
Cơ cấu so với mục tiêu tính trên xe tư nhân (không buýt; buýt theo tuyến OSM nên chỉ báo cáo).

---

- Thời gian thật: 66s cho 1800s mô phỏng = 27.1x realtime
- Step time cửa sổ đo: TB 49 ms, max 142 ms
- Xe đồng thời (cửa sổ đo): TB 1693, max 1912
- Đã chèn 5521 xe, chờ chèn 210; teleport 9 = 0.16% (jam 1, yield 0, wrongLane 8); va chạm 110
- Lưu lượng cắt 1572140481#1: đo 1488 xe/h vs yêu cầu 1540 (97%)

| Trục | km/h | xe-giây | Mục tiêu | Kết quả |
|---|---|---|---|---|
| Đường Xuân Thủy | 7.8 | 220186 | 6-16 | ĐẠT |
| Đường Cầu Giấy | 15.4 | 387532 | 6-16 | ĐẠT |
| Đường Phạm Văn Đồng | 8.8 | 203810 | (tham khảo) | |
| Đường Hồ Tùng Mậu | 11.3 | 156473 | (tham khảo) | |
| Đường Phạm Hùng | 27.9 | 82069 | (tham khảo) | |
| Đường Nguyễn Phong Sắc | 27.6 | 76925 | (tham khảo) | |
| Phố Trần Quốc Vượng | 1.1 | 72525 | (tham khảo) | |
| Đường Nguyễn Văn Huyên | 40.2 | 50395 | (tham khảo) | |
| Phố Nguyễn Hoàng | 10.6 | 47453 | (tham khảo) | |
| (không tên) | 7.0 | 42249 | (tham khảo) | |

| Loại xe | Đo % | Mục tiêu % | Lệch |
|---|---|---|---|
| moto | 86.8 | 85.6 | +1.2 |
| car | 11.2 | 12.1 | -0.9 |
| truck | 1.1 | 1.2 | -0.1 |
| bus | 3.0 (của tổng) | 0.7 | không tính vào dung sai |
| other | 0.9 | 1.1 | -0.3 |

**Tổng: ĐẠT** (teleport<1.0%, cắt>=80%, cơ cấu lệch<=3.0 điểm)

---

- Thời gian thật: 72s cho 1800s mô phỏng = 25.1x realtime
- Step time cửa sổ đo: TB 54 ms, max 235 ms
- Xe đồng thời (cửa sổ đo): TB 1648, max 1849
- Đã chèn 5257 xe, chờ chèn 485; teleport 18 = 0.34% (jam 6, yield 2, wrongLane 10); va chạm 79
- Lưu lượng cắt 1572140481#1: đo 1164 xe/h vs yêu cầu 1320 (88%)

| Trục | km/h | xe-giây | Mục tiêu | Kết quả |
|---|---|---|---|---|
| Đường Xuân Thủy | 8.0 | 186896 | 6-16 | ĐẠT |
| Đường Cầu Giấy | 12.5 | 458727 | 6-16 | ĐẠT |
| Đường Phạm Văn Đồng | 7.5 | 201800 | (tham khảo) | |
| Đường Hồ Tùng Mậu | 18.6 | 80305 | (tham khảo) | |
| Đường Phạm Hùng | 27.3 | 76467 | (tham khảo) | |
| Phố Trần Quốc Vượng | 1.4 | 68724 | (tham khảo) | |
| Phố Nguyễn Hoàng | 7.3 | 60046 | (tham khảo) | |
| Đường Nguyễn Phong Sắc | 33.0 | 55976 | (tham khảo) | |
| (không tên) | 4.5 | 51359 | (tham khảo) | |
| Đường Nguyễn Văn Huyên | 36.9 | 50214 | (tham khảo) | |

| Loại xe | Đo % | Mục tiêu % | Lệch |
|---|---|---|---|
| moto | 88.4 | 85.6 | +2.8 |
| car | 9.8 | 12.1 | -2.3 |
| truck | 1.0 | 1.2 | -0.3 |
| bus | 2.9 (của tổng) | 0.7 | không tính vào dung sai |
| other | 0.8 | 1.1 | -0.3 |

**Tổng: ĐẠT** (teleport<1.0%, cắt>=80%, cơ cấu lệch<=3.0 điểm)

---

- Thời gian thật: 10s cho 1800s mô phỏng = 188.1x realtime
- Step time cửa sổ đo: TB 5 ms, max 15 ms
- Xe đồng thời (cửa sổ đo): TB 279, max 299
- Đã chèn 1648 xe, chờ chèn 0; teleport 5 = 0.30% (jam 0, yield 0, wrongLane 5); va chạm 9
- Lưu lượng cắt 1572140481#1: đo 492 xe/h vs yêu cầu 416 (118%)

| Trục | km/h | xe-giây | Mục tiêu | Kết quả |
|---|---|---|---|---|
| Đường Xuân Thủy | 24.7 | 26718 | >= 20 | ĐẠT |
| Đường Cầu Giấy | 31.3 | 60909 | >= 20 | ĐẠT |
| Đường Phạm Hùng | 26.2 | 31595 | (tham khảo) | |
| Đường Phạm Văn Đồng | 28.3 | 22335 | (tham khảo) | |
| Đường Nguyễn Văn Huyên | 39.3 | 18197 | (tham khảo) | |
| Đường Nguyễn Phong Sắc | 35.8 | 17443 | (tham khảo) | |
| Đường Hồ Tùng Mậu | 43.2 | 12987 | (tham khảo) | |
| (không tên) | 8.4 | 11763 | (tham khảo) | |
| Phố Nguyễn Hoàng | 36.6 | 4366 | (tham khảo) | |
| Phố Trần Đăng Ninh | 34.7 | 3177 | (tham khảo) | |

| Loại xe | Đo % | Mục tiêu % | Lệch |
|---|---|---|---|
| moto | 85.3 | 85.6 | -0.3 |
| car | 12.1 | 12.1 | +0.0 |
| truck | 1.4 | 1.2 | +0.2 |
| bus | 10.0 (của tổng) | 0.7 | không tính vào dung sai |
| other | 1.2 | 1.1 | +0.1 |

**Tổng: ĐẠT** (teleport<1.0%, cắt>=80%, cơ cấu lệch<=3.0 điểm)

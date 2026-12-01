# Hiệu chỉnh SUMO - Cầu Giấy / Xuân Thủy: số liệu thực tế

Ngày: 2026-11-30. Ký hiệu: [N] = số đọc trực tiếp từ nguồn; [Ư] = ước lượng/suy diễn; [CH] = chưa xác minh (chỉ thấy trong snippet tìm kiếm hoặc nguồn bị 403).

## 1. Cơ cấu phương tiện

| Nguồn | Năm / phạm vi | Xe máy | Ô tô con | Xe buýt | Xe tải | Ghi chú |
|---|---|---|---|---|---|---|
| VnExpress, [link](https://vnexpress.net/chuyen-gia-giao-thong-nen-han-che-oto-gio-cao-diem-3279701.html) | 7/2014, Nhổn-Xuân Thủy-Cầu Giấy, 7-8h, 1 chiều | >13.000 | ~750 | ~60 | - | +370 taxi. Tính lại: xe máy ~91,7%, ô tô ~5,3%, taxi ~2,6%, buýt ~0,4% [Ư] |
| Tiền Phong, [link](https://tienphong.vn/duong-noi-do-ha-noi-giam-toc-manh-co-noi-chi-di-chuyen-duoc-12kmh-post1887446.tpo) | 10/2026, nội đô | 82,3% lưu lượng | 12,2% | - | - | Tỷ lệ chiếm dụng mặt đường: xe máy 52,5%, ô tô 26% |
| Khảo sát 5 điểm Hà Nội, 3 khung 2 giờ | [CH] nguồn qua tìm kiếm | 85,8% | 12,3% | 0,7% | 1,2% | Nguồn không xác định chắc chắn URL |
| Nghiên cứu sức chứa đường đô thị HN (VISSIM) | [CH] | 91,7% | ~10% | - | - | Có bảng PCU theo tỉ lệ; chưa đọc được (researchgate 403) |
| Nghiên cứu giao thông hỗn hợp HN | [CH] | 71% | - | ~2% | - | Snippet |
| Vành đai 1, 9 phường | 2026 | xe máy chiếm ưu thế, xe máy điện 2-6% | - | - | - | [vtcnews](https://vtcnews.vn/xe-may-xang-chiem-97-trong-vanh-dai-1-ha-noi-xe-dien-khong-dang-ke-ar1016673.html) |

Đăng ký phương tiện toàn TP (đầu 2019, [VietnamPlus](https://special.vietnamplus.vn/2019/12/03/xe_buyt_ha_noi/)): 740.000 ô tô, 5,8 triệu xe máy, 150.000 xe máy điện, 1 triệu xe đạp. Đầu 2026 ([Vietnam.vn](https://vietnam.vn/ha-noi-tim-loi-giai-can-co-cho-bai-toan-un-tac-giao-thong)): ~1,1 triệu ô tô, >6,9 triệu xe máy.

**Đề xuất cho SUMO (hỗn hợp, đường trục Xuân Thủy-Cầu Giấy):**
- Xe máy 85%, ô tô con 12% (gồm taxi), xe tải 1,2%, xe buýt 0,7% (buýt chạy theo tuyến riêng, tỉ lệ này chỉ dùng cho xe buýt ngoài tuyến), xe đạp/khác ~1,1% [Ư].
- Độ tin cậy: trung bình. Nguồn mạnh nhất là 2014 (đếm thực) và 2026 (tỉ lệ lưu lượng nội đô).

## 2. Lưu lượng và tốc độ

**Lưu lượng (1 chiều, giờ cao điểm sáng):**
- Xuân Thủy/Nhổn-Cầu Giấy, 7-8h, 7/2014 [N]: ~14.180 xe hỗn hợp/giờ (tổng số đếm trên) ≈ 3.900 xe con quy đổi/giờ (VnExpress, không nêu hệ số quy đổi) [N].
- Đường có 2 làn cơ giới/chiều + 1 làn thô sơ [N, 2015]. Thi công metro số 3 làm giảm 1 làn/chiều, năng lực chỉ còn ~60-70% [N, 2015].
- Hệ số quá tải: lưu lượng gấp ~2,1-2,6 lần thiết kế [N, Lao Động Thủ Đô, không có URL xác minh].
- Giờ cao điểm thường nêu: 7-8h30 và 17-19h [CH, hanoidep.vn, nguồn du lịch].
- Chiều tối và giờ thấp điểm: không tìm được số liệu. Đề xuất đặt chiều tối = 80-90% đỉnh sáng [Ư].

**Lưu lượng đầu vào SUMO (đề xuất, 1 chiều, veh/h, mix xe máy/ô tô):**

| Trục / hướng | Giờ CĐ sáng | Giờ CĐ chiều | Căn cứ |
|---|---|---|---|
| Xuân Thủy (hướng vào Cầu Giấy) | ~14.000 | ~12.000 | [N] 2014 nhân 0,85 cho 2026 [Ư] |
| Xuân Thủy (hướng ra) | ~8.000 | ~12.000 | [Ư], không có đo riêng |
| Cầu Giấy, Trần Đăng Ninh, Nguyễn Phong Sắc, Phạm Văn Đồng, Hồ Tùng Mậu, Tô Hiệu | chưa có số liệu | chưa có số liệu | [Ư] lấy 50-70% của Xuân Thủy, phải đo lại |

Cần đo tại chỗ (đếm 15 phút, 2 giờ CĐ) để thay thế các ô [Ư].

**Tốc độ:**
- Giờ CĐ, nội đô 2026 [N, Tiền Phong]: trung bình khu vực 15,54 km/h; Trần Duy Hưng 12,2; Vành đai 3-Phạm Hùng 12,7; Vành đai 2-Láng 14,4; Giải Phóng 15,8 km/h. Giờ thấp điểm: 21,02 km/h (khu vực), 21,5-22,5 km/h trên các trục trên.
- Xuân Thủy-Cầu Giấy giờ CĐ [Ư]: 6-8 km/h, suy từ "15-20 phút cho >2 km" ([VietnamNet](https://vietnamnet.vn/chat-vat-voi-con-duong-khon-kho-nhat-ha-noi-262719.html), không xác minh chi tiết).
- Không có đo tốc độ km/h trực tiếp cho các trục Cầu Giấy-Trần Đăng Ninh-Nguyễn Phong Sắc-Phạm Văn Đồng-Hồ Tùng Mậu-Tô Hiệu.

## 3. Tuyến buýt

Dữ liệu xác minh được còn thấp:
- Tuyến 32 (Giáp Bát-Nhổn): mục tiêu 276 lượt xe/ngày từ 1/4/2026, tần suất 7-20 phút [N, Transerco qua tìm kiếm, URL chưa xác minh]. Hoạt động 5:00-22:30 [N, guide 2024, [mia.vn](https://mia.vn/cam-nang-du-lich/cac-tuyen-xe-buyt-ha-noi-17460)]. Tuyến không xác minh đi qua Xuân Thủy.
- Tuyến 32 trong dịp 2/9/2025: 3-5 phút/chuyến, nhưng là đợt cao điểm sự kiện, không phải giờ CĐ thường [N].
- Tuyến đầu/cuối tại Cầu Giấy ([mia.vn](https://mia.vn/cam-nang-du-lich/cac-tuyen-xe-buyt-ha-noi-17460), chỉ liệt kê điểm đầu-cuối, không có lộ trình đường đi): 7 (Nội Bài), 20A (BX Phùng), 20B (BX Sơn Tây), 24 (Long Biên), 51 (Trần Khánh Dư), 55A (Times City), 55B (Aeon Mall), 61 (Vân Hà), 105 (Đô Nghĩa). Không có tần suất. Chưa xác định tuyến nào đi qua bbox.
- Trục Xuân Thủy-Cầu Giấy (hồ sơ 2015) có nhiều tuyến buýt bị đổi lộ trình [N, cũ].
- Trần Đăng Ninh: chưa tìm được tuyến nào đi qua.
- Tổng: 155 tuyến toàn TP [N, Tiền Phong 2026].
- Loại xe: tuyến 36, 38 có xe 60 chỗ đời mới [N]; tuyến 84, 85 xe 30 chỗ [N]. Xe buýt lớn chuẩn 12 m ~60-80 chỗ [Ư].

**Hành động:** lấy GTFS/danh sách tuyến từ Transerco hoặc Sở GTVT Hà Nội để có lộ trình theo đường. Đây là điểm còn trống quan trọng nhất.

## 4. Tham số SUMO cho xe máy và ô tô

**Giá trị mặc định SUMO** [N, [vType docs](https://sumo.dlr.de/docs/Definition_of_Vehicles,_Vehicle_Types,_and_Routes.html)]:
- length 5.0, width 1.8, height 1.5, minGap 2.5, accel 2.6, decel 4.5, emergencyDecel 9.0, sigma 0.5, tau 1.0, speedFactor 1.0, speedDev 0.1.
- lcSublane 1.0, minGapLat 0.6, maxSpeedLat 1.0, latAlignment "center" (xe đạp: "right"). maxSpeed mặc định 55,55 m/s; per-vClass chưa đọc được.
- Mặc định của lateralResolution, latAlignment, minGapLat, maxSpeedLat trong trang sublane không được ghi rõ; lcPushy = 0 [N, [sublane docs](https://sumo.dlr.de/docs/Simulation/SublaneModel.html)].

**Xe máy (nguồn học thuật gần nhất, không phải Việt Nam):**
- SUMO 2020 (mô hình xe máy Bangkok): sublane resolution 0,7 m; minGapLat 0,05; latAlignment compact [N, snippet, [PDF](https://eclipse.dev/sumo/documents/2020/SUMO2020_paper_33.pdf), bảng chưa đọc được].
- Nghiên cứu seepage 2 bánh (ScienceDirect, 403): lateral resolution 0,2 m; latAlignment arbitrary; minGapLat 0,272 m [CH, snippet, [link](https://www.sciencedirect.com/science/article/pii/S1389128626005220)].
- Không tìm được bài báo Việt Nam nào có bộ tham số đầy đủ cho xe máy.

**Bộ đề xuất (đã phân loại nguồn):**

| Tham số | motorcycle | passenger | bus |
|---|---|---|---|
| vClass | motorcycle | passenger | bus |
| length (m) | 2,0 [Ư] | 4,5 [Ư] | 12,0 [Ư] |
| width (m) | 0,7 [Ư] | 1,8 [N mặc định] | 2,5 [Ư] |
| height (m) | 1,4 [Ư] | 1,5 [N] | 3,2 [Ư] |
| minGap (m) | 1,0 [Ư] | 2,5 [N] | 3,0 [Ư] |
| accel (m/s²) | 2,0 [Ư] | 2,6 [N] | 1,0 [Ư] |
| decel (m/s²) | 3,0 [Ư] | 4,5 [N] | 3,0 [Ư] |
| sigma | 0,5 [N] | 0,5 [N] | 0,5 [N] |
| tau (s) | 0,8 [Ư] | 1,0 [N] | 1,0 [Ư] |
| maxSpeed (m/s) | 16,7 (60 km/h) [Ư] | 13,9 (50 km/h) [Ư] | 13,9 (50 km/h) [Ư] |
| lateralResolution (option chung) | 0,7 [N, Bangkok] | 0,7 | 0,7 |
| latAlignment | arbitrary [N, seepage] | center [N] | right [Ư] |
| minGapLat (m) | 0,15 [Ư, giữa 0,05 và 0,272] | 0,6 [N] | 0,6 [N] |
| maxSpeedLat (m/s) | 1,0 [N mặc định] | 1,0 | 1,0 |
| lcSublane | 1,0 [N] | 1,0 | 1,0 |
| lcPushy | 0,2 [Ư] | 0 [N] | 0 |

Lưu ý: "lateralResolution" là tùy chọn dòng lệnh (`--lateral-resolution`), bật sublane model cho toàn mạng; không gán theo vType.

## 5. PCU và mức phục vụ (LOS)

- TCVN 13592:2022 (Đường đô thị, yêu cầu thiết kế) thay thế TCXDVN 104:2007. Hệ số xe con quy đổi gần như không đổi [N, [NSTI](https://nsti.vista.gov.vn/publication/download/hE/qFbGZhhEqFhE.html)]. Toàn văn TCVN 13592:2022 có tại [TP.HCM](https://sgtvt.hochiminhcity.gov.vn/Files/1032/01-TCVN%2013592_2022_%C4%90%C6%B0%E1%BB%9Dng%20%C4%91%C3%B4%20th%E1%BB%8B_Y%C3%AAu%20c%E1%BA%A7u%20thi%E1%BA%BFt%20k%E1%BA%BF%20(1).pdf). Bảng hệ số KHÔNG đọc được.
- Bảng có sẵn (xe máy 0,3; xe con 1,0; buýt <25 chỗ và xe tải 2 trục ~2,0) ghi nguồn TCVN 4054:2005 (đường ngoài đô thị), không dùng cho đường đô thị nếu chưa đối chiếu [CH, [Q15](https://storage-vnportal.vnpt.vn/vass/6475/FileQuanTriTinTuc/Q15-Xe%20con%20ti%C3%AAu%20chu%E1%BA%A9n-SauHDCS.docx)].
- Hệ số xe máy trong nghiên cứu Hà Nội: 0,33 (đoạn đèn xanh bão hòa) [CH, snippet].

**Đề xuất PCU dùng tạm (chưa xác minh với TCVN):** xe máy 0,3; xe con 1,0; buýt 2,0; xe tải 2,0 [Ư, gần với bảng 4054 và nghiên cứu HN].

**Ngưỡng LOS:** không tìm được bảng LOS đô thị Việt Nam. Dùng tạm tỉ lệ tốc độ/tốc độ tự do (v/v_f) theo kiểu HCM [Ư, kiến thức nền, không có URL]:
- A: ≥ 0,85; B: 0,67-0,85; C: 0,50-0,67; D: 0,40-0,50; E: 0,30-0,40; F: < 0,30.
- Tốc độ tự do Hà Nội trục chính (ngoài giờ) chưa có số liệu; đo bằng GPS hoặc camera.

## 6. Độ tin cậy tổng hợp

| Hạng mục | Độ tin cậy |
|---|---|
| Tỉ lệ xe máy/ô tô | Trung bình-cao (nhiều nguồn trùng ~82-92% xe máy) |
| Lưu lượng CĐ sáng Xuân Thủy | Thấp-trung bình (đếm 2014, trước metro) |
| Lưu lượng các trục còn lại | Thấp (không có số liệu, ước lượng) |
| Tốc độ CĐ nội đô | Trung bình (2026, không phải trục đích) |
| Tuyến buýt đi qua bbox | Thấp (chưa xác nhận lộ trình) |
| Tham số SUMO xe máy | Thấp-trung bình (Thái Lan, snippet) |
| PCU, LOS | Thấp (chưa đọc được bảng gốc) |

## Việc cần làm
1. Đếm tại chỗ 2 giờ CĐ mỗi nút (15 phút/lần) để có veh/h theo hướng và loại xe.
2. Lấy danh sách tuyến buýt có lộ trình từ Transerco / Sở GTVT Hà Nội.
3. Đọc bảng PCU trong TCVN 13592:2022 và bảng LOS trong TCXDVN 104:2007 từ thuvienphapluat.
4. Đọc bảng vType đầy đủ trong SUMO 2020 PDF và "Vehicle Type Parameter Defaults" để điền maxSpeed theo vClass.

## Câu hỏi còn mở
- Tuyến buýt nào đi qua Xuân Thủy, Cầu Giấy, Trần Đăng Ninh, Nguyễn Phong Sắc, Phạm Văn Đồng, Hồ Tùng Mậu, Tô Hiệu và tần suất giờ CĐ?
- Lưu lượng hiện tại (2025-2026) trên Xuân Thủy sau khi metro đã hoàn thành chưa?
- Bảng PCU và LOS chính thức trong TCVN 13592:2022 là bao nhiêu?
- Bộ tham số xe máy Việt Nam đã được công bố chưa (chưa tìm thấy)?

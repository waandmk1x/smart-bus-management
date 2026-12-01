# Phase 06 - Nghiệm thu, tài liệu, tuning

## Context Links
- Tất cả phase trước; `docs/` (nếu có) để cập nhật roadmap/changelog

## Overview
Priority P2. Status pending. Script đo tiêu chí, README chạy 1 lệnh, chốt cấu hình RAM.

## Key Insights
- Mọi chỉ số đo được bằng DB + offset Kafka + dòng metric Spark; không thêm Prometheus (YAGNI).

## Requirements
`realtime/tools/verify-acceptance.py` (chạy trong image simulation) in bảng PASS/FAIL sau khi stack chạy 30 phút với peak-am:
| Tiêu chí | Cách đo | Ngưỡng |
|---|---|---|
| Tốc độ giờ cao điểm | AVG tốc độ trọng số xe của đoạn Xuân Thủy/Cầu Giấy (tên đường trong road_segment) từ stats 15 phút cuối | 6-16 km/h |
| Mật độ | vehicles/km/lane Xuân Thủy so với calibration report | trong +-25% |
| Cơ cấu xe | tổng veh_* trong stats | xe máy 85 +-3 điểm % |
| Thông lượng | chênh offset 3 topic trong 60 s | snapshot >= 0,95 x số xe/s; không lag consumer tăng |
| Trễ sự kiện -> DB | updated_at - last_event_at; received_at - recorded_at | p95 <= 5 s, p50 <= 3 s |
| Spark | triggerExecution từ dòng metric | p95 < trigger 2 s |
| Dashboard | /api/traffic đổi giá trị liên tiếp, thời gian phản hồi | cập nhật <= 4 s, < 100 ms |
| Ổn định | docker stats 30 phút | tổng RSS < 7 GB, không OOM/restart |
README `realtime/README.md` (tiếng Việt): yêu cầu, lệnh up/down, profile, scale, xem dashboard, phpMyAdmin, xử lý sự cố (xóa volume khi đổi CLUSTER_ID), giới hạn đã biết.

## Architecture
Script chỉ đọc (dash_reader + Kafka admin offsets + `docker logs` hoặc file log mount). Kết quả ghi `plans/.../reports/acceptance-run-N.md`.

## Related Code Files
Tạo: `realtime/tools/verify-acceptance.py`, `realtime/README.md`. Sửa (docs-manager): `docs/development-roadmap.md`, `docs/project-changelog.md` nếu tồn tại.

## Implementation Steps
1. Viết script; thử trên tải thấp để kiểm tra logic.
2. Chạy peak-am 30 phút, ghi kết quả; chỉnh scale/heap nếu fail.
3. Chạy offpeak 15 phút kiểm tra tốc độ >= 20 km/h.
4. README, nhờ 1 thành viên chạy thử trên máy sạch.
5. Review code (code-reviewer), tester chạy script.

## Todo List
- [ ] verify-acceptance.py
- [ ] Chạy 30 phút peak-am, báo cáo
- [ ] README + thử máy sạch
- [ ] Cập nhật docs

## Success Criteria
- 8/8 tiêu chí PASS, hoặc FAIL có giải thích và scale được ghi vào README.
- Máy sạch chạy được bằng `docker compose up -d` + 1 lệnh seed.

## Risk Assessment
- Dải mục tiêu dựa số liệu 2014/ước lượng: ghi rõ độ tin cậy trong báo cáo nghiệm thu.
- Đồng hồ DATETIME chỉ đến giây: độ phân giải đo trễ là 1 s.

## Security Considerations
- Không in mật khẩu trong log/báo cáo; `.env` nằm trong .gitignore.

## Next Steps
Tùy chọn sau này: đếm giao thông thực để thay số ước lượng; tích hợp dashboard vào backend chính; exactly-once cho ridership.

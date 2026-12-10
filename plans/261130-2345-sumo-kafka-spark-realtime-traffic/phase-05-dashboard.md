# Phase 05 - Dashboard

## Context Links
- phase-01 (bảng, view v_bus_realtime), phase-04

## Overview
Priority P2. Status pending. Server Python stdlib + pymysql, API JSON; trang Leaflet poll 2 s. Cổng 8090, độc lập frontend/*.

## Key Insights
- Hình học tĩnh (1.262 đoạn) tải 1 lần, cache; mỗi 2 s chỉ tải số liệu (~50 KB).
- Đoạn không có dòng live hoặc `updated_at` cũ > 30 s = trống, tô xám/xanh nhạt.

## Requirements
API (SELECT only, dash_reader):
- `GET /api/segments` hình học + tên + free_flow (cache).
- `GET /api/traffic` live: segment_id, vehicles, density, speed, los.
- `GET /api/buses` từ v_bus_realtime (is_online=1) kèm route_code.
- `GET /api/kpi` tổng xe, tốc độ TB trọng số xe, % đoạn LOS E/F, 5 đoạn tắc nhất, số buýt online, lượt lên xe 5 phút, trễ pipeline TB (updated_at - last_event_at), top tuyến theo lượt lên.
- `GET /api/history?segment_id=` 60 phút từ stats cho biểu đồ nhỏ (tùy chọn nhưng rẻ).
UI: bản đồ OSM, polyline tô LOS A-F (bảng màu chuẩn, có chú giải), marker buýt, thẻ KPI, bảng top tắc nghẽn; chỉ báo dữ liệu cũ nếu poll lỗi hoặc không có dữ liệu mới > 10 s.

## Architecture
`ThreadingHTTPServer`, 1 kết nối pymysql mỗi request (hoặc pool nhỏ), truy vấn có LIMIT; trả JSON UTF-8; tĩnh phục vụ index.html/js/css.

## Related Code Files
Tạo: `realtime/dashboard/Dockerfile`, `dashboard-server.py`, `dashboard-queries.py`, `index.html`, `dashboard.js`, `dashboard.css`. compose: service `dashboard` (python:3.11-slim, mem_limit 128m).

## Implementation Steps
1. Server + 3 endpoint cốt lõi, kiểm tra bằng curl.
2. Trang bản đồ + màu LOS + buýt.
3. KPI + top tắc nghẽn + history.
4. Trạng thái lỗi/trống.

## Todo List
- [ ] Endpoint segments/traffic/buses/kpi
- [ ] Bản đồ + chú giải
- [ ] KPI + top tắc
- [ ] Xử lý dữ liệu cũ

## Success Criteria
- Mỗi API < 100 ms ở tải peak (đo bằng curl -w).
- Tô màu thay đổi sau <= 4 s kể từ khi mật độ đổi; số xe đồng thời trên KPI sai khác <= 10% so với SUMO log.
- Mở trang trên Chrome không lỗi console; chạy được ở màn hình hẹp.

## Risk Assessment
- 1.262 polyline vẽ lại mỗi 2 s: chỉ `setStyle`, không tạo lại.
- Tile OSM giới hạn sử dụng: giữ attribution, tải nhẹ.

## Security Considerations
- Chỉ đọc; không có đầu vào ghi; tham số segment_id ép int; bind 127.0.0.1 mặc định; không CORS mở.

## Next Steps
Phase 06 nghiệm thu.

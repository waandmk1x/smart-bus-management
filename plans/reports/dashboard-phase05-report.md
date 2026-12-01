# Báo cáo Phase 05 - Dashboard

Trạng thái: hoàn thành, đã chạy thử với DB dev (60 đoạn, 5 xe buýt) và với DB thật (rỗng, qua dash_reader).

## File (realtime/dashboard/)
Dockerfile, dashboard-server.py (71 dòng), dashboard-queries.py (~115), index.html, dashboard.js (~125), dashboard.css.

## Chạy
cd realtime && docker compose up -d --build dashboard  ->  http://127.0.0.1:8090

## API (GET, chỉ đọc)
- /api/segments: [{id,name,type,len,lanes,ff,geo}] cache RAM 10 phút + Cache-Control 300 s (không cache khi rỗng).
- /api/traffic: {rows:[[segment_id,xe,mật_độ,tốc_độ,LOS]]} chỉ dòng updated_at < 30 s.
- /api/buses: từ v_bus_realtime is_online=1.
- /api/kpi: tổng xe, tốc độ TB trọng số xe, số đoạn theo LOS, % E/F, top 5 tắc, xe buýt online, lượt lên 5 phút, top tuyến, pipeline_s (updated_at - last_event_at TB), data_lag_s (NOW(3) - MAX(updated_at)).
- /api/history?segment_id=N: 60 phút từ traffic_segment_stats. segment_id không phải số -> 400.
- Lỗi DB/timeout -> 503 JSON (đã thử sai mật khẩu: 503, trang tĩnh vẫn 200). max_statement_time=3 s, connect_timeout 3 s.

## Kết quả thử (DB dev, 60 đoạn)
- Thời gian phản hồi (curl, localhost): traffic ~3 ms, buses ~3 ms, kpi ~6-10 ms, segments ~9 ms lần đầu. Mọi API << 100 ms.
- Payload: segments 10,8 KB (60 đoạn, một lần), traffic 1,2 KB, buses 0,5 KB, kpi 0,7 KB. Ngoại suy 1.262 đoạn: traffic ~25 KB/2 s, segments tải 1 lần.
- Trình duyệt: bản đồ vẽ đúng 6 màu LOS, marker buýt + popup, KPI, chú giải; không lỗi console. Đổi LOS 1 đoạn trong DB: màu và vị trí xe đổi sau <= 1 poll (<= 2 s). Dòng live cũ > 30 s tự về xám; chỉ báo "Dữ liệu cũ N s" đỏ. Điện thoại 375 px: bản đồ trên, KPI dưới, ổn.
- Container dashboard thật: RAM 12 MiB / 128 MiB.
- Chưa đo: tải 1.262 đoạn thật, sai khác số xe so với SUMO log (chờ dữ liệu Spark).
- Đã xóa DB dev, container và image dev.

## Lệch plan / còn mở
- Chưa có biểu đồ nhỏ history trên UI (API đã có; plan ghi tùy chọn).
- boardings_5m là tổng top-5 tuyến (LIMIT 5); nếu >5 tuyến có lượt lên thì thiếu. Sửa bằng 1 truy vấn SUM riêng nếu cần.
- Dockerfile pin pymysql 1.1.1 và chạy USER nobody. Cần mạng để Leaflet/tile OSM tải từ unpkg/openstreetmap.
- Không cần sửa compose hay schema.
- Tên field bus.heading chưa dùng để xoay marker.

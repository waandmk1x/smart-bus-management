---
title: "Chuyển toàn bộ dự án sang schema 21 bảng của người dùng (csdl.sql)"
status: completed
created: 2026-12-06
---

# Chuyển sang schema của người dùng

Nguồn: `csdl.sql` + `CSDL_Mô tả chi tiết các bảng.docx` của người dùng (bản sao: `original-user-schema.sql`,
`original-user-schema-description.docx` trong thư mục này).
Nguyên tắc: GIỮ NGUYÊN tên bảng/cột/kiểu/ràng buộc/thủ tục; chỉ sửa chỗ làm hệ thống realtime chạy SAI hoặc thiếu dữ liệu bắt buộc;
mọi chỗ sửa ghi vào `database/ghi-chu-thay-doi-schema.md`. Các bảng cũ do mình đặt (gps_record, bus_live_location, road_segment,
traffic_segment_live/stats, ridership_stats, v_bus_realtime...) bị BỎ hẳn, không giữ song song.

## HỢP ĐỒNG chung (mọi phần code dựa vào đây)
`database/schema.sql` ĐÃ XONG (lead áp bằng script, đã import OK trên MariaDB 10.4, 21 bảng + 6 routine). Mỗi chỗ sửa có nhãn
`[SỬA n]`/`[THÊM n]` trong file. Tên bảng viết HOA; DB Docker chạy `--lower-case-table-names=1` như XAMPP/Windows.
1. [THÊM] SEGMENT + `external_ref VARCHAR(64) NULL` UNIQUE = id edge SUMO.
2. [THÊM] STOP + `external_ref VARCHAR(64) NULL` UNIQUE = id busStop SUMO.
3. [SỬA] GPS_LOG.gps_id INT -> BIGINT; + UNIQUE `uq_gps_bus_time (bus_id, recorded_at)`.
4. [SỬA] PASSENGER_LOG + UNIQUE `uq_paxlog_trip_stop_time (trip_id, stop_id, recorded_at)` + KEY `idx_paxlog_recorded`.
5. [THÊM] TICKET_SCAN + KEY `idx_scan_code_time (scanned_code, scanned_at)` + KEY `idx_scan_time (scanned_at)` (sau review).
6. [SỬA] sp_ingest_gps_signal: chữ ký giữ nguyên; GPS_LOG trùng (bus_id, recorded_at) thì bỏ qua.
7. [SỬA] sp_record_passenger_count: chữ ký giữ nguyên; trùng (trip_id, stop_id, recorded_at) thì không làm gì; có transaction.
8. [SỬA] sp_validate_and_scan_ticket: chữ ký + OUT giữ nguyên; transaction + `FOR UPDATE` dòng vé; lượt quẹt gửi lại
   (cùng scanned_code, bus_id, scanned_at) trả result cũ, không trừ lượt lần 2; lỗi SQL thì ROLLBACK + RESIGNAL.
9. [SỬA] sp_generate_crowd_predictions: chữ ký giữ nguyên; dự báo = TB số khách TRÊN XE sau trạm (cộng dồn, window function).
10. [THÊM] TRAFFIC_STATUS + `vehicle_count INT NULL` (CHECK >= 0): tổng số xe trên đoạn ở lần đo -> mật độ, lưu lượng.
11. [SỬA] sp_validate_and_scan_ticket: dòng `status` so với `v_rides_used`/`v_max_rides` đã khóa (vé N lượt dùng đủ N lượt).
Không đổi: ENUM active/inactive, FLOAT, PK ROUTE_STOP, ROUTE_STOP/SCHEDULE.direction ENUM('outbound','inbound'), DROP/CREATE DATABASE.

Cách hiểu đã chọn (ghi vào file ghi chú):
- TRIP.status: 'active' = chưa kết thúc (đã lên kế hoạch hoặc đang chạy), 'inactive' = đã kết thúc/hủy.
  Đang chạy = status 'active' AND actual_dep_time NOT NULL AND actual_arr_time IS NULL. Hủy = 'inactive' AND actual_dep_time IS NULL.
- TRIP được tạo TRƯỚC giờ chạy (cửa sổ lên kế hoạch 30 phút, bus + tài xế gán sẵn) để event dự báo kịp sinh CROWD_FORECAST
  trước khi xe xuất bến; lúc xe xuất bến ghi actual_dep_time; hết tuyến ghi actual_arr_time + 'inactive'.
- TRAFFIC_STATUS: r = avg_speed / ROAD.speed_limit (NULL -> 50): smooth r >= 0,5; moderate 0,3–0,5; heavy 0,15–0,3; blocked < 0,15.
  Đoạn không có xe trong cửa sổ: avg_speed = speed_limit, smooth, active_buses 0, vehicle_count 0.
  measured_at = giờ sự kiện mới nhất của cửa sổ; upsert không ghi đè bằng lần đo cũ hơn (phát lại sau restart).
- BUS_STATE.signal_status: GPS mới <= 15 s -> 'online', 15–60 s -> 'estimated', > 60 s -> 'offline' (event DB mỗi 10 s).
- Dự báo độ đông: event DB mỗi 10 phút gọi sp_generate_crowd_predictions(CURDATE()).
- Thời gian: event time = epoch ms giờ thật; ghi DB dạng DATETIME giờ +07:00, CẮT về giây (không để engine tự làm tròn).

Môi trường realtime (không nằm trong schema.sql): `realtime/db/init-users.sh` (sim_writer: SELECT/INSERT/UPDATE/DELETE/EXECUTE;
dash_reader: SELECT 11 bảng dashboard dùng + EXECUTE ON FUNCTION fn_get_crowd_level, fn_calc_final_ticket_price); `realtime/db/realtime-events.sql`
(2 event trên, mount 03); compose service db thêm `--lower-case-table-names=1`.

Kafka:
- traffic.vehicle.snapshot (giữ nguyên): `{"v","e"(edge SUMO),"p","s"(m/s),"c"(moto|car|truck|bus|other),"ts"}`, 1 Hz mỗi xe.
- bus.gps (đổi): `{"bus_id","trip_id","segment_id","next_stop_id","lat","lon","speed_kmh","heading"(int 0-359),"eta_seconds","ts"}`,
  5 s/lần; segment_id/next_stop_id là id DB (map qua external_ref), null nếu chưa biết.
- bus.ticket.scan (đổi): `{"code","bus_id","trip_id","stop_id","ts"}`.
- bus.passenger.count (MỚI): `{"trip_id","stop_id","boarded","alighted","ts"}`, 1 bản ghi mỗi lần xe rời trạm.
Spark: snapshot -> TRAFFIC_STATUS (upsert mọi đoạn); bus.gps -> CALL sp_ingest_gps_signal;
scan -> CALL sp_validate_and_scan_ticket(..., @r); passenger.count -> CALL sp_record_passenger_count.

## Quy tắc cho mọi phần
- Chú thích/tài liệu tiếng Việt có dấu; file code < 200 dòng; sửa thẳng file cũ, file không còn dùng thì XÓA.
- Chỉ sửa file mình sở hữu. Cần đổi hợp đồng -> ghi vào báo cáo, không tự sửa phần khác.
- Không ghi mật khẩu vào file; dùng biến môi trường (`realtime/.env` có sẵn, không commit).
- KHÔNG chạy `docker compose up` cả stack (lead làm bước ghép). Test bằng container riêng, tên bắt đầu `sbm-t-<phần>-`,
  `--innodb-buffer-pool-size=64M`, xóa khi xong. Máy 16 GB, Docker 8 GB: tối đa 2–3 container nhỏ mỗi phần.

## Phân công (song song, mỗi phần 1 thư mục)
| Phần | File sở hữu | Trạng thái |
|---|---|---|
| Schema | database/schema.sql | xong (lead); [SỬA 11] áp sau khi người dùng xác nhận |
| CSDL | database/data.sql, realtime-load-test.sql, ghi-chu-thay-doi-schema.md; realtime/db/*; service `db` trong compose | xong |
| Mô phỏng | realtime/simulation/* | xong |
| Spark | realtime/streaming/* | xong; lead sửa tràn Metaspace khi ghép |
| Dashboard + nghiệm thu | realtime/dashboard/*, realtime/tools/* | xong; lead sửa marker xe buýt khi ghép |
| Ghép, test end-to-end, tài liệu | README, plan, kafka/ | xong: nghiệm thu lần 2 16 PASS / 2 FAIL (giới hạn SUMO) / 2 SKIP (`reports/acceptance-run-2.md`); schema cuối 74/74 ở cả 8 tổ hợp |
| Khung báo cáo CSDL (LaTeX) | docs/bao-cao-csdl/* | xong: 47 trang, biên dịch XeLaTeX sạch; còn chỗ chữ đỏ `[...]` để nhóm tự điền |

## Sửa khi ghép (lead)
- Spark tràn Metaspace sau ~3 phút (trần 160 MB, nền driver 4 query ~150 MB; lọc giờ bằng `current_timestamp()` trong
  plan làm mỗi lô biên dịch class codegen mới). Sửa: lọc giờ ở driver sau khi gộp, trần 256 MB, `-XX:+ExitOnOutOfMemoryError`
  để container tự restart thay vì treo.
- Marker xe buýt trên dashboard thành vệt trắng (div rỗng cao 4 px): thêm width/height 100% cho `.bus-icon`.

## Sửa sau code review (lead)
Chi tiết và lý do từng điểm: `reports/code-review-report.md`. Tóm tắt:
- Simulator đặt lại `BUS_STATE.passenger_count = 0` lúc xuất bến và hết chuyến (số khách không còn trôi khi mất tin);
  thêm tiêu chí nghiệm thu kiểm số khách trên xe khớp PASSENGER_LOG.
- KPI khách lên xe 5 phút cộng đủ mọi tuyến; không tạo TRIP trùng khi chỉ số kế hoạch bị lùi.
- `dash_reader` chỉ SELECT 11 bảng; TICKET_SCAN thêm chỉ mục `scanned_at` (gộp vào [THÊM 5]).
- Mật độ bỏ đoạn < 20 m; seed dùng chuỗi tiếng Việt; dọn mã chết; ghi chú schema cập nhật số dòng và trạng thái [SỬA 11].

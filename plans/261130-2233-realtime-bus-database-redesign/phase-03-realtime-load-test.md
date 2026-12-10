# Phase 03 - Test realtime và tải

## Context Links
- [phase-01](phase-01-schema.md), [phase-02](phase-02-seed-data.md).

## Overview
- Priority: P1. Status: pending. Effort: 4h. File mới duy nhất: `database/realtime-load-test.sql`; tải đo bằng `mysqlslap` chạy trong container.

## Key Insights
- Hai loại test khác nhau: (A) đúng đắn bằng SQL + SIGNAL; (B) tải/tranh chấp bằng mysqlslap (nhiều kết nối thật). Một file SQL không tạo được tranh chấp.
- Mặc định XAMPP `innodb_flush_log_at_trx_commit=1` + buffer pool nhỏ: ghi từng dòng autocommit bị giới hạn bởi fsync (vài trăm/s). Phải đo cả ghi từng dòng và ghi lô 100 dòng, ở cấu hình mặc định và cấu hình khuyến nghị (`innodb_buffer_pool_size=256M`, `flush_log_at_trx_commit=2` cho demo).
- Test chạy trên DB riêng `smart_bus_test` (nạp schema + data), không đụng DB nhóm.

## Requirements
- Test đúng đắn (mỗi mục = 1 assert, lỗi thì SIGNAL):
  1. GPS trùng (bus_id, recorded_at) -> không thêm dòng, không lỗi (ODKU).
  2. Bản ghi đến trễ (cũ hơn) -> gps_record có, bus_live_location không lùi.
  3. trip_id tự gán đúng chuyến running; xe không có chuyến -> NULL.
  4. Dữ liệu sai bị chặn: lat=999, speed=-1, bus_id lạ, xe inactive, recorded_at +1 giờ tương lai.
  5. Vé: ok, duplicate (cùng xe < 10 s), already_used, unpaid, cancelled, not_found, wrong_trip, no_active_trip; log đủ cho cả lượt bị từ chối.
  6. UNIQUE: hai chuyến running cùng xe/cùng tài xế bị chặn; sp_generate_trips chạy 2 lần không nhân đôi; trùng ghế bị chặn.
  7. sp_maintain_gps_partitions: thêm ngày mới, DROP ngày cũ, dữ liệu trong p_max chuyển đúng partition.
  8. EXPLAIN truy vấn quỹ đạo (bus_id + khoảng ngày) chỉ ra `partitions` = 1 và dùng PRIMARY; v_bus_realtime không full scan bảng lớn.
  9. Bulk insert 100k dòng (bảng số tạm cross join, không dùng `seq_` vì không có trên MySQL) rồi lặp assert 8.
- Test tải (mysqlslap, `--concurrency` 1/10/50):
  - Ghi GPS 1 dòng; ghi lô 100 dòng, `recorded_at` ngẫu nhiên trong cửa sổ quá khứ hợp lệ để tránh va PK; ghi ttổng >= 100k dòng.
  - Vừa ghi vừa đọc v_bus_realtime (hỗn hợp 90/10).
  - Quẹt vé: 200 lần CALL cùng 1 mã với concurrency 20 -> `COUNT(*) WHERE result='ok'` đúng 1; và 200 mã khác nhau -> 200 `ok`.
- Ghi lại kết quả (rows/s, p95 nếu có) vào bảng trong phase này khi chạy xong; so MariaDB 10.4 và MySQL 8.0.

## Architecture
`docker run mariadb:10.4` (+`mysql:8.0` cổng khác) -> `docker exec -i ... mysql smart_bus_test < schema.sql`, `data.sql`, rồi `realtime-load-test.sql`; mysqlslap: `docker exec ... mysqlslap --query=<file> --delimiter=";" --concurrency=... --iterations=3`. Số liệu sau mỗi lượt kiểm bằng COUNT + `SHOW ENGINE INNODB STATUS` (deadlock).

## Related Code Files
- Tạo: `database/realtime-load-test.sql` (assert + dọn dẹp dữ liệu test + thủ tục trợ giúp test tự DROP cuối file).

## Implementation Steps
1. Nạp schema/data vào DB test trên cả hai engine.
2. Viết assert theo thứ tự yêu cầu 1-9; chạy đến khi cả hai engine xanh.
3. Viết file query cho mysqlslap (ghi lẻ, ghi lô, đọc, quẹt vé); chạy 3 mức concurrency.
4. Lặp ở cấu hình tuned; ghi bảng kết quả; kiểm deadlock/ lỗi 1213.

## Todo List
- [ ] 9 nhóm assert pass trên 10.4 và 8.0
- [ ] Throughput ghi lẻ / lô / hỗn hợp
- [ ] Tranh chấp quẹt vé đúng 1 `ok`
- [ ] Bảng kết quả + khuyến nghị my.ini

## Success Criteria
- Assert xanh cả hai engine; ghi lô >= 2.000 dòng/s ở cấu hình tuned; quẹt vé không có lượt `ok` thứ hai; không deadlock không xử lý được (có retry).
- Nếu không đạt: ghi trung thực con số đạt được, không hạ ngưỡng ngầm.

## Risk Assessment
- Docker trên máy dev khác XAMPP (đĩa, CPU) -> con số chỉ mang tính tương đối; ghi rõ cấu hình khi báo cáo.
- RAND() trong mysqlslap tạo va chạm PK -> dùng cửa sổ thời gian đủ rộng (>= 5 ngày giây) và vẫn nằm trong partition hiện có.

## Security Considerations
- Chỉ chạy trên DB test cô lập; không dùng dữ liệu thật; container root password không đưa vào repo.

## Next Steps
- Số liệu feed vào hướng dẫn tuning ở phase 4.

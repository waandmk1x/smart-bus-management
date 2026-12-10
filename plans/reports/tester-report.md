# Báo cáo kiểm thử: CSDL Smart Bus

Ngày: 2026-11-30. Engine: MariaDB 10.4.34 (sbm-mariadb104), MySQL 8.0.46 (sbm-mysql80). DB `smart_bus_test`, utf8mb4_unicode_ci. Docker trong VM OrbStack: số đo chỉ tham khảo. Không sửa file SQL nào.

## 1. Tổng hợp

| Hạng mục | MariaDB 10.4.34 | MySQL 8.0.46 |
|---|---|---|
| PASS realtime-load-test (kỳ vọng 40) | 40/40, không FAIL/ERROR | 40/40, không FAIL/ERROR |
| Ghi lô GPS 60.000 điểm (test SQL, lô 200) | 3,70 s, 16.228 dòng/s | 6,00 s, 10.006 dòng/s |
| Bản đồ realtime / quỹ đạo 1 xe | 0,4 ms / 0,2 ms | 0,6 ms / 0,2 ms |
| Quẹt vé đồng thời (20 client, vé lượt) | 1 accepted, 4 duplicate, 15 used_up; rides_used=1; 0,026 s | 1 accepted, 2 duplicate, 17 used_up; rides_used=1; 0,270 s |
| mysqlslap 2b, flush=1 | 5,095 s; 3.925 lần ghi/s; 3.909 dòng mới/s (19.914 dòng) | 8,323 s; 2.403 lần ghi/s; 2.393 dòng mới/s (19.912 dòng) |
| mysqlslap 2b, flush=2 | 0,726 s; 27.548 lần ghi/s; 27.410 dòng mới/s (19.899 dòng) | 5,599 s; 3.572 lần ghi/s; 3.554 dòng mới/s (19.902 dòng) |
| Nhất quán live vs MAX(gps), JOIN như yêu cầu | 0 lệch | 0 lệch |
| Nhất quán nghiêm, LEFT JOIN | 1 lệch (bus 2) | 1 lệch (bus 2) |
| Phân vùng quét, truy vấn gốc | p20261130, p20261201, p20261202, p20261203, pmax; key PRIMARY; rows 315 | p20261130, p20261201, p20261202, p20261203, pmax; key PRIMARY; rows 310 |
| Phân vùng quét, có thêm cận trên | p20261130 | p20261130 |
| Nạp lại schema + data lần 2 | exit 0, không lỗi | exit 0, không lỗi |

flush_log_at_trx_commit: đã đặt 2 rồi trả về 1 trên cả hai engine (xác nhận = 1).

## 2. Chi tiết

- **Test SQL:** 40 PASS mỗi engine. Bảng đo cuối file: MariaDB `60000 | 3.70 | 16228 | 0.4 | 0.2`; MySQL `60000 | 6.00 | 10006 | 0.6 | 0.2`.
- **2a, quẹt vé đồng thời:** đạt. Output MariaDB: `accepted 1`, `duplicate 4`, `used_up 15`, `rides_used 1`. MySQL: `accepted 1`, `duplicate 2`, `used_up 17`, `rides_used 1`.
- **2b, ghi GPS đồng thời:** không có lỗi hay deadlock trong output mysqlslap. Mysqlslap không liệt kê lỗi từng câu, nên kiểm tra bằng số dòng: 80.266 − 60.352 = 19.914 (MariaDB), 80.264 − 60.352 = 19.912 (MySQL). Thiếu 86 và 88 dòng so với 20.000 là do `ON DUPLICATE KEY` bỏ trùng (bus_id, recorded_at). Đây là hành vi thiết kế, nhưng bị bỏ im lặng.
- **Nhất quán (JOIN theo yêu cầu):** 0 lệch trên cả hai engine.

## 3. Bất thường (output nguyên văn)

**B1. Nhất quán nghiêm có 1 lệch, cả hai engine.** Truy vấn LEFT JOIN:
```
mismatched_strict
1
bus_id	recorded_at
2	2026-11-25 22:58:16
```
(MySQL: `2	2026-11-25 22:58:25`.) Nguyên nhân: bus 2 có dòng `bus_live_location` từ data.sql, còn GPS của bus 2 đã bị `DROP PARTITION` ở phần E (hạn lưu 2 ngày). Truy vấn JOIN theo yêu cầu bỏ qua xe này nên báo 0 lệch. Đây là hệ quả thiết kế (vị trí realtime không theo hạn lưu GPS), không phải lỗi trigger. Cần quyết định có chấp nhận hay không.

**B2. Partition pruning không chỉ quét hôm nay.** `EXPLAIN PARTITIONS` (MariaDB):
```
id	select_type	table	partitions	type	possible_keys	key	key_len	ref	rows	Extra
1	SIMPLE	gps_record	p20261130,p20261201,p20261202,p20261203,pmax	range	PRIMARY	PRIMARY	9	NULL	315	Using where
```
MySQL `EXPLAIN` cho cùng danh sách phân vùng, `key: PRIMARY`, `rows: 310`. Nguyên nhân: truy vấn chỉ có cận dưới `recorded_at >= NOW() - INTERVAL 1 HOUR`, nên optimizer giữ các phân vùng tương lai (rỗng) và pmax. Khi thêm cận trên (`AND recorded_at < NOW() + INTERVAL 1 SECOND`), cả hai engine chỉ quét `p20261130`. Không phải lỗi schema.

**B3. Chênh lệch dòng do bỏ trùng im lặng.** Xem mục 2b. Không phải lỗi, chỉ ghi nhận.

**B4. flush=2 nhanh hơn flush=1 gấp ~5 lần trên MariaDB (0,726 s so với 5,095 s).** Chênh lệch lớn do fsync trong VM OrbStack; số đo chỉ tham khảo.

Không có FAIL, ERROR, hay lỗi nạp lại.

## 4. Đề xuất (không sửa SQL)

1. Truy vấn quỹ đạo: thêm cận trên để chỉ quét đúng phân vùng hôm nay.
2. Quyết định xe không còn GPS trong hạn lưu: giữ dòng live hay xóa/đánh dấu. Ghi rõ trong tài liệu.
3. Thêm kiểm tra LEFT JOIN vào realtime-load-test.sql để không bỏ sót xe như B1.
4. Muốn xác nhận không deadlock: đọc `SHOW ENGINE INNODB STATUS` sau 2b.

## 5. Câu hỏi chưa giải quyết

- Mysqlslap có nuốt lỗi từng câu không? Chưa kiểm tra bằng counter, chỉ suy ra từ số dòng.
- Số liệu flush=2 trên MariaDB có ổn định qua nhiều lần chạy không? Chỉ chạy 1 lần.

## Log

Thư mục log: /private/tmp/claude-501/-Users-apple-Library-Application-Support-Claude-scratch-workspaces-fb2bda4d-15be-49f0-8414-a7ee2d3fdaee-6eced0eb-06d5-47f3-a786-21d89e367b0b-scratch-2026-11-30-1dcf10/a80d77c6-80fb-42c7-ba6b-092f95c5d61c/scratchpad/ (các file `*-load1.log`, `*-schema1.log`, `*-data2.log`, `maria-2b-flush1.log`, `maria-2b-flush2.log`, `mysql-2b-flush1.log`, `mysql-2b-flush2.log`).

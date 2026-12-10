# Báo cáo test CSDL (schema 21 bảng) - tester

Ngày: 2026-12-06. Chỉ chạy test và báo cáo, không sửa file trong repo.

## 1. Kết quả chính

- **8/8 tổ hợp đã chạy xong.** Mỗi tổ hợp: `schema.sql` gốc, `schema-patched.sql` (bản vá [SỬA 11]), `data.sql`.
- **Schema gốc:** 73 PASS, 1 FAIL ở cả 8 tổ hợp. FAIL duy nhất là T-MULTI: "Quẹt vé: cùng giờ nhưng KHÁC xe là lượt quẹt khác, vẫn trừ lượt", thực tế `2|inactive`, kỳ vọng `3|inactive`. Đây là lỗi [SỬA 11] đã được xác nhận.
- **Bản vá:** 74 PASS, 0 FAIL ở cả 8 tổ hợp.
- **Data:** import sạch, 21 bảng, 6 routine, CROWD_FORECAST 96 dòng (34 dòng khác 0), stdout `--batch` rỗng (không có result set, không lỗi #2014).
- **Python:** 27 file trong realtime/ đều compile được, 0 lỗi (kiểm bằng `compile()` trong bộ nhớ, không ghi `__pycache__`).
- Bản cuối (schema đã áp [SỬA 11]) do lead kiểm riêng bằng container `sbm-t-lead-*`. Tester không kiểm bản cuối.

## 2. Bảng 8 tổ hợp

Thời gian là tổng bộ test (gồm phần tải). Gốc / vá = số PASS/FAIL của schema gốc và bản vá.

| # | Engine | lower_case_table_names | sql_mode | Gốc (PASS/FAIL) | Vá (PASS/FAIL) | Thời gian gốc / vá |
|---|---|---|---|---|---|---|
| 1 | mysql 8.0.46 | 1 | strict | 73 / 1 | 74 / 0 | 111 s / 108 s |
| 2 | mariadb 10.4.34 | 1 | strict | 73 / 1 | 74 / 0 | 48 s / 49 s |
| 3 | mysql 8.0.46 | 0 | XAMPP | 73 / 1 | 74 / 0 | 218 s / 208 s |
| 4 | mariadb 10.4.34 | 0 | XAMPP | 73 / 1 | 74 / 0 | 49 s / 49 s |
| 5 | mysql 8.0.46 | 0 | strict | 73 / 1 | 74 / 0 | 101 s / 110 s |
| 6 | mariadb 10.4.34 | 0 | strict | 73 / 1 | 74 / 0 | 51 s / 50 s |
| 7 | mysql 8.0.46 | 1 | XAMPP | 73 / 1 | 74 / 0 | 149 s / 264 s |
| 8 | mariadb 10.4.34 | 1 | XAMPP | 73 / 1 | 74 / 0 | 116 s / 123 s |

Ghi chú: XAMPP = `NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION`, đặt ở mức server. Strict = mặc định của từng engine. Mỗi tổ hợp đã kiểm `lower_case_table_names` và `sql_mode` thực tế.

## 3. Đo tải (bản vá, mysql 8.0.46, lctn=1, strict)

- `sp_ingest_gps_signal`: 20.000 lần trong 87,48 s = 229 lần/giây.
- `sp_validate_and_scan_ticket`: 5.000 lần trong 18,56 s = 269 lần/giây.

Số đo này thấp hơn kết quả ở lần đo đầu (khoảng 450 lần/giây trên MariaDB). Các tổ hợp chạy tuần tự nhưng máy đang tải nặng (stack realtime và container của agent khác đang chạy). Số đo tải của các tổ hợp khác có trong `run2/<tổ hợp>/test-patched.txt`.

## 4. Lỗi và vấn đề đã xử lý

1. **Lỗi driver v1 (đã loại bỏ số liệu của v1).** Đường dẫn bản vá sai (`$ST/csdl` thay vì `scratchpad/csdl`), lệnh import thất bại im lặng, nên lượt "patched" chạy trên schema gốc. Các số "patched 73/1" của báo cáo tạm trước là sai. Driver v2 sửa: đường dẫn đúng, kiểm rc sau mỗi import, kiểm định nghĩa routine (gốc = 0, vá = 1; kết quả 8/8 đúng), chờ MySQL qua TCP, lưu log server trước khi xóa container.
2. **mysql-l1-strict v1 "mất kết nối dòng 238"** (lúc import CREATE TABLE GPS_LOG). Không tái hiện ở v2 (8/8 import rc=0). Theo chỉ đạo lead không chạy lại. Nguyên nhân gốc chưa xác định, vì log server của v1 đã mất.
3. **Lỗi [SỬA 11]:** đã xác nhận ở 8/8 tổ hợp. Bản vá sửa được.

## 5. Môi trường và kiểm tra

- Container test đặt tên `sbm-t-test-<engine>-l<lctn>-<sql_mode>`, không publish port, `--innodb-buffer-pool-size=64M`, chạy tuần tự, đã xóa hết. Kiểm `docker ps -a`: không còn `sbm-t-test-*`.
- Không chạy `docker compose`, không đụng stack `smart-bus-realtime-*`, không đụng container `sbm-t-lead-*` và `sbm-t-review-*` của agent khác.
- Không sửa file nào trong repo (ngoại trừ file báo cáo này).
- Driver và log: thư mục scratchpad `tester/run2/` (`summary2.txt`, từng tổ hợp: `test-schema.txt`, `test-patched.txt`, `import-*.txt`, `routine-*.txt`, `server.log`).
- Script: `tester/run-all2.sh` (driver v2). Driver v1 `tester/run-all.sh` có lỗi, không dùng số liệu của nó.

## 6. Lệnh đã dùng (khái quát)

```bash
docker run -d --name sbm-t-test-<engine>-l<lctn>-<mode> <mariadb:10.4|mysql:8.0> \
  --innodb-buffer-pool-size=64M --lower-case-table-names=<0|1> [--sql-mode=NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION]
docker exec -i <container> mysql -uroot < database/schema.sql
docker exec -i <container> mysql -uroot -N < database/realtime-load-test.sql
docker exec -i <container> mysql -uroot --batch < database/data.sql
python3 (compile() từng file .py trong realtime/, không ghi __pycache__)
```

## 7. Việc còn lại / câu hỏi mở

- Lead cần xác nhận bản cuối đã áp [SỬA 11] vào `database/schema.sql` và chạy lại test (bản cuối do lead kiểm riêng).
- Nguyên nhân mysql-l1-strict v1 mất kết nối chưa rõ. Chỉ cần nếu lỗi tái hiện.
- Bản vá không có comment so với brief. Lead xác nhận sẽ thêm khi áp vào schema.sql.

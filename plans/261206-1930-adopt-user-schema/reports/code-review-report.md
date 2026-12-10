# Code review: chuyển sang schema 21 bảng (06/12/2026)

Agent code-reviewer đọc toàn bộ phần đã đổi, chạy thử thủ tục trên container `mariadb:10.4` riêng và chạy `SELECT`/`EXPLAIN`
chỉ-đọc trên DB của stack đang chạy. Agent không sửa file nào. Lead (phiên chính) xử lý từng điểm như bảng dưới, rồi dựng lại
toàn bộ stack từ đầu (`down -v`, `up --build`) để kiểm.

## Nghiêm trọng
| # | Phát hiện | Xử lý |
|---|---|---|
| N1 | [SỬA 11] chưa áp vào `schema.sql`, trong khi ghi chú và test coi như đã áp. Lỗi gốc có thật: vé 2 lượt quẹt 3 lần ra `VALID, TICKET_INACTIVE, TICKET_INACTIVE`. | Hỏi người dùng trước (lỗi nằm sẵn trong logic gốc); người dùng đồng ý nên đã áp, dạng không phụ thuộc thứ tự gán: dòng `status` dùng `v_rides_used`, `v_max_rides` đã đọc và khóa. Chạy lại bộ test trên bản cuối: 74/74 ở 8 tổ hợp (mục 6.2 ghi chú schema). |
| N2 | `BUS_STATE.passenger_count` trôi: thủ tục chỉ cộng/trừ, không đặt lại; mất tin đếm khách (dựng lại container Spark) thì lệch cộng dồn qua mọi chuyến sau. DB đang chạy có 5/109 xe lệch, 16 xe đã hết chuyến vẫn còn khách. | Đã sửa: simulator đặt `passenger_count = 0` lúc xe xuất bến và lúc hết chuyến (`RESET_PAX`, `sim-trip-planner.py`). Thêm tiêu chí nghiệm thu "BUS_STATE.passenger_count lệch PASSENGER_LOG của chuyến". Stack dựng lại: 77 chuyến đang chạy, 0 xe lệch, 0 xe rảnh còn khách. Không thêm volume checkpoint (Kafka không có volume, offset 2 bên sẽ lệch). |

## Nên sửa
| # | Phát hiện | Xử lý |
|---|---|---|
| S1 | KPI "khách lên xe 5 phút" chỉ cộng 10 tuyến đầu (`LIMIT 10`), 42 tuyến có khách. | Đã sửa: lấy mọi tuyến, cộng hết, cắt top 10 ở Python. |
| S2 | `TICKET_SCAN` không có chỉ mục thời gian, dashboard quét toàn bảng mỗi 2 giây (`EXPLAIN` ra `type=ALL`). | Đã sửa: `KEY idx_scan_time (scanned_at)`, gộp vào [THÊM 5]. Kiểm trên container riêng với 130 nghìn dòng trải 24 giờ: `EXPLAIN` ra `type=range` theo `idx_scan_time`, khoảng 450 dòng thay vì cả bảng. Bảng chỉ vài trăm dòng (stack vừa dựng) thì optimizer vẫn chọn quét toàn bảng vì rẻ hơn, đúng như mong đợi. Không đổi `Promise.all` (có chỉ mục thì truy vấn không còn chạm giới hạn 3 giây). |
| S3 | `dash_reader` đọc được cả DB, gồm `APP_USER.password_hash`, thông tin hành khách, mã vé. | Đã sửa: `GRANT SELECT` riêng 11 bảng dashboard dùng. Kiểm: `SELECT` `APP_USER` bị từ chối (1142), dashboard vẫn chạy. Chưa tách user riêng cho Spark (khuyến nghị). |
| S4 | Dự báo độ đông đọc cả dữ liệu hôm nay, `DELETE` + `INSERT` không nguyên tử. | Không sửa: thiết kế trong thủ tục của người dùng, đã ghi ở mục 5 (khuyến nghị 11, 12) của ghi chú schema. |
| S5 | Chuyến n lỗi (hết xe) mà n+1 tạo được thì chỉ số bị lùi, tick sau tạo lại n+1 thành TRIP trùng treo `active`. | Đã sửa: bỏ qua xe đã có kế hoạch (`if vid in self.plans`). |
| S6 | Xe xuất bến đúng lúc DB chết thì cả chuyến không có dữ liệu, docstring lại nói "DB sống lại thì đồng bộ". | Không thêm cơ chế thử lại (tình huống hiếm); sửa docstring cho đúng hành vi. |
| S7 | Lỗi SQL ngoài `_DATA_ERR` làm Spark phát lại vô hạn. | Không đổi: danh sách đã gồm các lỗi dữ liệu có thể xảy ra; 1406 không thể xảy ra (mã vé đã kiểm <= 32 ký tự trước khi gọi), 1062 do thủ tục xử lý. |
| S8 | Mỗi trigger ghi lại cả 1.262 đoạn (batch khoảng 1 s trên trigger 2 s). | Không đổi: còn dư; tối ưu khi mở rộng mạng. |
| S9 | `realtime/README.md` còn tên bảng cũ. | Đã sửa trước khi báo cáo về (grep không còn). |

## Nhỏ
- Đã sửa:
  - Header `realtime-load-test.sql` cảnh báo không chạy trên DB đang chạy pipeline.
  - Chú thích sai về vé 5 trong `data.sql`.
  - Xóa mã chết: `is_conn_error`, `import math`, tham số `line`, cặp `--config` lặp trong `create-topics.sh`.
  - Mật độ của đoạn < 20 m: dashboard trả NULL, công cụ nghiệm thu bỏ qua khi tính mật độ và lưu lượng.
  - Seed dùng chuỗi tiếng Việt như `data.sql`: `Vé tháng`, `Vé lượt`, `Sinh viên`, `Thường`.
- Không đổi:
  - Định dạng giờ simulator theo `TZ`: compose và Dockerfile đã đặt.
  - `hash(vid)` ngẫu nhiên: chỉ lệch pha GPS.
  - Vòng gửi Kafka không thoát khi Kafka sập.
  - 8 kết nối mỗi `/api/kpi`.
  - GPS cũ hơn tin đếm khách bị bỏ: trễ tối đa 5 giây; ghi chú mục 5.6 đã nêu nguyên nhân.
  - `max_statement_time` chỉ có trên MariaDB: compose cố định MariaDB 10.4.
  - Đổi mật khẩu trong `.env` sau lần khởi tạo đầu không có tác dụng: hành vi chuẩn của entrypoint.
  - Vé lượt cạn sau khoảng 14 giờ: README đã nêu.

## Đã đối chiếu, không thấy lỗi
- Hợp đồng Kafka.
- Ngưỡng `congestion_level` và `signal_status`.
- Cách hiểu `TRIP.status`.
- Tên bảng/cột viết HOA.
- Bất biến (không bus/tài xế nào chạy 2 chuyến).
- Thứ tự gán trong upsert `TRAFFIC_STATUS`.
- Ngữ nghĩa [SỬA 7], [SỬA 8], [SỬA 9].
- Không có SQL injection, XSS, path traversal; không lộ mật khẩu.
- File code đều dưới 200 dòng.

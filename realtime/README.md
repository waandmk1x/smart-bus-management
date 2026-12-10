# Hệ thống giao thông realtime Cầu Giấy – Xuân Thủy

Mô phỏng dòng xe trên mạng đường thật (OpenStreetMap) của khu Cầu Giấy – Xuân Thủy, xử lý luồng dữ liệu bằng
Spark Structured Streaming và hiển thị trên bản đồ realtime. Dữ liệu cuối nằm trong schema 20 bảng của nhóm
(`database/schema.sql`).

```text
SUMO (simulator) ──Kafka──► Spark Structured Streaming (streaming) ──► MariaDB 10.4 (db) ◄── dashboard (Leaflet)
  traffic.vehicle.snapshot : mọi xe, 1 bản ghi/giây   → cửa sổ 10 s → TRAFFIC_STATUS (tốc độ, mức ùn tắc, số xe)
  bus.gps                  : xe buýt, 5 giây/lần       → sp_ingest_gps_signal → GPS_LOG + BUS_STATE
  bus.ticket.scan          : khi xe buýt dừng ở trạm   → sp_validate_and_scan_ticket → TICKET_SCAN + TICKET + BUS_STATE
                             (tap_in khi lên, tap_out khi xuống; số khách trên xe tính từ chính các lượt quẹt)
Simulator tự ghi TRIP (lên kế hoạch trước 30 phút, xuất bến, kết thúc 'completed' -> trigger trg_trip_completed_reset_bus
chốt vé quên quẹt xuống). Event trong DB: mỗi 10 s cập nhật
BUS_STATE.signal_status (online/estimated/offline), mỗi 10 phút gọi sp_generate_crowd_predictions -> CROWD_FORECAST.
```

## Yêu cầu
- Docker Desktop hoặc OrbStack, 4 CPU trở lên. Trần RAM cả stack ~4 GB (thực dùng ~2,5 GB). Máy 8–16 GB đang mở
  nhiều ứng dụng nặng (trình duyệt nhiều tab, Zalo, Spotify...) nên đóng bớt khi chạy: khi macOS hết RAM, máy ảo Docker
  bị nén bộ nhớ và "đóng băng" từng đợt (đã gặp khi thử nghiệm).
- Mạng internet ở lần build đầu (tải image, gói pip, jar Maven) và khi mở bản đồ (Leaflet + tile OSM).

## Chạy nhanh
```bash
cd realtime
cp .env.example .env              # rồi đổi 3 mật khẩu trong .env
docker compose up -d --build      # lần đầu build ~10–15 phút
```
- Dashboard: http://localhost:8090 (bản đồ có dữ liệu sau khoảng 1–2 phút: simulator chạy nhanh giai đoạn khởi động trước).
- Spark UI: http://localhost:4040 · Xem CSDL: `docker compose --profile tools up -d phpmyadmin` rồi mở http://localhost:8081
- Dừng: `docker compose stop` (giữ dữ liệu) · Xóa sạch kể cả CSDL: `docker compose down -v`

DB trong compose là MariaDB 10.4 (giống XAMPP), cổng máy host `127.0.0.1:3307`, chạy `--lower-case-table-names=1`
như XAMPP/Windows. Lúc tạo volume, DB nạp `database/schema.sql`, `db/init-users.sh` (user `sim_writer`, `dash_reader`)
và `db/realtime-events.sql` (2 event), `db/retention-events.sql` (dọn `GPS_LOG` cũ hơn 3 ngày, `TICKET_SCAN` cũ hơn 7 ngày), KHÔNG nạp `data.sql`. Simulator tự seed từ OSM/SUMO: 172 ROAD, 1.262 SEGMENT
(mỗi edge SUMO 1 dòng, `external_ref` = id edge), 105 STOP, 48 ROUTE (403 ROUTE_STOP), 250 BUS, 250 DRIVER,
200 PASSENGER và khoảng 10.560 TICKET giả lập (6.000 vé tháng liên tuyến, 30 vé tháng theo tuyến mỗi tuyến, 3.000 vé lượt, 120 vé lỗi). Đổi `schema.sql` thì phải `docker compose down -v` để DB khởi tạo lại.

## Thành phần
| Service | Thư mục | Việc | Cổng |
|---|---|---|---|
| `kafka` + `kafka-init` | `kafka/` | Kafka 3.9.2 KRaft 1 node; tạo 4 topic (giữ 1 giờ) | 127.0.0.1:9092 |
| `db` | `db/` | MariaDB 10.4; user `sim_writer` (ghi + gọi thủ tục), `dash_reader` (chỉ đọc 11 bảng dashboard dùng + 2 hàm); 2 event | 127.0.0.1:3307 |
| `simulator` | `simulation/` | SUMO 1.28 + libsumo: seed DB, lên kế hoạch chuyến, chạy theo nhịp 1 s thật, phát Kafka | – |
| `streaming` | `streaming/` | Spark 4.0.5 (local[3]), 4 query, ghi DB bằng pymysql (gọi thủ tục của schema) | 127.0.0.1:4040 |
| `dashboard` | `dashboard/` | API JSON + bản đồ Leaflet, poll 2 s | 127.0.0.1:8090 |
| `phpmyadmin` | – | tùy chọn (profile `tools`) | 127.0.0.1:8081 |

Chi tiết từng phần: [simulation/README.md](simulation/README.md); kế hoạch và báo cáo lần chuyển schema:
`../plans/261206-1930-adopt-user-schema/` (thư mục `reports/`).

## Cấu hình (`.env`)
| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `SIM_PROFILE` | `peak-am` | `peak-am`, `peak-pm` hoặc `offpeak` (nhu cầu theo khung giờ) |
| `SIM_SCALE` | `1.0` | hệ số nhu cầu xe thường; máy yếu đặt `0.5` |
| `SIM_SPEED` | `1.0` | **phải bằng 1**: `ts` là giờ thật, nên mật độ/số xe (đếm bản ghi ÷ 10 s) chỉ đúng khi 1 bước mô phỏng = 1 s thật (`SIM_SPEED=2` làm mật độ gấp đôi) |
| `SIM_WARMUP_S` | `900` | số giây mô phỏng chạy nhanh, không phát dữ liệu, để mạng đầy xe trước |

Spark nhận thêm (đặt trong `environment` của service `streaming` nếu cần): `TRIGGER` (mặc định `2 seconds`),
`MAX_OFFSETS_PER_TRIGGER`, `STARTING_OFFSETS` (`latest`), `TOPIC_SNAPSHOT`, `TOPIC_GPS`, `TOPIC_SCAN`.

## Kiểm tra / nghiệm thu
Sau khi chạy ≥ 30 phút với `peak-am`:
```bash
docker compose logs --no-log-prefix --since 35m streaming > spark.log
docker compose run --rm --no-deps -T -v "$PWD/tools:/tools" -v "$PWD/spark.log:/spark.log" --entrypoint python \
  simulator /tools/verify-acceptance.py --spark-log /spark.log
docker stats --no-stream            # RAM từng container (tiêu chí: tổng < 7 GB)
```
Script in bảng PASS/FAIL: tốc độ giờ cao điểm Xuân Thủy + Cầu Giấy (6–16 km/h); lưu lượng q = mật độ × tốc độ ở đoạn
bận nhất Xuân Thủy (bỏ đoạn < 20 m) so với số đếm; tỉ lệ xe máy (85 ± 3 %); thông lượng 3 topic Kafka; độ trễ dữ liệu
trong DB (p50 ≤ 3 s, p95 ≤ 5 s); batch Spark; toàn vẹn dữ liệu (không bus/tài xế chạy 2 chuyến, vé không quá lượt, không vé
in_transit thuộc chuyến đã completed, số khách trên xe khớp số vé in_transit, lượt tap_in VALID khớp `rides_used`); dashboard.
Log simulator (`docker compose logs -f simulator`) in mỗi 10 giây số xe, thời gian bước và msg/s từng topic.

### Kết quả lần nghiệm thu 3 (schema 20 bảng tap_in/tap_out, peak-am, homelab LXC 4 nhân 6 GB, 10/12/2026)
**14 đạt, 3 không đạt, 2 chỉ ghi nhận.**
- **Đạt:** trễ traffic p50/p95 2 s; trễ GPS p50 3 s, p95 5 s; batch Spark p95 707 ms (gps), 705 ms (scan), 518 ms (traffic); dashboard tối đa 26 ms;
  toàn vẹn 0 vi phạm (kể cả vé in_transit thuộc chuyến completed, passenger_count khớp số vé in_transit). RAM cả stack khoảng 1,6 GB.
- Sau 33 phút: 2.219 tap_in VALID, 1.621 tap_out VALID, 75 AUTO_CLOSED, 0 lượt sai trình tự; 523 vé in_transit = tổng passenger_count.
- **Không đạt (SUMO):** tốc độ Xuân Thủy + Cầu Giấy 2,3 km/h (ùn tắc tích tụ), lưu lượng 485 xe/h, tỉ lệ xe máy 80,9 %.

### Kết quả lần nghiệm thu 2 (bản schema 21 bảng cũ, còn PASSENGER_LOG; peak-am, 35 phút sau khi dựng lại từ đầu, MacBook 16 GB)
Chi tiết: `../plans/261206-1930-adopt-user-schema/reports/acceptance-run-2.md`. **16 đạt, 2 không đạt, 2 chỉ ghi nhận.**
- **Đạt:**
  - Cả 5 container chạy liên tục, 0 lần restart; RAM cả stack khoảng 1,5 GB.
  - Trễ dữ liệu giao thông p50 2 s, p95 3 s; trễ GPS buýt p50 4 s, p95 6 s; batch Spark p95 0,75 s (gps, pax, scan), 1,2 s (traffic); dashboard 19 ms.
  - Toàn vẹn dữ liệu đều 0 vi phạm: không bus/tài xế chạy 2 chuyến, vé không quá lượt, số khách trên xe khớp PASSENGER_LOG, lượt VALID khớp `rides_used`.
- **Không đạt (giới hạn của SUMO, đã nêu ở lần 1):** lưu lượng Xuân Thủy 3.329 xe/h so với số đếm 14.000; tỉ lệ xe máy 80,9 %.
- **Tốc độ giờ cao điểm** 6,4 km/h (đạt, sát ngưỡng dưới 6 km/h vì xe tích tụ dần khi giờ cao điểm kéo dài).

### Kết quả lần nghiệm thu 1 (schema cũ trước khi chuyển sang 21 bảng; peak-am, 30 phút, MacBook 16 GB)
Chi tiết: `../plans/261130-2345-sumo-kafka-spark-realtime-traffic/reports/acceptance-run-1.md`.
- **Đạt:**
  - 30 phút ổn định: 0 treo, 0 restart, 0 OOM. RAM đỉnh cả stack 1,65 GB.
  - Kafka ~2.400 msg/s, khớp số xe.
  - Batch Spark p95: 0,65 s (gps/scan), 1,13 s (traffic).
  - Trễ GPS p95 3 s. Dashboard < 25 ms.
- **Chưa đạt (có giải thích):**
  - Tốc độ Xuân Thủy + Cầu Giấy 6,4 km/h ở phút 30, rồi 5,3 km/h ở phút 35, do xe tích tụ dần.
  - Lưu lượng ~1.100 xe/h, so với số đếm ~14.000 (giới hạn SUMO).
  - Tỉ lệ xe máy 81,9% (84,4% nếu không tính buýt).
  - Trễ traffic p50 4 s (p95 4 s đạt).

## Xử lý sự cố
- **Trùng cổng 9092/3307/8090/4040/8081**: tắt dịch vụ đang chiếm cổng hoặc đổi cổng bên trái trong `docker-compose.yml`.
- **Kafka không lên sau khi đổi `CLUSTER_ID`** (hoặc tạo lại Kafka): `docker compose rm -sf kafka streaming` rồi `up -d` lại.
  Kafka không dùng volume nên offset về 0; phải xóa luôn container `streaming` để bỏ checkpoint Spark cũ (offset lớn hơn), nếu không job có thể không đọc gì.
- **Máy chậm, log simulator báo giảm scale**: bình thường (tự giảm tải); muốn nhẹ hẳn thì đặt `SIM_SCALE=0.5`.
- **Batch Spark đầu tiên chậm 5–30 s**: JVM khởi động; nên bật `streaming` trước khi simulator vào nhịp thật.
- **Spark hết bộ nhớ (OutOfMemoryError)**: JVM tự thoát (`-XX:+ExitOnOutOfMemoryError`) và container khởi động lại
  từ checkpoint. Nếu lặp lại, tăng `MaxMetaspaceSize` hoặc `--driver-memory` trong `streaming/Dockerfile`
  (Metaspace nền của driver 4 query khoảng 150–160 MB, trần đang đặt 256 MB).
- **Dashboard báo "Dữ liệu cũ"**: xem `docker compose ps` và log `simulator`/`streaming`.
- **Dựng lại kịch bản từ OSM**: `overpass-api.de` hay quá tải; script dùng mirror. Xem `simulation/README.md`.

## Giới hạn đã biết (đọc trước khi dùng số liệu cho báo cáo)
- **Nhu cầu giao thông là ước lượng**: mốc chính là số đếm Xuân Thủy năm 2014 (trước khi có metro) và tỉ lệ xe toàn
  thành phố; các trục khác chưa có số đo. Xem `../plans/reports/researcher-hanoi-traffic-calibration.md`.
- **SUMO chở được ít xe hơn thực tế**: mô hình xe máy len làn của SUMO thông kém hơn xe máy Hà Nội. Ở 14.000 xe/h mạng
  tắc cứng, nên nhu cầu đã được hạ để tốc độ khớp dải thật. Lưu lượng đo được trên Xuân Thủy ~1.100 xe/h, tức ~8% số đếm.
  Tốc độ và mật độ dùng được, lưu lượng tuyệt đối thì không.
  Hệ quả phụ: xe buýt chạy đúng tần suất thật nên chiếm ~3% số xe (thực tế ~0,7%).
- **Giờ cao điểm kéo dài thì tắc nặng dần**: nhu cầu peak-am hơi vượt sức chứa bền vững. Số xe tăng ~1.500 -> 2.400
  sau 35 phút, tốc độ giảm theo. Muốn ổn định hơn thì hạ `SIM_MAX_VEHICLES` hoặc giảm hệ số `k` trong
  `simulation/demand-profile.json`, rồi chạy lại `calibrate.py`.
- **Hành khách, vé, lượt quẹt lên/xuống là dữ liệu sinh giả lập**; tuyến và trạm buýt lấy từ OSM, tần suất
  chạy tự đặt. Mỗi trạm ~25% khách xuống (trạm cuối xuống hết), 3% khách quên quẹt tap_out và được DB tự chốt
  (`AUTO_CLOSED`) tại trạm cuối khi chuyến chuyển `completed`. Simulator chờ 30 s sau khi xe về bến mới đặt
  `completed`, để các lượt tap_out cuối kịp đi qua Kafka/Spark.
- **Vé lượt cạn dần**: 3.000 vé lượt, mỗi mã quẹt 1 lần. Chạy nhiều ngày thì `docker compose down -v` để seed lại.
- **GPS, quẹt vé là at-least-once**: lỗi kết nối DB làm batch thất bại, Spark không commit offset, job thoát và
  `restart: unless-stopped` dựng lại từ checkpoint rồi phát lại lô đó. Phát lại an toàn vì 2 thủ tục idempotent: gói GPS
  gửi lại không ghi thêm; lượt quẹt gửi lại (cùng mã, xe, loại quẹt, thời điểm) trả kết quả cũ, không trừ lượt và không
  cộng/trừ khách lần 2.
- **Checkpoint Spark nằm trong container `streaming`**: restart giữ checkpoint; tạo lại container (`up --build`, `rm`)
  thì mất, job đọc tiếp từ `latest` và bỏ qua message phát ra trong lúc dừng: GPS_LOG, TICKET_SCAN thiếu các tin đó.
  Vé mất lượt tap_out vẫn được trigger chốt khi chuyến completed; số khách trên xe không cộng dồn sang chuyến sau vì
  simulator đặt lại `BUS_STATE.passenger_count = 0` lúc xe xuất bến và trigger đặt về 0 khi chuyến completed.
- **Giao thông (traffic) không phát lại**: lỗi DB thì bỏ lô, số liệu tự hồi ở lô sau; upsert TRAFFIC_STATUS không ghi đè
  bằng lần đo cũ hơn (`measured_at`). Job restart thì state cửa sổ 10 s trên driver mất, vài giây đầu có thể hụt.
- **TRAFFIC_STATUS chỉ giữ trạng thái hiện tại** (schema không có bảng lịch sử giao thông): dashboard không có biểu đồ
  lịch sử theo đoạn; script nghiệm thu lấy mẫu TRAFFIC_STATUS nhiều lần thay cho bảng lịch sử.
- **Đoạn đường vẽ thẳng** giữa 2 đầu mút (SEGMENT không có cột hình học), nên đường cong thành dây cung trên bản đồ.
- **Mức ùn tắc so với `ROAD.speed_limit`** (lấy tốc độ lớn nhất trong nhóm edge cùng tên đường): đoạn chậm trên đường
  có nhiều mức tốc độ bị coi là đông hơn; cửa sổ 10 s nên hàng xe chờ đèn đỏ hiện "tắc nghẽn" trong lúc chờ.
- Thời gian sự kiện là đồng hồ thật của máy (vì vậy `SIM_SPEED` phải bằng 1). Spark bỏ message giao thông có giờ ngoài
  [-10 phút, +1 phút] và message GPS/vé/đếm khách có giờ ở tương lai quá 1 phút, nên đồng hồ máy phải đúng.
- MariaDB 10.4 đã hết hỗ trợ (EOL) — chọn vì giống XAMPP của nhóm; schema cũng chạy trên MySQL 8.0.

## Chạy lâu dài trên máy chủ (homelab)
- Dựng trong 1 LXC/VM riêng có Docker (cần khoảng 6 GB RAM, 4 nhân, 20 GB đĩa): chép thư mục `realtime/` và `database/schema.sql`,
  tạo `.env` từ `.env.example` với mật khẩu ngẫu nhiên, thêm `DASH_BIND=0.0.0.0`, rồi `docker compose up -d --build`.
- Chỉ cổng dashboard (8090) mở ra mạng; Kafka, DB, Spark UI vẫn chỉ nghe `127.0.0.1`.
- Public ra Internet: đặt proxy hoặc tunnel trước cổng 8090. Dashboard chỉ đọc và dùng user `dash_reader` quyền tối thiểu.
- Dữ liệu cũ được `ev_retention` dọn mỗi 10 phút nên ổ đĩa không đầy dần.
- App quản lý (`backend/` + `frontend/`, service `app`, profile `app`): thêm vào `.env` `COMPOSE_PROFILES=app`, `APP_DB_PASSWORD`,
  `APP_SESSION_SECRET`, `APP_COOKIE_SECURE=1`, `APP_BIND=0.0.0.0`, rồi `docker compose up -d --build app` (cổng 8888).
  User DB `app_admin` do `init-users.sh` tạo khi DB khởi tạo lần đầu; DB đã chạy từ trước thì chạy tay các lệnh
  `CREATE USER` + `GRANT` giống khối `APP_SQL` trong `db/init-users.sh` bằng root.
  Tạo tài khoản đăng nhập: `docker compose exec app node create-user.js <username> admin "Họ tên"`
  (gõ trong shell của máy chạy Docker; trên Proxmox dùng `pct enter`, vì `pct exec` làm hỏng tham số tiếng Việt).
- Bản đang chạy của nhóm: dashboard https://smartbus.lethuc.io.vn, app quản lý https://smartbus-admin.lethuc.io.vn (dashboard cũng truy cập được qua https://smartbus.sahus.io.vn; LXC riêng trên homelab, đi qua Cloudflare Tunnel).

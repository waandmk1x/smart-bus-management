# Sửa các phát hiện review realtime (chỉ sửa code, chưa build/restart)

| Mã | File | Nội dung |
|---|---|---|
| I1 | kafka/create-topics.sh, docker-compose.yml | segment.ms=600000 khi tạo; luôn `kafka-configs --alter` (idempotent); KAFKA_LOG_ROLL_MS + CHECK_INTERVAL |
| I2 | simulation/sim-bus-lifecycle.py | UPDATE trip lỗi -> giữ bus trong `pending_close`, thử lại ở reap_missing (60 s), chỉ trả pool khi UPDATE thành công |
| I3 | simulation/sim-db.py | timeout 3/5/5 s; ngắt mạch 30 s sau lỗi kết nối (ném OperationalError 2003 ngay); snapshot Kafka không phụ thuộc DB |
| I4 | docker-compose.yml | simulator `restart: unless-stopped` |
| I5 | streaming/streaming_bus_writers.py | chỉ chia đôi khi lỗi dữ liệu (1644,3819,4025,1452,1264,1265,1292,1366,1048); lỗi khác raise |
| I6 | streaming_job.py, streaming_db.py (is_conn_error), streaming_bus_writers.py, README.md | gps/scan: lỗi kết nối raise -> query chết -> awaitAnyTermination ném lỗi -> thoát != 0 -> restart; traffic vẫn nuốt lỗi |
| I7 | streaming_bus_writers.py, streaming_traffic_writers.py | retry 1213/1205 cho CALL sp_scan_ticket, upsert ridership, UPDATE decay, DELETE purge, SELECT owner |
| I8 | README.md, .env.example, docker-compose.yml, simulation/README.md, run-simulation.py | ghi rõ SIM_SPEED phải = 1 |
| I9 | README.md | `docker compose rm -sf kafka streaming` khi tạo lại Kafka |
| I10 | dashboard/dashboard.js | retry /api/segments cả khi lỗi, cách 5 s |
| I11 | streaming/Dockerfile | MaxMetaspaceSize=160m, MaxDirectMemorySize=128m; giữ -Duser.timezone, driver 1g, mem_limit không đổi |
| M1 | run-simulation.py | pacing time.monotonic, sleep <= 1 s (time.time chỉ cho ts) |
| M2 | streaming_traffic_state.py | max_ts kẹp theo giờ hiện tại |
| M6 | dashboard/index.html | SRI sha384 + crossorigin cho leaflet.css/js 1.9.4 (hash tính từ file tải từ unpkg) |
| M7 | .env.example | mật khẩu chỉ chữ/số |
| M12 | sim-bus-lifecycle.py, streaming_catalog.py, dashboard.js | bỏ `dropped`, giá trị trả về close_stale, `Catalog.get` return self, comment esc(); giữ /api/history |
| M13 | sim-bus-lifecycle.py | `LIKE 'SIM-%'` |

Kiểm tra: py_compile mọi .py đã sửa OK (PYTHONPYCACHEPREFIX ngoài repo), node --check dashboard.js OK, sh -n create-topics.sh OK; compose chỉ sửa thêm dòng, chưa parse bằng công cụ (không có PyYAML, không chạy docker). Không build/restart/ghi DB.

Không sửa: M3-M5, M8-M11, M14 (ngoài danh sách yêu cầu; M4/M11 đổi hành vi truy vấn, M5 cần build lại image).
Ghi chú I3: `read_timeout=5 s` cũng áp cho seed lần đầu (5000 vé trong 1 executemany, vài trăm ms, dư an toàn).

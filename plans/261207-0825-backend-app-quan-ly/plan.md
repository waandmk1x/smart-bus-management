# Backend cho app quản lý (frontend/ của nhóm)

Trạng thái: xong (07/12/2026). Test 11/11 qua trên DB thử; review: plans/reports/code-review-backend-app-quan-ly.md

## Mục tiêu
`frontend/index.html` + `login.html` đã có giao diện 9 tab nhưng `backend/server.js` rỗng. Viết API thật trên schema 21 bảng, chạy cùng stack realtime trên homelab, public qua `smartbus-admin.lethuc.io.vn`.

## Hợp đồng API (giữ theo frontend)
- `POST /api/login {username,password}` -> `{success, user}`; `POST /api/logout`
- `GET /api/:tab` -> `{success, data:[{id,...}]}`; `POST /api/:tab`; `PUT /api/:tab/:id`; `DELETE /api/:tab/:id`
- `GET /api/stats` (thẻ số liệu đầu trang, trước đây lấy từ dữ liệu mẫu)

## Quyết định
- Không đổi schema. Chỗ frontend lệch schema thì sửa `tabConfig` ở frontend (bus_code, route_code, paid/unpaid... không có trong schema).
- Phục vụ frontend cùng origin với API -> phiên là cookie HttpOnly ký HMAC, SameSite=Strict; bỏ gói `cors`.
- Mật khẩu băm scrypt (thư viện chuẩn Node), không thêm thư viện. Hash mẫu `$2b$...` trong data.sql không đăng nhập được; tạo tài khoản bằng `create-user.js`.
- Quyền kiểm ở server: admin toàn quyền; moderator xem/thêm/sửa; passenger chỉ xem tab công khai và gửi đánh giá của chính mình.
- DB user riêng `app_admin`, chỉ được ghi 9 bảng nghiệp vụ + APP_USER.
- Ràng buộc dữ liệu để DB kiểm (NOT NULL, CHECK, FK, UNIQUE), API đổi mã lỗi DB thành 400/409 dễ đọc.

## Các bước
| # | Việc | Trạng thái |
|---|------|-----------|
| 1 | backend: db.js, auth.js, resources.js, crud-router.js, server.js, create-user.js | xong |
| 2 | frontend: API cùng origin, tabConfig theo schema, chống XSS khi vẽ bảng, xử lý 401/403 | xong |
| 3 | Dockerfile + service `app` trong realtime/docker-compose.yml + user DB trong init-users.sh | xong |
| 4 | Test tích hợp (node:test) trên DB thử `smart_bus_test` | xong |
| 5 | Triển khai LXC 121, tunnel + DNS `smartbus-admin.lethuc.io.vn` | xong |
| 6 | Review code, cập nhật readme | xong |

## Đã sửa theo review
M1 ghi lần thử trước khi kiểm mật khẩu; M2 mem_limit 256m; M4 cache /api/stats 30 s; M5 SRI cho Leaflet; M6 Referrer-Policy
(làm tile OSM bị chặn); M7 đổi mật khẩu hủy phiên cũ; L1 chặn __proto__; L2 hành khách không thấy chi tiết lỗi DB; L4 no-store;
L5 giới hạn Map đếm sai; L6 escape popup GPS; L7 hash giả cho mọi trường hợp.
Chưa làm: M3 (Secure mặc định tắt cho chạy local, homelab đã bật), L3 (giới hạn số đánh giá), L8 (mật khẩu chỉ chữ+số như các user khác), L9 (phân trang).

**Tên dự án:** Hệ thống quản lý xe buýt thông minh

**Mục đích:** Xây dựng cơ sở dữ liệu và phát triển trang web phục vụ các thao tác quản lý hệ thống xe buýt thông minh

**GitHub:** smart-bus-management

---

# I. Tổng quan về GitHub

**Mục đích sử dụng:** Lưu trữ mã nguồn tập trung trên đám mây, giúp tất cả thành viên trong nhóm cùng phát triển, quản lý phiên bản và phối hợp chỉnh sửa các file code một cách an toàn, đồng bộ.

## \*) Một số thuật ngữ/nút cần biết

- **Repository (Kho lưu trữ):** Nơi chứa toàn bộ mã nguồn và tài liệu của dự án. (Tên repository của nhóm là smart-bus-management)
- **Branch (Nhánh):** Hiểu nôm na là các không gian làm việc độc lập của dự án. Việc chia nhánh giúp cô lập phần code đang phát triển của từng người, tránh làm ảnh hưởng hoặc gây lỗi cho phiên bản chính đang chạy ổn định trên main. Hiện tại dự án có 6 nhánh:
  - main (Nhánh chính): Khu vực làm việc chung của cả nhóm, chỉ lưu trữ các phiên bản code đã hoàn thiện, chạy ổn định và không có lỗi. Thành viên chỉ gộp code từ nhánh cá nhân vào main sau khi đã kiểm tra kỹ và được duyệt.
  - loan, phuong, khoi, trung, thuc (5 nhánh cá nhân): Tương ứng với khu vực làm việc riêng của từng thành viên. Mỗi người chỉ code trên nhánh của mình theo nhiệm vụ được giao; có thể sang nhánh khác để tham khảo nhưng không tự ý chỉnh sửa tránh xung đột code. *(Không tự tạo thêm nhánh mới nếu chưa có sự đồng ý của Khôi)*
- **Current branch (Nhánh hiện tại):** Nhánh mà mình đang đứng để làm việc trên GitHub Desktop.
  - *Lưu ý:* Luôn kiểm tra mục này để chắc chắn đang ở đúng nhánh cá nhân; không làm việc trực tiếp trên main khi chưa được Khôi cho phép.
- **Open in Visual Studio Code (Mở trong VSC):** Mở nhanh thư mục dự án trên máy tính bằng Visual Studio Code (VSC) để viết và chỉnh sửa code.
- **Commit to [current_branch] (Lưu thay đổi trên [current_branch] trong máy cá nhân):** Lưu lại các thay đổi code vào lịch sử nhánh đó trên GitHub Desktop tại máy cá nhân. (Lúc này dữ liệu chưa đưa lên mạng nên các thành viên khác chưa thấy)
  - *Lưu ý:* Tuyệt đối không Commit to main khi chưa được Khôi cho phép.
- **Push origin (Đẩy thay đổi lên [current_branch] tương ứng trong máy chủ):** Đẩy các commit từ nhánh trên máy tính của mình lên máy chủ GitHub. Sau bước này, code đã được lưu trực tuyến và các thành viên khác có thể vào nhánh của mình để xem. (Nút này chỉ xuất hiện khi có commit chưa được đẩy lên máy chủ, còn nếu không còn commit nào nữa thì nút này biến mất)
- **Fetch origin (Tải về/đồng bộ bản cập nhật mới nhất của [current_branch]):** Kiểm tra và tải các cập nhật mới nhất trong một nhánh từ máy chủ GitHub về máy tính.
  - *Lưu ý:* Nếu có 2 người đang cùng làm chung ở một nhánh, người làm sau nên bấm Fetch origin trước khi sửa code. Khi đang sửa dở file trên máy mà chưa commit/push, tránh ấn Fetch origin vội vì dễ phát sinh xung đột với phần đang làm dở.
- **Pull request (Gộp code từ [current_branch] vào nhánh khác):** Tạo yêu cầu gộp code đã hoàn thiện từ nhánh cá nhân vào nhánh khác (cụ thể là gộp vào main).
  - *Lưu ý:* Chỉ thực hiện tạo/gộp Pull request vào main khi code đã chạy ổn định và có sự đồng ý của cả nhóm; không tạo Pull request gộp vào nhánh cá nhân của thành viên khác.
- **Merge into current branch (Gộp code từ nhánh khác vào [current_branch])** *(nút này ở trong menu Branch trên thanh công cụ GitHub Desktop)*: Gộp code từ một nhánh khác vào nhánh mình đang đứng. Mục đích chính là kéo các cập nhật mới nhất từ main về nhánh cá nhân của mình khi main có thay đổi mới.
  - *Lưu ý:* Chỉ dùng tính năng này để kéo cập nhật từ main về nhánh của mình, không dùng để kéo từ nhánh cá nhân của người khác.

## \*) Lưu ý

- **Quy trình 3 bước lưu code (từ máy lên mạng):**
  - Nhấn Ctrl + S trên VSC → Mới chỉ lưu file trên ổ cứng máy tính.
  - Sang GitHub Desktop nhập tóm tắt và bấm Commit to [current_branch] → Lưu mốc thay đổi trên GitHub Desktop.
  - Bấm Push origin → Đẩy code lên GitHub trực tuyến để lưu trữ và chia sẻ với cả nhóm.
- **Hiểu đúng về cơ chế gộp code (Merge into current branch & Pull request):**
  - Gộp code theo từng phần thay đổi chứ không xóa đè toàn bộ file.
  - *Ví dụ:* Đối với 1 file code, ban đầu nhánh của mình và main đều có cùng một bản giống nhau. Sau đó, mình sửa ở dòng 100 trên nhánh của mình, trong khi main vừa được cập nhật ở dòng 10. Khi mình dùng Merge into current branch để kéo main về nhánh mình, thay đổi ở dòng 10 sẽ tự động được thêm vào mà vẫn giữ nguyên phần mình đã sửa ở dòng 100.
- **Các tình huống dễ gây xung đột khi gộp code:**
  - Mình và main cùng chỉnh sửa nội dung ở cùng một dòng (hoặc các dòng liền kề nhau) trong cùng một file, khiến máy không tự quyết định được nên giữ bản nào.
  - Một file đã bị xóa hoặc đổi tên trên main nhưng vẫn đang được giữ lại hoặc chỉnh sửa trên nhánh của bạn.

## \*) Quy trình làm việc

### 1) Chuẩn bị ban đầu (thực hiện 1 lần khi mới tham gia)

- Cài đặt GitHub Desktop và Visual Studio Code (nên cài thêm extension Live Server trên VSC để chạy thử giao diện web).
- Mở GitHub Desktop, đăng nhập tài khoản GitHub và Clone repository smart-bus-management về máy tính.

### 2) Quy trình 4 bước mỗi lần làm việc

- **Bước 1 - Chọn nhánh & đồng bộ bản mới nhất:**
  - Mở GitHub Desktop, kiểm tra **Current branch** và chuyển sang nhánh cá nhân của mình.
  - Bấm **Fetch origin** để cập nhật trạng thái mới nhất.
  - Nếu nhóm thông báo main vừa có cập nhật mới, vào **Branch → Merge into current branch → chọn main** để gộp bản mới vào nhánh của mình. (Lúc này bản mới chỉ lưu trên máy cá nhân, mình vẫn có thể ấn **Push origin** để lưu lại trên máy chủ) Nếu nó hiện **up-to-date with main** tức là các bản cập nhật đã được gộp vào nhánh của mình nên không cần **Merge** nữa.
- **Bước 2 - Chỉnh sửa code trên Visual Studio Code:**
  - Bấm **Open in Visual Studio Code** trên GitHub Desktop để mở dự án.
  - Chỉ thực hiện ở các file/chức năng được phân công, tránh sửa chéo sang phần của thành viên khác khi chưa trao đổi trước để hạn chế xung đột.
- **Bước 3 - Lưu thay đổi và đẩy lên nhánh cá nhân:**
  - Nhấn Ctrl + S để lưu tất cả file đã sửa trên VSC.
  - Quay lại GitHub Desktop, kiểm tra các file thay đổi, nhập mô tả ngắn gọn vào ô Summary, bấm **Commit to [nhánh_của_mình]**, sau đó bấm **Push origin** để đưa code lên máy chủ GitHub. (Sau khi Push, nút Push origin không tồn tại nữa tức là đã Push thành công)
- **Bước 4 - Gộp code vào nhánh chính (main):**
  - Khi chức năng đã hoàn thiện, chạy ổn định, được kiểm tra và có sự đồng ý của cả nhóm, tạo **Pull Request** để gộp code từ nhánh cá nhân vào main.

---

# II. Cấu trúc dự án

## \*) Cấu trúc dự án

```text
smart-bus-management/
├── .gitignore
├── README.md
├── database/
│   ├── schema.sql                  (20 bảng, 32 khóa ngoại, 2 hàm, 4 thủ tục, trigger chốt vé khi chuyến completed)
│   ├── data.sql                    (dữ liệu mẫu, import sau schema.sql)
│   └── realtime-load-test.sql      (bộ test thủ tục, trigger, ràng buộc + đo tải)
├── realtime/                       (mô phỏng SUMO + Kafka + Spark + dashboard, xem realtime/README.md)
├── docs/bao-cao-csdl/              (khung báo cáo LaTeX tập trung vào CSDL; biên dịch: xelatex bao-cao-csdl.tex, chạy 2 lần; có sẵn bao-cao-csdl.pdf)
├── backend/                        (API Express cho app quản lý; phục vụ luôn frontend/ cùng origin)
│   ├── .env.example
│   ├── .env (Tạo riêng trên máy cá nhân của mình)
│   ├── package.json
│   ├── server.js                   (khởi động, thẻ số liệu, đổi lỗi DB thành 400/409)
│   ├── auth.js                     (đăng nhập APP_USER, mật khẩu scrypt, cookie phiên ký HMAC)
│   ├── resources.js                (10 tab -> bảng/cột của schema 20 bảng, quyền từng vai trò)
│   ├── crud-router.js              (GET/POST/PUT/DELETE chung cho 10 tab; POST /api/scans gọi thủ tục quẹt vé)
│   ├── create-user.js              (tạo/đặt lại mật khẩu tài khoản)
│   ├── test/                       (test tích hợp với CSDL thật: api, quẹt vé tap_in/tap_out, helper dùng chung)
│   └── Dockerfile
└── frontend/
    ├── index.html
    ├── login.html
    ├── style.css
    └── app.js

## \*) Chạy app quản lý (backend + frontend)

```bash
cd backend
cp .env.example .env        # điền DB_* và SESSION_SECRET (chuỗi ngẫu nhiên >= 32 ký tự)
npm install
node create-user.js admin admin "Họ tên"   # nhập mật khẩu (ẩn, >= 10 ký tự)
npm start                   # mở http://localhost:8888 (KHÔNG mở file html trực tiếp: cookie phiên cần cùng origin)
```

- Tài khoản mẫu trong `data.sql` chỉ có hash giả nên không đăng nhập được; tạo tài khoản bằng `create-user.js`.
- Quyền: `admin` toàn quyền; `moderator` xem/thêm/sửa, quẹt vé thử; `passenger` chỉ xem các tab công khai và gửi đánh giá của chính mình. Lượt quẹt vé không ai sửa/xóa được. Server kiểm quyền, không dựa vào giao diện.
- Test: nạp `schema.sql` + `data.sql` vào DB thử tên có chữ `test` (đổi `smart_bus_db` thành `smart_bus_test` bằng sed), rồi `DB_NAME=smart_bus_test npm test`.
- Bản đang chạy: https://smartbus-admin.lethuc.io.vn (service `app` trong `realtime/docker-compose.yml`, xem `realtime/README.md`).

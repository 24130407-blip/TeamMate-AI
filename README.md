# TeamMate AI – Ứng dụng quản lý công việc nhóm và hỗ trợ theo dõi tiến độ bằng AI trên Android và Web

## Các chức năng

**Thành viên**
- Đăng ký, đăng nhập bằng email trên Android, cập nhật hồ sơ và tham gia nhóm bằng mã mời.
- Xem công việc được giao theo hạn, mức ưu tiên và trạng thái. Kéo thẻ trên bảng Kanban để cập nhật tiến độ.
- Trao đổi trong nhóm, trả lời tin nhắn, thả cảm xúc và gửi tệp tối đa 20 MB.
- Nộp báo cáo kèm minh chứng ngay trong cuộc trò chuyện. Khi trưởng nhóm yêu cầu chỉnh sửa, thành viên có thể bổ sung và gửi lại.

**Trưởng nhóm**
- Tạo nhóm và dự án, mời thành viên, giao việc và đặt thời hạn.
- Theo dõi lịch công việc, biểu đồ Gantt và mức đóng góp của từng thành viên.
- Xem minh chứng, phê duyệt hoặc yêu cầu chỉnh sửa. Việc tự báo cáo hoàn thành chưa làm tăng tỷ lệ hoàn thành của dự án.
- Xem lịch sử thay đổi và xuất báo cáo để tổng hợp kết quả của nhóm.

**Trợ lý AI**
- Trả lời câu hỏi bằng tiếng Việt dựa trên dữ liệu người dùng có quyền xem.
- Tóm tắt trao đổi, phân tích nguy cơ trễ hạn và đề xuất cách chia việc.
- Hỗ trợ đọc nội dung văn bản trong PDF, Word và TXT. Trưởng nhóm xem xét đề xuất trước khi xác nhận.

``Sơ đồ kiến trúc tổng thể``

~~~mermaid
flowchart TD
  A[Ứng dụng Flutter Android] --> B[Firebase Authentication]
  A --> C[Cloud Functions · Node.js]
  W[Flutter Web] --> G[Cổng Web cục bộ]
  G --> B
  G --> C
  C --> D[(Cloud Firestore)]
  C --> E[Firebase Storage]
  C --> Q[Qwen3 trên máy chủ cục bộ]
  A --> E
  G --> E
~~~

``UML - Use Case Diagram``

[![Hình 2.1. Các ca sử dụng và điều kiện bắt buộc của TeamMate AI](docs/usecase.png)](docs/usecase.png)

*Hình 2.1. Các ca sử dụng và điều kiện bắt buộc của TeamMate AI*

``UML - Class Diagram``

[![Hình 2.2. Sơ đồ 20 lớp tiêu biểu trong mã nguồn Dart của TeamMate AI](docs/class.png)](docs/class.png)

*Hình 2.2. Sơ đồ 20 lớp tiêu biểu trong mã nguồn Dart của TeamMate AI*

[![Hình 2.3. Quản lý phiên đăng nhập trong app.dart và workspace.dart](docs/phien-dang-nhap.png)](docs/phien-dang-nhap.png)

*Hình 2.3. Quản lý phiên đăng nhập trong app.dart và workspace.dart*

[![Hình 2.4. Màn hình dự án và biểu đồ Gantt trong phân hệ dự án](docs/du-an-gantt.png)](docs/du-an-gantt.png)

*Hình 2.4. Màn hình dự án và biểu đồ Gantt trong phân hệ dự án*

[![Hình 2.5. Biểu mẫu nộp kết quả và thẻ quyết định trong phòng trò chuyện](docs/nop-duyet-bao-cao.png)](docs/nop-duyet-bao-cao.png)

*Hình 2.5. Biểu mẫu nộp kết quả và thẻ quyết định trong phòng trò chuyện*

[![Hình 2.6. Phòng trò chuyện và màn hình trợ lý dùng chung lớp truy cập dữ liệu](docs/chat-tro-ly.png)](docs/chat-tro-ly.png)

*Hình 2.6. Phòng trò chuyện và màn hình trợ lý dùng chung lớp truy cập dữ liệu*

[Mở mô hình StarUML (.mdj)](docs/TeamMate-AI-Dark.mdj) · [Đối chiếu với mã nguồn](docs/Doi-chieu-ma-nguon.md)

<details>
<summary>4 sơ đồ ca sử dụng chi tiết</summary>

**Tài khoản và nhóm**

[![1.1 • Tài khoản và nhóm](docs/usecase-1.png)](docs/usecase-1.png)

**Dự án và nhiệm vụ**

[![1.2 • Dự án và nhiệm vụ](docs/usecase-2.png)](docs/usecase-2.png)

**Trò chuyện và báo cáo nhiệm vụ**

[![1.3 • Trò chuyện và báo cáo nhiệm vụ](docs/usecase-3.png)](docs/usecase-3.png)

**Trợ lý AI và báo cáo tiến độ**

[![1.4 • Trợ lý AI và báo cáo tiến độ](docs/usecase-4.png)](docs/usecase-4.png)

</details>

## Chạy thử trên Windows

Chuẩn bị Flutter có Dart 3.13 trở lên, Android Studio, Node.js 22 và JDK 21. Mở PowerShell tại thư mục chứa README này. Mỗi cửa sổ bên dưới đều bắt đầu ở thư mục đó.

**1. Cài thư viện và khởi động Firebase Emulator**

~~~powershell
.\01-Cai-dat.cmd
cd Android
node ..\tools\cli14\node_modules\firebase-tools\lib\bin\firebase.js emulators:start --project demo-teammate --only auth,firestore,functions,storage
~~~

Giữ cửa sổ này mở. Chờ các dịch vụ sẵn sàng. Phiên mặc định bắt đầu với dữ liệu trống và không lưu dữ liệu khi tắt.

**2. Mở Android**

Khởi động máy ảo Android trong Device Manager. Trong cửa sổ thứ hai, chạy các lệnh sau.

~~~powershell
node tools/demo.cjs
cd Android
flutter pub get
flutter run
~~~

Bốn tài khoản thử nghiệm được tạo trên máy của bạn. Xem thông tin đăng nhập Android trong `.local/accounts.json`. Bạn cũng có thể đăng ký tài khoản mới trong ứng dụng.

**3. Mở Web nếu cần**

Sau khi tạo nhóm ở bước 2, mở cửa sổ thứ ba.

~~~powershell
cd Web
flutter pub get
flutter build web --no-web-resources-cdn
cd ..
.\Mo-TeamMate-Web.cmd
~~~

Mở [trang quản lý trên máy chủ](http://127.0.0.1:18782/) để lấy mã cá nhân, rồi đăng nhập [bản Web](http://127.0.0.1:18781/). Bản Web dành cho bốn tài khoản demo. Không công khai trang quản lý hoặc mã truy cập.

**4. Thử luồng phê duyệt**

Đăng nhập bằng Bảo, tạo dự án và giao một việc cho Hiệp. Dùng tài khoản Hiệp gửi báo cáo kèm tệp. Quay lại tài khoản Bảo để duyệt, rồi kiểm tra tỷ lệ hoàn thành trên bảng tổng quan.

**AI tùy chọn.** Chạy `Cai-Qwen3.cmd` để tải mô hình và khởi động dịch vụ cục bộ. Giữ cửa sổ dịch vụ mở khi dùng AI. Gói mã nguồn không chứa mô hình, khóa API, tài khoản thật hay dữ liệu demo 80% của nhóm.

## Mã nguồn và kiểm thử

| Thư mục | Nội dung |
| --- | --- |
| [Android/lib](Android/lib) | Giao diện Flutter và nghiệp vụ Android |
| [Android/functions](Android/functions) | Backend dùng chung, phân quyền, xử lý báo cáo và AI |
| [Web/lib](Web/lib) | Ứng dụng Flutter Web |
| [Web/gateway](Web/gateway) | Đăng nhập bằng mã và kết nối máy chủ |
| [docs](docs) | Sơ đồ UML và bảng đối chiếu |

Sau bước cài đặt, chạy kiểm thử từ thư mục gốc.

~~~powershell
cd Android
flutter pub get
flutter test
cd functions
node --test
~~~

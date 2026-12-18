# TeamMate AI · Đối chiếu hai sơ đồ với mã nguồn Android

Phiên bản 3.0.0+4. Các đường dẫn dưới đây bắt đầu từ thư mục Android trong gói nộp bài hoặc thư mục dự án có tệp pubspec.yaml. Số sau tên tệp là số dòng, bắt đầu từ 1. Có thể dùng Ctrl+P trong VS Code và dán đường dẫn kèm số dòng.

Đã đối chiếu nội dung của 23 tệp Dart trong lib và 8 tệp JavaScript ở thư mục gốc functions, trừ tệp kiểm thử, với bản Android trong gói nộp bài. Các cặp tệp trùng khớp từng byte.

## 1. Sơ đồ ca sử dụng

Đọc từ trên xuống theo từng nhóm. Cột trái mô tả thao tác chung hoặc một bước do hệ thống thực hiện. Cột phải thể hiện quyền riêng của trưởng nhóm hoặc bước bắt buộc. Đầu mũi tên «include» luôn chỉ bước bắt buộc. Tên ca sử dụng là diễn giải tiếng Việt của hành vi trong mã.

Trưởng nhóm cũng sử dụng các chức năng chung. Với nhiệm vụ, thành viên xem những việc mình được giao. Nếu trưởng nhóm tự nhận việc thì có thể nộp báo cáo cho chính việc đó. Báo cáo mới cần đúng người nhận và không có lần nộp đang chờ. Mỗi lần nộp có thể kèm tối đa 4 tệp. Sau khi người dùng gửi từ nhiệm vụ, thẻ báo cáo xuất hiện trong phòng chat.

### 1.1. Tài khoản và nhóm

| Bên trái | Bên phải | Quan hệ | Vị trí kiểm tra |
|---|---|---|---|
| Đăng ký, đăng nhập, đăng xuất | Quản lý phiên xác thực | Trái → phải | `lib/features/auth/auth_screen.dart:48`<br>`lib/core/workspace.dart:126`<br>`lib/features/dashboard/dashboard.dart:1066`<br>`lib/core/workspace.dart:104` |
| Yêu cầu đặt lại mật khẩu | Gửi email khôi phục | Trái → phải | `lib/features/auth/auth_screen.dart:60`<br>`lib/features/auth/auth_screen.dart:66` |
| Tham gia nhóm bằng mã | Kiểm tra mã mời | Trái → phải | `lib/features/dashboard/dashboard.dart:154`<br>`functions/index.js:291`<br>`functions/index.js:297` |
| Cập nhật hồ sơ cá nhân | Mời hoặc xóa thành viên | Hai thao tác độc lập | `lib/features/dashboard/dashboard.dart:1057`<br>`lib/features/teams/team_screen.dart:276`<br>`lib/features/teams/team_screen.dart:419`<br>`functions/index.js:615` |
| Tạo nhóm | Sửa nhóm, chuyển quyền | Hai thao tác độc lập | `functions/index.js:282`<br>`lib/features/teams/team_screen.dart:171`<br>`lib/features/teams/team_screen.dart:375`<br>`functions/collaboration.js:13` |

### 1.2. Dự án và nhiệm vụ

| Bên trái | Bên phải | Quan hệ | Vị trí kiểm tra |
|---|---|---|---|
| Xem dự án và nhiệm vụ | Lọc dữ liệu theo quyền | Trái → phải | `lib/features/projects/project_screen.dart:47`<br>`functions/index.js:71`<br>`functions/index.js:468`<br>`functions/index.js:470` |
| Xem tiến độ, Kanban và Gantt | Tạo hoặc sửa dự án | Hai thao tác độc lập | `lib/features/projects/project_screen.dart:212`<br>`lib/features/projects/insights.dart:583`<br>`functions/index.js:441`<br>`functions/index.js:615` |
| Cập nhật trạng thái và việc con | Tạo và giao nhiệm vụ | Hai thao tác độc lập | `lib/features/tasks/task_panel.dart:229`<br>`functions/index.js:508`<br>`functions/domain.js:22`<br>`functions/index.js:483`<br>`functions/index.js:623` |
| Bình luận về nhiệm vụ | Xem đóng góp từng người | Hai thao tác độc lập | `lib/features/tasks/task_panel.dart:276`<br>`functions/index.js:531`<br>`lib/features/projects/project_screen.dart:287` |

### 1.3. Trò chuyện và báo cáo nhiệm vụ

| Bên trái | Bên phải | Quan hệ | Vị trí kiểm tra |
|---|---|---|---|
| Nhắn tin, trả lời và nhắc tên | Ghim tin nhắn | Hai thao tác độc lập | `lib/features/teams/group_chat_screen.dart:161`<br>`functions/collaboration.js:70`<br>`functions/collaboration.js:48` |
| Gửi tệp vào nhóm | Kiểm tra và lưu tệp | Trái → phải | `lib/features/files/attachments.dart:130`<br>`functions/index.js:608`<br>`functions/attachments.js:57`<br>`functions/attachments.js:63` |
| Tìm và tải tệp | Kiểm tra quyền đọc tệp | Trái → phải | `lib/features/files/attachments.dart:458`<br>`lib/features/files/attachments.dart:260`<br>`functions/attachments.js:28`<br>`functions/attachments.js:81` |
| Nộp báo cáo nhiệm vụ¹ | Tạo thẻ báo cáo trong chat | Trái → phải | `lib/features/tasks/task_panel.dart:182`<br>`lib/features/reports/task_report.dart:89`<br>`functions/collaboration.js:109`<br>`functions/collaboration.js:113`<br>`functions/collaboration.js:137` |
| Cập nhật thẻ và trạng thái | Duyệt hoặc yêu cầu sửa | Phải → trái | `lib/features/reports/task_report.dart:243`<br>`functions/collaboration.js:144`<br>`functions/collaboration.js:162`<br>`functions/collaboration.js:165` |

### 1.4. Trợ lý AI và báo cáo tiến độ

| Bên trái | Bên phải | Quan hệ | Vị trí kiểm tra |
|---|---|---|---|
| Hỏi AI về tiến độ | Gợi ý kế hoạch và phân công | Hai thao tác độc lập | `lib/features/ai_assistant/assistant_screen.dart:169`<br>`lib/features/ai_assistant/assistant_screen.dart:171`<br>`lib/features/ai_assistant/assistant_screen.dart:172`<br>`functions/index.js:655` |
| Tóm tắt cuộc trò chuyện | Xác nhận đề xuất của AI | Hai thao tác độc lập | `lib/features/teams/group_chat_screen.dart:496`<br>`lib/features/ai_assistant/assistant_screen.dart:473`<br>`functions/index.js:562`<br>`functions/index.js:623` |
| Lưu PDF, xuất Excel | Tạo và chia sẻ báo cáo tuần | Hai thao tác độc lập | `lib/features/reports/export.dart:41`<br>`lib/features/projects/insights.dart:549`<br>`lib/features/ai_assistant/assistant_screen.dart:173`<br>`lib/features/projects/project_screen.dart:501`<br>`functions/index.js:544` |
| Tóm tắt tài liệu | Phân tích rủi ro dự án | Hai thao tác độc lập | `lib/features/files/attachments.dart:373`<br>`lib/features/projects/insights.dart:606`<br>`functions/insights.js:7`<br>`functions/insights.js:28`<br>`functions/insights.js:72` |
| Xử lý nội dung bằng Qwen3 | Nhờ AI rà soát báo cáo | Phải → trái | `lib/features/reports/task_report.dart:355`<br>`functions/insights.js:29`<br>`functions/insights.js:72`<br>`functions/qwen.js:225` |

### Điều kiện xử lý

- Khi tạo nhóm, tài khoản nhận vai trò `leader`. Khi gia nhập bằng mã, tài khoản nhận vai trò `member`. Mã mời có thể giới hạn người nhận và phải còn hiệu lực.
- Chỉ trưởng nhóm được xử lý báo cáo đang chờ. Nếu duyệt, báo cáo và nhiệm vụ cùng chuyển sang `done`. Nếu cần sửa, báo cáo chuyển sang `revision`, nhiệm vụ trở về `progress` và lý do sửa là bắt buộc.
- Qwen3 là mô hình dùng trong cấu hình trình diễn. Tóm tắt tệp và nhận xét báo cáo cần Qwen3. Phân tích rủi ro có thể trả về kết quả cục bộ khi không có nhiệm vụ rủi ro. Hàm hỏi đáp có thể trả về số liệu cơ bản khi mô hình không phản hồi. Xem `functions/index.js:630`, `functions/index.js:729` và `functions/insights.js:62`.
- Tạo đề xuất và xác nhận đề xuất là hai thao tác riêng. Chỉ bước xác nhận ghi các thay đổi phân công hoặc nhiệm vụ mới. Xem `functions/index.js:562`.

## 2. Sơ đồ lớp

Bộ phân tích cú pháp Dart nhận diện 57 lớp. Sơ đồ chọn 20 lớp có liên quan trực tiếp đến phiên đăng nhập, kho dữ liệu, màn hình chính, dự án, trò chuyện, trợ lý, tệp và báo cáo. Các đường nối thể hiện những quan hệ chính. Mỗi dòng trong bảng gồm vị trí khai báo lớp và các thành phần được vẽ.

Mã dùng `typedef Data = Map<String, dynamic>` tại `lib/core/workspace.dart:7`. Tên nhóm, dự án, nhiệm vụ và báo cáo là dữ liệu, không có lớp Dart riêng mang các tên tương ứng. Các giá trị trạng thái `todo`, `progress`, `review`, `done` và mức ưu tiên `low`, `medium`, `high`, `urgent` là các khóa trong bảng tra ở `lib/core/workspace.dart` và các mảng ở `functions/domain.js`.

| Lớp | Khai báo | Thuộc tính và phương thức trong hình |
|---|---|---|
| `TeamMateApp` | `lib/app/app.dart:16` | `createState(): State<TeamMateApp>` (dòng 20) |
| `_TeamMateAppState` | `lib/app/app.dart:23` | `session: Session` (dòng 25)<br>`appearance: Appearance` (dòng 24)<br>`build(BuildContext context): Widget` (dòng 84)<br>`dispose(): void` (dòng 76) |
| `Session` | `lib/core/workspace.dart:102` | `user: User?` (dòng 120)<br>`waiting: bool` (dòng 118)<br>`repository: WorkspaceRepository` (dòng 117)<br>`register(String email, String password, String name): Future<void>` (dòng 122)<br>`dispose(): void` (dòng 136) |
| `_AuthScreenState` | `lib/features/auth/auth_screen.dart:14` | `register: bool` (dòng 19)<br>`busy: bool` (dòng 21)<br>`submit(): Future<void>` (dòng 33)<br>`reset(): Future<void>` (dòng 60) |
| `AssistantScreen` | `lib/features/ai_assistant/assistant_screen.dart:14` | `teamId: String` (dòng 23)<br>`projectId: String` (dòng 24)<br>`project: Data` (dòng 22)<br>`createState(): State<AssistantScreen>` (dòng 27) |
| `_DashboardState` | `lib/features/dashboard/dashboard.dart:27` | `tab: int` (dòng 28)<br>`activeId: String?` (dòng 29)<br>`calendar: bool` (dòng 58)<br>`loadHome(WorkspaceRepository repository, String? uid): Future<Data>` (dòng 32)<br>`rememberTeam(String id): void` (dòng 50) |
| `WorkspaceRepository` | `lib/core/workspace.dart:83` | `call(String action, [Data fields = const {}]): Future<Data>` (dòng 84)<br>`ask(Data fields): Future<Data>` (dòng 91) |
| `_ReportFormState` | `lib/features/reports/task_report.dart:51` | `files: List<Data>` (dòng 60)<br>`busy: bool` (dòng 62)<br>`send(): Future<void>` (dòng 68)<br>`attach(bool image): Future<void>` (dòng 113) |
| `_AssistantScreenState` | `lib/features/ai_assistant/assistant_screen.dart:30` | `mode: String` (dòng 36)<br>`messages: List<Data>` (dòng 34)<br>`sending: bool` (dòng 38)<br>`load([String? selected]): Future<void>` (dòng 93)<br>`send(): Future<void>` (dòng 117) |
| `_ProjectScreenState` | `lib/features/projects/project_screen.dart:28` | `member: String` (dòng 29)<br>`priority: String` (dòng 30)<br>`tab: int` (dòng 33)<br>`call(String action, [Data fields = const {}]): Future<Data>` (dòng 35)<br>`build(BuildContext context): Widget` (dòng 43) |
| `_GroupChatScreenState` | `lib/features/teams/group_chat_screen.dart:41` | `messages: List<Data>` (dòng 209)<br>`outbox: List<Data>` (dòng 45)<br>`leader: bool` (dòng 215)<br>`send(): Future<void>` (dòng 419)<br>`ask(String question, {bool summary = false}): Future<void>` (dòng 477)<br>`flushOutbox(): Future<void>` (dòng 145) |
| `ReportForm` | `lib/features/reports/task_report.dart:43` | `task: Data` (dòng 45)<br>`person: String` (dòng 46)<br>`createState(): State<ReportForm>` (dòng 48) |
| `Insights` | `lib/features/projects/insights.dart:455` | `teamId: String` (dòng 457)<br>`projectId: String` (dòng 457)<br>`initial: int` (dòng 458)<br>`createState(): State<Insights>` (dòng 460) |
| `SuggestionScreen` | `lib/features/ai_assistant/assistant_screen.dart:404` | `suggestion: Data` (dòng 411)<br>`people: Map<String, String>` (dòng 412)<br>`call: WorkspaceCall` (dòng 413)<br>`createState(): State<SuggestionScreen>` (dòng 415) |
| `ReportCard` | `lib/features/reports/task_report.dart:202` | `teamId: String` (dòng 210)<br>`item: Data` (dòng 211)<br>`leader: bool` (dòng 212)<br>`refresh: VoidCallback` (dòng 213)<br>`createState(): State<ReportCard>` (dòng 215) |
| `_ReportCardState` | `lib/features/reports/task_report.dart:218` | `busy: bool` (dòng 219)<br>`decide(bool approve): Future<void>` (dòng 220)<br>`build(BuildContext context): Widget` (dòng 268) |
| `_InsightsState` | `lib/features/projects/insights.dart:463` | `member: String?` (dòng 464)<br>`activeOnly: bool` (dòng 465)<br>`call(String action, [Data fields = const {}]): Future<Data>` (dòng 466)<br>`build(BuildContext context): Widget` (dòng 473) |
| `Gantt` | `lib/features/projects/insights.dart:192` | `tasks: List<Data>` (dòng 194)<br>`people: Map<String, String>` (dòng 195)<br>`open: ValueChanged<Data>` (dòng 196)<br>`createState(): State<Gantt>` (dòng 198) |
| `_FileTileState` | `lib/features/files/attachments.dart:297` | `busy: bool` (dòng 298)<br>`open(): Future<void>` (dòng 299)<br>`build(BuildContext context): Widget` (dòng 409) |
| `FileTile` | `lib/features/files/attachments.dart:289` | `teamId: String` (dòng 291)<br>`file: Data` (dòng 292)<br>`createState(): State<FileTile>` (dòng 294) |

### Đường nối giữa các lớp

| Lớp nguồn | Lớp đích | Ý nghĩa | Dòng mã |
|---|---|---|---|
| `TeamMateApp` | `_TeamMateAppState` | Tạo đối tượng State | `lib/app/app.dart:20` |
| `_TeamMateAppState` | `Session` | Giữ một tham chiếu | `lib/app/app.dart:25` |
| `_AuthScreenState` | `Session` | Sử dụng | `lib/features/auth/auth_screen.dart:39` |
| `Session` | `WorkspaceRepository` | Giữ một tham chiếu | `lib/core/workspace.dart:117` |
| `_DashboardState` | `Session` | Sử dụng | `lib/features/dashboard/dashboard.dart:67` |
| `_DashboardState` | `AssistantScreen` | Sử dụng | `lib/features/dashboard/dashboard.dart:1086` |
| `_DashboardState` | `WorkspaceRepository` | Sử dụng | `lib/features/dashboard/dashboard.dart:66` |
| `_ReportFormState` | `WorkspaceRepository` | Sử dụng | `lib/features/reports/task_report.dart:89` |
| `AssistantScreen` | `_AssistantScreenState` | Tạo đối tượng State | `lib/features/ai_assistant/assistant_screen.dart:27` |
| `_ProjectScreenState` | `WorkspaceRepository` | Sử dụng | `lib/features/projects/project_screen.dart:36` |
| `_GroupChatScreenState` | `WorkspaceRepository` | Sử dụng | `lib/features/teams/group_chat_screen.dart:205` |
| `ReportForm` | `_ReportFormState` | Tạo đối tượng State | `lib/features/reports/task_report.dart:48` |
| `_ProjectScreenState` | `Insights` | Sử dụng | `lib/features/projects/project_screen.dart:53` |
| `_ProjectScreenState` | `SuggestionScreen` | Sử dụng | `lib/features/projects/project_screen.dart:321` |
| `_GroupChatScreenState` | `SuggestionScreen` | Sử dụng | `lib/features/teams/group_chat_screen.dart:716` |
| `_GroupChatScreenState` | `ReportCard` | Sử dụng | `lib/features/teams/group_chat_screen.dart:826` |
| `ReportCard` | `_ReportCardState` | Tạo đối tượng State | `lib/features/reports/task_report.dart:215` |
| `Insights` | `_InsightsState` | Tạo đối tượng State | `lib/features/projects/insights.dart:460` |
| `_InsightsState` | `Gantt` | Sử dụng | `lib/features/projects/insights.dart:583` |
| `_ReportCardState` | `FileTile` | Sử dụng | `lib/features/reports/task_report.dart:315` |
| `_ReportCardState` | `WorkspaceRepository` | Sử dụng | `lib/features/reports/task_report.dart:243` |
| `FileTile` | `_FileTileState` | Tạo đối tượng State | `lib/features/files/attachments.dart:294` |
| `_AssistantScreenState` | `WorkspaceRepository` | Sử dụng | `lib/features/ai_assistant/assistant_screen.dart:70` |

### Đọc một luồng cụ thể

1. `_ReportFormState.send()` gọi `WorkspaceRepository.call` với thao tác `submitReport` tại `lib/features/reports/task_report.dart:89`.
2. `functions/collaboration.js` ghi báo cáo và tin nhắn mang loại `task_report`, sau đó đặt mã báo cáo đang chờ lên nhiệm vụ.
3. `_GroupChatScreenState` tạo `ReportCard` tại `lib/features/teams/group_chat_screen.dart:826`.
4. `_ReportCardState.decide()` gọi `decideReport` tại `lib/features/reports/task_report.dart:243`. Máy chủ kiểm tra quyền và đối chiếu lần nộp trước khi ghi quyết định.

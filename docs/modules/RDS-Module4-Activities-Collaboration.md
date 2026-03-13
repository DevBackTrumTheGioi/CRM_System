# TÀI LIỆU ĐẶC TẢ YÊU CẦU PHẦN MỀM (RDS/SRS)
**Module 4: Activities & Collaboration (Tương tác & Cộng tác)**

## Record of Changes
| Version | Date | Author | Description of Change |
|---------|------|--------|-----------------------|
| 1.0 | 09/03/2026 | System Team | Khởi tạo tài liệu RDS cho Module 4 |

## I. Overview

### I.1 Project Information
*   **Project Name:** Hệ thống CRM quản lý toàn trình vòng đời khách hàng
*   **Module Name:** Module 4 - Activities & Collaboration
*   **Description:** Module cốt lõi (cross-cutting) chịu trách nhiệm quản lý toàn bộ các hoạt động tương tác (cuộc gọi, email, cuộc họp, công việc), hệ thống bình luận (comment), tính năng cộng tác và hệ thống thông báo thời gian thực (real-time notifications) xuyên suốt các module khác trong hệ thống CRM.

### I.2 Project Team
*   **(Điền thông tin team dự án của đại ca vào đây)**

## II. Requirement Specification

### II.1 Problem description
Khối lượng công việc, tương tác với khách hàng, và trao đổi nội bộ trong một hệ thống CRM là rất lớn. Các nhân viên (Specialist, Support Agent), quản lý (Manager), và các phòng ban cần một công cụ tập trung để:
*   Giao việc, nhắc việc và theo dõi tiến độ công việc (Task Management).
*   Lưu vết mọi lịch sử tiếp xúc với khách hàng (Call, Email, Meeting) để làm giàu dữ liệu Customer 360°.
*   Bàn luận, trao đổi trực tiếp trên từng đối tượng cụ thể như Deal, Ticket, Customer (Comment Threading).
*   Nhận thông tin cập nhật tức thời về thay đổi trạng thái hoặc công việc được giao mà không cần tải lại trang (Real-time Notification).
Thiếu module này, hệ thống sẽ rời rạc, thông tin bị "silo" và việc phối hợp giữa các bộ phận (Marketing, Sales, Support) sẽ đứt gãy.

### II.2 Major Features
*   **Quản lý Hoạt động (Activity Management):** Tạo, cập nhật, hoàn thành các activities (Call, Email, Meeting, Task, Note). Đầu mối ghi nhận logs.
*   **Quản lý Công việc & Phân công (Task & Assignment):** Giao việc cho nhân viên, thiết lập deadline, nhắc nhở (reminder), theo dõi task quá hạn (overdue).
*   **Cộng tác & Thảo luận (Collaboration & Commenting):** Bình luận đa cấp (threading) đính kèm trên mọi Entity (Deal, Ticket, Customer, Lead). Hỗ trợ tag (@mention) và đính kèm file.
*   **Thông báo Thời gian thực (Real-time Notification):** Push notification qua SignalR cho các sự kiện như TaskAssigned, TicketCreated, Mention, Reminder, SLABreach.

### II.3 Context Diagram
Module 4 đóng vai trò trung tâm kết nối, nhận và gửi thông tin đến các module khác.
*   **Entities liên kết:** Customer (Module 3), Deal (Module 2), Lead (Module 1), Ticket (Module 5).
*   **Clients:** Web/Mobile App của nội bộ công ty (Manager, Specialist, Staff, Support Agent, Business Owner, System Admin).

### II.4 Nonfunction Requirements
| # | Feature | System Function | Description |
|---|---------|-----------------|-------------|
| 1 | Performance | Activity/Task/Comment CRUD | Hệ thống phải xử lý các API CRUD của `Activity`, `Task`, `Comment`, `Notification` với độ trễ p95 < 200ms và p99 < 400ms trong điều kiện vận hành bình thường. |
| 2 | Performance | Task & Notification Query | Hệ thống phải trả kết quả truy vấn `My Tasks` và `Notifications` (page size 20) với p95 < 300ms. |
| 3 | Performance | Unread Badge Count | Hệ thống phải cập nhật số thông báo chưa đọc với p95 < 100ms khi đọc từ Redis cache. |
| 4 | Real-time | SignalR Event Delivery | Hệ thống phải push các event `TaskAssigned`, `Mention`, `Reminder`, `SLABreach` tới client với end-to-end latency p95 < 500ms và p99 < 1s. |
| 5 | Throughput | Notification Hub Capacity | `NotificationHub` phải hỗ trợ tối thiểu 5,000 kết nối đồng thời và tối thiểu 1,000 notification events/phút mà không vi phạm SLA latency. |
| 6 | Availability | Module 4 Service Access | Module 4 phải đạt uptime tối thiểu 99.9%/tháng; khi SignalR gián đoạn, chức năng CRUD vẫn phải hoạt động. |
| 7 | Reliability | Notification Persistence | Hệ thống phải lưu notification bền vững để user offline có thể nhận lại sau khi reconnect/login. |
| 8 | Data Integrity | Event Deduplication | Hệ thống phải chống tạo trùng notification bằng cơ chế deduplicate theo `EventId` trong các luồng retry/replay. |
| 9 | Consistency | Unread Count Synchronization | Dữ liệu unread count giữa DB, cache và client phải đạt eventual consistency trong <= 2 giây. |
| 10 | Security | Authentication & Authorization | Toàn bộ API và Hub của Module 4 phải yêu cầu JWT hợp lệ và kiểm tra RBAC theo quyền tương ứng của Module 4. |
| 11 | Security | Comment and Attachment Protection | Hệ thống phải sanitize nội dung comment/note chống XSS; file đính kèm phải kiểm tra MIME/extension và quét malware trước khi phát hành URL. |
| 12 | Storage | Attachment Limits | Hệ thống phải giới hạn upload tối đa 10MB mỗi file và tối đa 5 file trên mỗi entity. |
| 13 | Scalability | Multi-node SignalR | Khi triển khai nhiều node, hệ thống phải sử dụng Redis backplane để đồng bộ SignalR và hỗ trợ scale-out ngang. |
| 14 | Observability | Monitoring & Alerting | Hệ thống phải ghi structured logs có `CorrelationId`, theo dõi latency/error rate/connection count và cảnh báo khi realtime p95 > 1s trong 5 phút hoặc disconnect rate > 5%. |

### II.5 Functional requirements

#### II.5.1 Actors
Sử dụng 9 actors chuẩn của hệ thống, nhưng tập trung vào nhóm Internal Roles:
1.  **System Admin:** Toàn quyền quản lý mọi activities và cấu hình hệ thống.
2.  **Business Owner:** Xem (read-only) bảng feed hoạt động, dashboard notification tổng quát.
3.  **Manager:** Giao task (Assign), xem task quá hạn của team, tạo/sửa hoạt động, bình luận, quản lý thông báo.
4.  **Specialist / Staff / Support Agent:** Nhận task, báo cáo hoàn thành, log call/email, tạo meeting, bình luận, đính kèm file, nhận và đánh dấu thông báo.

#### II.5.2 Use Cases

##### II.5.2.1 Diagram(s)
*(Đại ca tự vẽ UML Use Case Diagram gồm các Actor nối vào các bong bóng Use Case được liệt kê bên dưới nhé)*

##### II.5.2.2 Use case descriptions

| UC ID | Tên Use Case | Actor | Mô tả ngắn |
|---|---|---|---|
| **UC-A01** | Tạo Activity | Specialist, Manager, Staff, Support Agent, System Admin | Tạo một hoạt động mới (Call, Email, Meeting, Task, Note) gắn với một Entity cụ thể. |
| **UC-A02** | Hoàn thành Activity | Specialist, Manager, Staff, Support Agent | Đánh dấu một hoạt động (vd: Task) là đã hoàn thành (`Status = Completed`). |
| **UC-A03** | Gán Task | Manager, System Admin | Tạo và chỉ định người chịu trách nhiệm (AssignedTo) cho một công việc. Hệ thống kích hoạt *TaskAssignedEvent*. |
| **UC-A04** | Log cuộc gọi | Specialist, Support Agent | Ghi nhận chi tiết cuộc gọi (thời lượng, file ghi âm, kết quả Inbound/Outbound). |
| **UC-A05** | Log email | Specialist | Ghi nhận email đã gửi đi (Subject, Body, Người nhận) phục vụ tra cứu. |
| **UC-A06** | Lên lịch Meeting | Specialist, Manager, Staff, Support Agent, System Admin | Tạo lịch họp, mời người tham dự (Attendees), thiết lập thời gian và link online. |
| **UC-A07** | Thêm Comment | Specialist, Manager, Staff, Support Agent, System Admin | Viết bình luận vào một Deal, Ticket, Lead, v.v. |
| **UC-A08** | Reply Comment | Specialist, Manager, Staff, Support Agent, System Admin | Trả lời một bình luận có sẵn tạo thành hội thoại đa cấp (Threading). |
| **UC-A09** | Xem My Tasks | Specialist, Manager, Staff, Support Agent | Xem danh sách công việc cá nhân dưới dạng bảng, lọc theo độ ưu tiên, trạng thái, hạn chót. |
| **UC-A10** | Xem Overdue Tasks | Manager, System Admin | Liệt kê danh sách các task đã quá hạn (Overdue) của các thành viên trong team. |
| **UC-A11** | Xem Notifications | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Xem danh sách thông báo cá nhân, phân trang, hiển thị số thông báo chưa đọc (Unread badge). |
| **UC-A12** | Đánh dấu đã đọc | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Đánh dấu một hoặc tất cả thông báo là đã đọc (Mark as read). |
| **UC-A13** | Xem Activity Feed | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Xem dòng thời gian luồng hoạt động chung của toàn bộ team / phòng ban. |
| **UC-A14** | Upload File | Specialist, Manager, Staff, Support Agent, System Admin | Đính kèm tệp tin (hình ảnh, tài liệu) vào Activity hoặc Comment. |
| **UC-A15** | Reassign Task | Manager, System Admin | Chuyển công việc từ người được giao hiện tại sang người khác, giữ lại lịch sử phân công và phát sinh notification cho người mới. |
| **UC-A16** | Snooze/Mute Notification | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin | Tạm hoãn hoặc tắt thông báo theo loại sự kiện/thời gian để giảm nhiễu thông tin. |
| **UC-A17** | Quản lý Notification Preferences | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin | Cấu hình kênh và loại thông báo nhận (in-app, email), theo từng nhóm sự kiện của Module 4. |
| **UC-A18** | Tìm kiếm Activities/Comments | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin | Tìm kiếm full-text theo từ khóa, entity liên quan, người tạo và mốc thời gian. |
| **UC-A19** | Archive/Restore Activity | Manager, System Admin | Lưu trữ hoặc khôi phục activity/comment để dọn giao diện vận hành mà không làm mất audit trail. |
| **UC-A20** | Đồng bộ Notification sau Reconnect | System (tự động) | Khi client reconnect SignalR, hệ thống tự đối soát và đồng bộ trạng thái unread/read để tránh lệch badge count. |

##### II.5.2.3 Functional Description Tables

**UC ID and Name: UC-A01 - Tạo Activity**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | System |
| Trigger | Người dùng chọn chức năng tạo activity từ màn hình liên quan. |
| Description | Tạo một activity mới thuộc loại Call, Email, Meeting, Task hoặc Note và gắn với một entity cụ thể. |
| Preconditions | Người dùng đã đăng nhập; có quyền tạo activity; entity liên quan tồn tại. |
| Postconditions | Activity được lưu thành công; audit trail được ghi nhận; có thể phát sinh notification hoặc timeline update. |
| Normal Flow | 1. Người dùng mở form tạo activity.<br>2. Nhập loại activity và thông tin bắt buộc.<br>3. Chọn entity liên quan.<br>4. Hệ thống validate dữ liệu.<br>5. Hệ thống lưu activity và trả kết quả thành công. |
| Alternative Flows | 3a. Nếu activity là Task hoặc Meeting, hệ thống yêu cầu thêm thông tin đặc thù như deadline hoặc attendees. |
| Exceptions | Dữ liệu thiếu; không đủ quyền; entity liên quan không tồn tại. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A01 |
| Other Information | Có thể mở rộng thêm template cho từng loại activity. |
| Assumptions | Hệ thống đã có danh sách entity và user hợp lệ để tham chiếu. |

**UC ID and Name: UC-A02 - Hoàn thành Activity**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | Người dùng chọn thao tác Complete trên một activity. |
| Description | Đánh dấu activity là đã hoàn thành và cập nhật trạng thái thực thi. |
| Preconditions | Người dùng đã đăng nhập; có quyền cập nhật activity; activity đang ở trạng thái có thể hoàn thành. |
| Postconditions | `Status = Completed`; `CompletedAt` được cập nhật; có thể ghi timeline hoặc notification liên quan. |
| Normal Flow | 1. Người dùng mở activity.<br>2. Chọn Complete.<br>3. Hệ thống kiểm tra trạng thái hợp lệ.<br>4. Hệ thống cập nhật trạng thái và thời gian hoàn thành.<br>5. Trả kết quả thành công. |
| Alternative Flows | 2a. Người dùng thêm ghi chú hoàn thành trước khi xác nhận. |
| Exceptions | Activity đã completed/cancelled; không đủ quyền; activity không tồn tại. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A02 |
| Other Information | Có thể dùng để kích hoạt đồng bộ `CustomerTimeline`. |
| Assumptions | Activity lifecycle đã được định nghĩa rõ trong domain. |

**UC ID and Name: UC-A03 - Gán Task**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | Assignee, System |
| Trigger | Quản lý tạo task mới và chọn người được giao. |
| Description | Tạo task và gán cho một nhân viên cụ thể để theo dõi thực thi. |
| Preconditions | Người dùng đã đăng nhập; có quyền assign task; assignee tồn tại và đang active. |
| Postconditions | Task được tạo; notification được lưu; `TaskAssignedEvent` được phát; assignee thấy task trong danh sách cá nhân. |
| Normal Flow | 1. Manager mở form tạo task.<br>2. Nhập subject, deadline, priority.<br>3. Chọn assignee.<br>4. Hệ thống lưu task.<br>5. Hệ thống tạo notification.<br>6. SignalR push notification cho assignee. |
| Alternative Flows | 3a. Nếu assignee offline, hệ thống chỉ lưu notification và gửi khi user online trở lại. |
| Exceptions | Assignee không hợp lệ; deadline không hợp lệ; lỗi push realtime. |
| Priority | Critical |
| Frequency of Use | High |
| Business Rules | BR-A03 |
| Other Information | Đây là một trong các flow realtime cốt lõi của Module 4. |
| Assumptions | SignalR hub và notification service đã được cấu hình. |

**UC ID and Name: UC-A04 - Log cuộc gọi**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Support Agent |
| Secondary Actor | System |
| Trigger | Người dùng chọn log call sau hoặc trong khi thực hiện cuộc gọi. |
| Description | Ghi nhận thông tin chi tiết của cuộc gọi để phục vụ tra cứu và lịch sử tương tác. |
| Preconditions | Người dùng đã đăng nhập; có quyền tạo activity; entity liên quan tồn tại. |
| Postconditions | Activity loại Call và bản ghi CallLog được lưu. |
| Normal Flow | 1. Người dùng chọn Log Call.<br>2. Nhập duration, direction, outcome, recording URL nếu có.<br>3. Chọn entity liên quan.<br>4. Hệ thống validate và lưu dữ liệu. |
| Alternative Flows | 2a. Nếu không có recording, trường RecordingUrl được bỏ trống. |
| Exceptions | Thông tin thời lượng không hợp lệ; entity liên quan không tồn tại. |
| Priority | Medium |
| Frequency of Use | High |
| Business Rules | BR-A04 |
| Other Information | Có thể tích hợp tổng đài trong giai đoạn mở rộng. |
| Assumptions | Nguồn dữ liệu cuộc gọi có thể nhập tay hoặc đồng bộ từ hệ thống ngoài. |

**UC ID and Name: UC-A05 - Log email**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist |
| Secondary Actor | System |
| Trigger | Người dùng chọn ghi nhận email đã gửi. |
| Description | Lưu lịch sử email gửi đi để truy vết trao đổi và phục vụ timeline. |
| Preconditions | Người dùng đã đăng nhập; có quyền log email; có thông tin người nhận hợp lệ. |
| Postconditions | Activity loại Email và EmailLog được lưu thành công. |
| Normal Flow | 1. Người dùng mở form log email.<br>2. Nhập người gửi, người nhận, subject, body.<br>3. Chọn entity liên quan.<br>4. Hệ thống validate và lưu email log. |
| Alternative Flows | 2a. Có thể nhập thêm CC hoặc trạng thái tracking mở/click nếu có. |
| Exceptions | Email không hợp lệ; body quá dài; entity không tồn tại. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A05 |
| Other Information | Có thể tích hợp email provider để auto-log trong tương lai. |
| Assumptions | Dữ liệu email có thể nhập tay nếu chưa tích hợp hệ thống gửi mail. |

**UC ID and Name: UC-A06 - Lên lịch Meeting**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | Attendees, System |
| Trigger | Người dùng tạo lịch họp mới. |
| Description | Tạo meeting với thời gian, địa điểm hoặc link online và danh sách người tham dự. |
| Preconditions | Người dùng đã đăng nhập; có quyền tạo meeting; thời gian hợp lệ. |
| Postconditions | Activity loại Meeting và bản ghi Meeting được lưu; có thể gửi reminder cho attendees. |
| Normal Flow | 1. Người dùng nhập thông tin cuộc họp.<br>2. Chọn attendees.<br>3. Thiết lập thời gian bắt đầu và kết thúc.<br>4. Hệ thống validate dữ liệu.<br>5. Hệ thống lưu meeting và lên lịch reminder. |
| Alternative Flows | 2a. Meeting nội bộ có thể không gắn với customer/deal cụ thể. |
| Exceptions | Thời gian không hợp lệ; attendees không tồn tại; xung đột dữ liệu. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A06 |
| Other Information | Có thể mở rộng đồng bộ lịch với Outlook/Google Calendar. |
| Assumptions | Danh sách attendees là user nội bộ hợp lệ. |

**UC ID and Name: UC-A07 - Thêm Comment**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | Mentioned Users, System |
| Trigger | Người dùng viết comment trên entity. |
| Description | Tạo comment mới gắn với Deal, Ticket, Lead, Customer hoặc Activity. |
| Preconditions | Người dùng đã đăng nhập; có quyền comment; entity tồn tại. |
| Postconditions | Comment được lưu; có thể phát sinh notification nếu có mention. |
| Normal Flow | 1. Người dùng nhập nội dung comment.<br>2. Chọn entity liên quan.<br>3. Hệ thống sanitize nội dung.<br>4. Lưu comment.<br>5. Nếu có mention, tạo notification tương ứng. |
| Alternative Flows | 2a. Người dùng đính kèm file cùng comment. |
| Exceptions | Nội dung rỗng; entity không tồn tại; file đính kèm không hợp lệ. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A07 |
| Other Information | Đây là nền tảng collaboration chính của module. |
| Assumptions | Mention parser đã hỗ trợ định dạng người dùng nội bộ. |

**UC ID and Name: UC-A08 - Reply Comment**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | Mentioned Users, System |
| Trigger | Người dùng nhấn Reply trên một comment hiện có. |
| Description | Tạo phản hồi cho comment cha để hình thành thread trao đổi đa cấp. |
| Preconditions | Comment cha tồn tại; người dùng có quyền comment trên entity. |
| Postconditions | Comment con được lưu với `ParentCommentId`; có thể tạo notification cho người liên quan. |
| Normal Flow | 1. Người dùng chọn Reply.<br>2. Nhập nội dung phản hồi.<br>3. Hệ thống kiểm tra comment cha.<br>4. Lưu comment con.<br>5. Gửi notification nếu cần. |
| Alternative Flows | 2a. Có thể reply kèm mention hoặc attachment. |
| Exceptions | Comment cha không tồn tại; thread bị archive; nội dung không hợp lệ. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A08 |
| Other Information | Nên giới hạn độ sâu thread ở tầng UI nếu cần. |
| Assumptions | Hệ thống hỗ trợ hiển thị thread comment phân cấp. |

**UC ID and Name: UC-A09 - Xem My Tasks**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | Người dùng truy cập màn hình My Tasks. |
| Description | Hiển thị danh sách task cá nhân theo quyền và bộ lọc được chọn. |
| Preconditions | Người dùng đã đăng nhập. |
| Postconditions | Danh sách task cá nhân được hiển thị. |
| Normal Flow | 1. Người dùng mở màn hình My Tasks.<br>2. Chọn filter theo status, priority hoặc due date.<br>3. Hệ thống truy vấn danh sách task được giao cho user.<br>4. Hiển thị kết quả. |
| Alternative Flows | 2a. Người dùng sắp xếp theo deadline hoặc overdue. |
| Exceptions | Lỗi truy vấn dữ liệu; user không có task nào. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A09 |
| Other Information | Có thể bổ sung board view ở phiên bản sau. |
| Assumptions | Hệ thống hỗ trợ paging và filtering chuẩn. |

**UC ID and Name: UC-A10 - Xem Overdue Tasks**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | System |
| Trigger | Manager mở danh sách overdue tasks của team. |
| Description | Liệt kê các task quá hạn để giám sát tiến độ và xử lý chậm trễ. |
| Preconditions | Người dùng có quyền xem task của team. |
| Postconditions | Danh sách overdue tasks được hiển thị. |
| Normal Flow | 1. Người dùng truy cập Overdue Tasks.<br>2. Hệ thống lọc các task có `Deadline < now` và chưa completed.<br>3. Hiển thị danh sách theo team hoặc phòng ban. |
| Alternative Flows | 2a. Có thể lọc theo assignee hoặc mức priority. |
| Exceptions | Không có dữ liệu; lỗi truy vấn. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A10 |
| Other Information | Dùng để hỗ trợ manager escalations. |
| Assumptions | Team membership đã xác định ở hệ thống identity/organization. |

**UC ID and Name: UC-A11 - Xem Notifications**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | Người dùng mở trung tâm thông báo. |
| Description | Xem danh sách notification cá nhân, trạng thái đọc/chưa đọc và đường dẫn hành động. |
| Preconditions | Người dùng đã đăng nhập. |
| Postconditions | Danh sách notification được hiển thị với phân trang. |
| Normal Flow | 1. Người dùng mở Notifications.<br>2. Hệ thống tải danh sách notification theo user hiện tại.<br>3. Hiển thị unread badge count.<br>4. Người dùng có thể click từng thông báo để điều hướng. |
| Alternative Flows | 2a. Người dùng lọc theo loại notification hoặc trạng thái read/unread. |
| Exceptions | Lỗi kết nối DB hoặc cache; badge count không đồng bộ tạm thời. |
| Priority | Critical |
| Frequency of Use | High |
| Business Rules | BR-A11 |
| Other Information | Có thể hỗ trợ infinite scroll hoặc paging truyền thống. |
| Assumptions | Unread count đã được cache bằng Redis. |

**UC ID and Name: UC-A12 - Đánh dấu đã đọc**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | Người dùng chọn mark-as-read cho một hoặc nhiều notification. |
| Description | Cập nhật trạng thái đọc cho notification và đồng bộ lại badge count. |
| Preconditions | Notification thuộc về user hiện tại. |
| Postconditions | `IsRead = true`; unread count giảm tương ứng; UI được đồng bộ. |
| Normal Flow | 1. Người dùng chọn một notification hoặc Mark all as read.<br>2. Hệ thống kiểm tra quyền sở hữu notification.<br>3. Cập nhật trạng thái read.<br>4. Tính lại unread count.<br>5. Push cập nhật badge tới client nếu cần. |
| Alternative Flows | 1a. Người dùng đánh dấu đọc trực tiếp từ popup realtime. |
| Exceptions | Notification không tồn tại; notification không thuộc user hiện tại. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A12 |
| Other Information | Có thể dùng batch update để tối ưu hiệu năng. |
| Assumptions | Notification center và badge count dùng cùng nguồn dữ liệu logic. |

**UC ID and Name: UC-A13 - Xem Activity Feed**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | Người dùng truy cập màn hình Activity Feed. |
| Description | Hiển thị luồng hoạt động tổng hợp của team hoặc phòng ban theo thời gian. |
| Preconditions | Người dùng đã đăng nhập và có quyền xem feed. |
| Postconditions | Activity feed được hiển thị theo phạm vi quyền. |
| Normal Flow | 1. Người dùng mở Activity Feed.<br>2. Hệ thống truy vấn activity theo phạm vi dữ liệu được phép.<br>3. Sắp xếp theo thời gian mới nhất.<br>4. Hiển thị feed. |
| Alternative Flows | 2a. Có thể lọc theo loại activity hoặc entity. |
| Exceptions | Không có dữ liệu; lỗi truy vấn. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A13 |
| Other Information | Có thể bổ sung realtime feed update ở giai đoạn sau. |
| Assumptions | Hệ thống có chiến lược phân trang cho feed dài. |

**UC ID and Name: UC-A14 - Upload File**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | File Storage Service, System |
| Trigger | Người dùng chọn upload file tại Activity hoặc Comment. |
| Description | Tải tệp đính kèm lên hệ thống và liên kết với entity tương ứng. |
| Preconditions | Người dùng có quyền upload; entity tồn tại; file hợp lệ theo policy. |
| Postconditions | File được lưu; metadata attachment được tạo; entity có liên kết tới attachment. |
| Normal Flow | 1. Người dùng chọn file.<br>2. Hệ thống kiểm tra kích thước và định dạng.<br>3. Upload file lên storage.<br>4. Lưu metadata attachment vào DB.<br>5. Trả URL hoặc reference thành công. |
| Alternative Flows | 2a. Upload nhiều file trong giới hạn cho phép. |
| Exceptions | File vượt quá dung lượng; định dạng không hợp lệ; lỗi upload storage. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A14 |
| Other Information | Có thể tích hợp malware scanning bất đồng bộ. |
| Assumptions | Hệ thống có storage service như Azure Blob hoặc MinIO. |

**UC ID and Name: UC-A15 - Reassign Task**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | Old Assignee, New Assignee, System |
| Trigger | Manager chọn thao tác reassign trên task hiện có. |
| Description | Chuyển task từ người được giao hiện tại sang người mới mà vẫn giữ lịch sử phân công. |
| Preconditions | Task tồn tại; người dùng có quyền reassign; assignee mới hợp lệ. |
| Postconditions | `AssignedTo` được cập nhật; lịch sử thay đổi được lưu; notification gửi tới assignee mới. |
| Normal Flow | 1. Manager mở task.<br>2. Chọn Reassign.<br>3. Chọn assignee mới.<br>4. Hệ thống validate.<br>5. Cập nhật task và lưu lịch sử.<br>6. Gửi notification cho assignee mới. |
| Alternative Flows | 3a. Có thể nhập lý do reassign để lưu audit. |
| Exceptions | Task đã completed/cancelled; assignee mới không hợp lệ; manager không đủ quyền. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A15 |
| Other Information | Có thể dùng để cân bằng tải công việc trong team. |
| Assumptions | Có nơi lưu assignment history hoặc audit log chi tiết. |

**UC ID and Name: UC-A16 - Snooze/Mute Notification**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin |
| Secondary Actor | System |
| Trigger | Người dùng chọn snooze hoặc mute thông báo. |
| Description | Tạm hoãn hoặc tắt notification theo loại sự kiện hoặc khoảng thời gian. |
| Preconditions | Người dùng đã đăng nhập; notification preference feature đã bật. |
| Postconditions | Preference snooze/mute được lưu và áp dụng cho các notification tiếp theo. |
| Normal Flow | 1. Người dùng mở cài đặt notification hoặc menu nhanh.<br>2. Chọn loại sự kiện cần snooze/mute.<br>3. Chọn thời gian áp dụng.<br>4. Hệ thống lưu preference.<br>5. Notification mới được xử lý theo preference đó. |
| Alternative Flows | 2a. Chọn mute vĩnh viễn cho một nhóm sự kiện. |
| Exceptions | Cấu hình không hợp lệ; lỗi lưu preference. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A16 |
| Other Information | Giúp giảm noise khi số lượng event lớn. |
| Assumptions | Hệ thống có cơ chế phân loại notification theo event type. |

**UC ID and Name: UC-A17 - Quản lý Notification Preferences**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin |
| Secondary Actor | System |
| Trigger | Người dùng truy cập phần Notification Preferences. |
| Description | Cấu hình loại thông báo và kênh nhận thông báo theo nhu cầu cá nhân. |
| Preconditions | Người dùng đã đăng nhập. |
| Postconditions | Preference được lưu và được áp dụng cho các event tương lai. |
| Normal Flow | 1. Người dùng mở Notification Preferences.<br>2. Chọn bật/tắt từng loại event.<br>3. Chọn kênh nhận như in-app hoặc email.<br>4. Hệ thống lưu cấu hình. |
| Alternative Flows | 2a. Áp dụng nhanh từ template cấu hình mặc định theo role. |
| Exceptions | Kênh không khả dụng; lỗi lưu preference. |
| Priority | Medium |
| Frequency of Use | Low |
| Business Rules | BR-A17 |
| Other Information | Nên lưu preference theo event type và channel. |
| Assumptions | Email channel có thể chưa bật ở giai đoạn đầu nhưng cấu trúc nên hỗ trợ. |

**UC ID and Name: UC-A18 - Tìm kiếm Activities/Comments**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin |
| Secondary Actor | Search Engine, System |
| Trigger | Người dùng nhập từ khóa hoặc bộ lọc tìm kiếm. |
| Description | Tìm kiếm full-text trên activities và comments theo từ khóa, entity, creator hoặc mốc thời gian. |
| Preconditions | Người dùng đã đăng nhập; dữ liệu đã được index hoặc có cơ chế search phù hợp. |
| Postconditions | Kết quả tìm kiếm được hiển thị theo quyền truy cập. |
| Normal Flow | 1. Người dùng nhập từ khóa.<br>2. Chọn bộ lọc nếu cần.<br>3. Hệ thống truy vấn dữ liệu search.<br>4. Trả kết quả theo mức độ liên quan hoặc thời gian. |
| Alternative Flows | 2a. Người dùng tìm kiếm theo entity cụ thể hoặc khoảng thời gian. |
| Exceptions | Không có kết quả; lỗi search index; query không hợp lệ. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A18 |
| Other Information | Có thể dùng PostgreSQL full-text search hoặc Elasticsearch. |
| Assumptions | Hệ thống có index phù hợp để đảm bảo hiệu năng. |

**UC ID and Name: UC-A19 - Archive/Restore Activity**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | System |
| Trigger | Người dùng chọn archive hoặc restore activity/comment. |
| Description | Ẩn bớt dữ liệu khỏi giao diện vận hành nhưng vẫn giữ lịch sử và khả năng khôi phục. |
| Preconditions | Activity/comment tồn tại; người dùng có quyền archive/restore. |
| Postconditions | Bản ghi được chuyển sang trạng thái archive hoặc restore; audit trail được cập nhật. |
| Normal Flow | 1. Người dùng chọn record cần archive/restore.<br>2. Xác nhận thao tác.<br>3. Hệ thống cập nhật trạng thái archive.<br>4. Dữ liệu được loại khỏi danh sách vận hành mặc định hoặc được hiển thị lại nếu restore. |
| Alternative Flows | 2a. Archive hàng loạt theo điều kiện quản trị. |
| Exceptions | Record không tồn tại; record đã ở trạng thái đích; không đủ quyền. |
| Priority | Medium |
| Frequency of Use | Low |
| Business Rules | BR-A19 |
| Other Information | Hữu ích cho cleanup dữ liệu lâu dài. |
| Assumptions | Thiết kế DB hỗ trợ trạng thái archive hoặc soft delete. |

**UC ID and Name: UC-A20 - Đồng bộ Notification sau Reconnect**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System (tự động) |
| Secondary Actor | Logged-in User, SignalR Client |
| Trigger | Client mất kết nối rồi reconnect lại vào SignalR Hub. |
| Description | Hệ thống tự đồng bộ lại notification và unread count để tránh lệch trạng thái hiển thị sau reconnect. |
| Preconditions | User đã xác thực lại kết nối; session client còn hợp lệ. |
| Postconditions | Notification state và badge count trên client khớp với trạng thái hệ thống. |
| Normal Flow | 1. Client reconnect tới SignalR Hub.<br>2. Hệ thống xác định user và trạng thái kết nối.<br>3. Tải unread count hiện tại và các notification còn thiếu.<br>4. Đồng bộ về client.<br>5. UI cập nhật badge và danh sách notification. |
| Alternative Flows | 3a. Nếu chỉ lệch badge count, hệ thống chỉ gửi unread count mới thay vì đồng bộ toàn bộ danh sách. |
| Exceptions | Token hết hạn; reconnect thất bại; DB/cache không sẵn sàng. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A20 |
| Other Information | Đây là use case vận hành quan trọng để bảo đảm trải nghiệm realtime ổn định. |
| Assumptions | Client hỗ trợ auto-reconnect và có cơ chế request resync. |

##### II.5.2.4 Business Rules Summary

| ID | Use Case | Business Rule | Business Rule Description |
|---|---|---|---|
| BR-A01 | Tạo Activity | Valid Related Entity Reference | Activity phải gắn với một `RelatedEntityType` và `RelatedEntityId` hợp lệ. |
| BR-A02 | Hoàn thành Activity | Valid Activity State Transition | Chỉ cho phép chuyển activity sang `Completed` từ các trạng thái hợp lệ như `Planned` hoặc `InProgress`. |
| BR-A03 | Gán Task | Mandatory Assignment Audit and Event Emission | Task assignment phải ghi nhận `AssignedBy`, `AssignedTo`, `Deadline` và phát sinh `TaskAssignedEvent`. |
| BR-A04 | Log cuộc gọi | One-to-One CallLog Relation | `CallLog` phải gắn 1-1 với `Activity` loại `Call`. |
| BR-A05 | Log email | One-to-One EmailLog Relation | `EmailLog` phải gắn với `Activity` loại `Email`. |
| BR-A06 | Lên lịch Meeting | Valid Meeting Time Window | `StartTime` phải nhỏ hơn `EndTime`; reminder được xác định theo cấu hình `ReminderBefore`. |
| BR-A07 | Thêm Comment | Valid Entity Reference and Sanitized Content | Comment phải gắn với `EntityType` và `EntityId` hợp lệ; nội dung phải được sanitize trước khi lưu. |
| BR-A08 | Reply Comment | Valid Parent Comment Reference | Comment trả lời phải tham chiếu tới `ParentCommentId` hợp lệ. |
| BR-A09 | Xem My Tasks | Permission-based Task Visibility | Chỉ hiển thị task mà user hiện tại có quyền truy cập. |
| BR-A10 | Xem Overdue Tasks | Overdue Status Determination | Task overdue phải có `IsOverdue = true` hoặc được suy ra từ deadline và trạng thái chưa hoàn thành. |
| BR-A11 | Xem Notifications | Owner-based Notification Visibility | Chỉ hiển thị notification thuộc `UserId` hiện tại. |
| BR-A12 | Đánh dấu đã đọc | Recipient-only Read Update | Chỉ user nhận notification mới được phép đánh dấu đã đọc. |
| BR-A13 | Xem Activity Feed | Role-based Feed Scope | Activity feed phải tuân theo permission scope của từng role. |
| BR-A14 | Upload File | Attachment Size and Security Validation | Tối đa 10MB/file, 5 file/entity và file phải qua kiểm tra định dạng/bảo mật trước khi sử dụng. |
| BR-A15 | Reassign Task | Assignment Change Audit | Hệ thống phải lưu audit về người cũ, người mới và thời điểm reassign task. |
| BR-A16 | Snooze/Mute Notification | Critical Alert Protection | Không được mute các cảnh báo bắt buộc nếu tổ chức quy định loại event đó là critical. |
| BR-A17 | Quản lý Notification Preferences | User-scoped Preference Enforcement | Preference notification chỉ áp dụng cho user hiện tại; một số event hệ thống có thể bắt buộc hiển thị in-app. |
| BR-A18 | Tìm kiếm Activities/Comments | Permission-filtered Search Results | Search chỉ trả về dữ liệu mà actor hiện tại có quyền xem. |
| BR-A19 | Archive/Restore Activity | No Hard Delete of Audit Data | Archive không được xóa cứng dữ liệu audit; restore phải giữ nguyên quan hệ dữ liệu. |
| BR-A20 | Đồng bộ Notification sau Reconnect | Eventual Consistency After Reconnect | Unread count sau reconnect phải đạt eventual consistency với DB/cache trong <= 2 giây. |

#### II.5.3 Activity diagram
*(Đại ca vẽ Activity Diagram Flow cho các quy trình chính, ví dụ Flow thông báo Real-time:)*
1. Manager "Gán Task" -> API Server lưu Task -> Tạo Notification record trong DB -> Bắn event qua SignalR Hub -> Client Agent nhận tín hiệu update badge count và popup toast -> Agent click "Mark as Read".

## III. Analysis models

### III.1 Interaction diagrams
*(Đại ca vẽ Sequence Diagrams cho các tính năng quan trọng. Gợi ý 2 sequence cốt lõi:)*
1.  **Sequence Diagram: Gán Task & Nhận Noti:** User (Manager) -> API (Create Task) -> DB (Save Task & Save Notification) -> Redis/MessageBroker (Publish Event) -> SignalR Hub -> User (Specialist - Client browser).
2.  **Sequence Diagram: Tạo Comment Thread:** User -> API (Post Comment) -> Check Entity Exists -> Save Comment -> Bắn Notification nếu có @mention.

### III.2 State diagram
**State Diagram cho Activity/Task:**
`Planned` ---> (Start work) ---> `InProgress` ---> (Done) ---> `Completed`
  |                                 |
  +------> (Cancel) --------------->+-----------------------> `Cancelled`

## IV. Design specification

### IV.1 Integrated Communication Diagrams
Sơ đồ giao tiếp tích hợp tập trung vào việc Module 4 (Activities) Publish events thông qua Message Broker (in-memory hoặc Redis) cấu trúc pub/sub. Các module khác nhận event này để thực thi logic của chúng, và ngược lại Module 4 lắng nghe event từ các module khác (ví dụ: `DealWonEvent` từ Module 2) để tạo Notification.

### IV.2 System High-Level Design
Sử dụng kiến trúc Modular Monolith.
Client App <---> (REST API & SignalR WebSockets) <---> Controller/Endpoints Layer <---> Application Layer (CQRS - MediatR) <---> Domain Layer (Entities, Rules) <---> Infrastructure Layer (PostgreSQL, Blob Storage).

### IV.3 Component and Package Diagram
*   `Activities.Presentation`: Controller API (`ActivitiesController`, `NotificationsController`, `CommentsController`) và `SignalR Hubs` (`NotificationHub`).
*   `Activities.Application`: Chứa các Command (VD: `CreateTaskCommand`, `MarkNotificationReadCommand`) và Query.
*   `Activities.Domain`: Entities (Activity, Task, Meeting, CallLog, Notification, Comment, Attachment) và Domain Events.
*   `Activities.Infrastructure`: Entity Framework Core DBContext cấu hình schema `activities`, file storage service.

### IV.4 Class diagram
Dựa trên Domain Entities định nghĩa ở file phân tích tổng:
*   `Activity` (Id, Type, Subject, Status, OwnerId, RelatedEntityType, RelatedEntityId)
*   `Task` (kế thừa/refer tới Activity, AssignedTo, AssignedBy, Deadline)
*   `Meeting`, `CallLog`, `EmailLog` (tương tự Task)
*   `Comment` (Id, EntityId, EntityType, Content, ParentCommentId)
*   `Notification` (Id, UserId, Type, Message, IsRead)
*   `Attachment` (Id, EntityId, EntityType, FileUrl)

### IV.5 Database Design
Sử dụng Schema: `activities`
*   Bảng `activities`: Lưu thông tin chung của mọi loại hoạt động.
*   Bảng phụ (`tasks`, `meetings`, `call_logs`, `email_logs`): Chứa các field đặc thù, liên kết 1-1 với `activities` qua `ActivityId`.
*   Bảng `comments`: (Id, EntityType, EntityId, Content, CreatedBy, ParentCommentId).
*   Bảng `notifications`: (Id, UserId, Type, Title, Message, IsRead).
*   Bảng `attachments`: (Id, EntityType, EntityId, FileUrl).
*(Có thể vẽ thêm DBML hoặc ERD chi tiết cho schema này)*

## V. Implementation

### V.1 Map architecture to the structure of the project
Tạo thư mục theo chuẩn Clean Architecture trong cấu trúc project:
`src/Modules/Activities/`
  `-> Activities.Domain/`
  `-> Activities.Application/`
  `-> Activities.Infrastructure/`
  `-> Activities.Presentation/`

### V.2 Map Class Diagram and Interaction Diagram to Code
*   Khai báo entities bằng code C# trong tầng Domain.
*   Setup mapping Entity Framework Core (DbSet và FluentAPI) cho schema trong tầng Infrastructure.
*   Khởi tạo Command/Queries handle logic (ví dụ `CreateActivityHandler`) trong tầng Application. Lắng nghe DomainEvents bằng `INotificationHandler<T>`.
*   Tạo RESTful APIs `[ApiController]` ứng với các Use Cases. Đăng ký SignalR Hub route trong API host.

## V. Applying Alternative Architecture Patterns

### V.1 Applying the service-oriented architecture
Vì dự án dùng Modular Monolith, Module 4 đóng vai trò như một "Service" (ví dụ: `NotificationService`, `ActivityLogService`). Các Module khác (ví dụ Sales) sẽ tương tác với Activities thông qua các interface trung gian (`IActivityModuleApi`) hoặc giao tiếp gián tiếp qua events (MediatR), thay vì call database trực tiếp, bắt chước mô hình kết nối của SOA hoặc Microservices.

### V.2 Applying Service Discovery Pattern in the service-oriented architecture
Trong kiến trúc hiện hành Monolith thì pattern này chưa thực sự cần thiết vì các module chạy chung trên một process. Tuy nhiên, nếu sau này scale up Module 4 thành `Notification Microservice` độc lập (do tải gửi realtime lớn), sẽ áp dụng Service Discovery (như Consul hoặc Eureka) để API Gateway hoặc các Core service định tuyến request gọi tạo Noti/Task sang đúng server IP xử lý.

# Giải thích thiết kế Database CRM v2.0

> Tài liệu này trình bày **các quyết định thiết kế quan trọng** khi xây dựng lại toàn bộ database cho hệ thống CRM — từ phân tích nghiệp vụ 5 module đến cấu trúc vật lý trên PostgreSQL 16.

---

## Mục lục

1. [Tổng quan kiến trúc: Schema-per-Module](#1-tổng-quan-kiến-trúc-schema-per-module)
2. [Schema `identity` — Xác thực & Phân quyền](#2-schema-identity--xác-thực--phân-quyền)
3. [Schema `marketing` — Chiến dịch & Quản lý Lead](#3-schema-marketing--chiến-dịch--quản-lý-lead)
4. [Schema `customer` — Customer 360°](#4-schema-customer--customer-360)
5. [Schema `sales` — Pipeline & Quản lý Deal](#5-schema-sales--pipeline--quản-lý-deal)
6. [Schema `activities` — Hoạt động & Cộng tác](#6-schema-activities--hoạt-động--cộng-tác)
7. [Schema `support` — Dịch vụ Khách hàng & Customer Success](#7-schema-support--dịch-vụ-khách-hàng--customer-success)
8. [Tổng kết](#8-tổng-kết)

---

## 1. Tổng quan kiến trúc: Schema-per-Module

### Quyết định

Sử dụng **một database PostgreSQL duy nhất**, chia thành **6 schema** tương ứng với các bounded context:

| Schema | Module | Số bảng |
|--------|--------|---------|
| `identity` | Authentication & RBAC | 6 |
| `marketing` | Campaign & Lead Management | 6 |
| `customer` | Customer 360° (trái tim hệ thống) | 6 |
| `sales` | Pipeline & Deal Management | 8 |
| `activities` | Activities & Collaboration (cross-cutting) | 11 |
| `support` | Customer Success & Ticketing | 6 |
| **Tổng** | | **43** |

### Tại sao?

- **Logical isolation**: Mỗi module có namespace riêng (`marketing.leads`, `sales.deals`), tránh xung đột tên bảng và thể hiện rõ ownership — bảng nào thuộc module nào.
- **Independent migration**: EF Core tạo migration riêng cho từng schema. Module Marketing có thể thay đổi cấu trúc mà không ảnh hưởng migration của module Sales.
- **Clean Architecture alignment**: Schema = Bounded Context = Module = một folder trong `src/`. Mapping 1-1 giúp developer không nhầm lẫn.
- **Không tách database vật lý**: Vì đây là Modular Monolith (không phải Microservices), các module cần JOIN xuyên schema cho dashboard và báo cáo. Một database duy nhất cho phép cross-schema FK và transaction ACID đầy đủ.

### Tại sao không dùng Microservices (mỗi module = database riêng)?

| Tiêu chí | Modular Monolith | Microservices |
|-----------|-------------------|---------------|
| Cross-module JOIN | ✅ Trực tiếp | ❌ Phải dùng API call hoặc eventual consistency |
| Transaction ACID | ✅ Đầy đủ | ❌ Cần Saga pattern |
| Độ phức tạp vận hành | Thấp | Rất cao |
| Phù hợp course project | ✅ | ❌ Over-engineering |

---

## 2. Schema `identity` — Xác thực & Phân quyền

### Mục tiêu nghiệp vụ

Quản lý toàn bộ vòng đời người dùng: đăng nhập, cấp quyền theo vai trò (RBAC), và duy trì session an toàn bằng JWT refresh token.

### Các bảng

| Bảng | Vai trò |
|------|---------|
| `users` | Tài khoản hệ thống (admin, manager, staff, agent…) |
| `roles` | Tập hợp quyền theo chức danh |
| `user_roles` | Junction N:M — một user có nhiều role |
| `permissions` | Quyền chi tiết theo module (`Lead.Create`, `Deal.ViewAll`) |
| `role_permissions` | Junction N:M — một role có nhiều permission |
| `refresh_tokens` | Lưu trữ JWT refresh token, hỗ trợ revoke |

### Quyết định thiết kế

#### RBAC 2 lớp: Role → Permission

Không gán permission trực tiếp cho user mà phải đi qua role. Lý do:

- **Quản lý dễ hơn**: Khi onboard nhân viên mới, chỉ cần gán role `staff` — tự động nhận đủ permission.
- **Audit rõ ràng**: "User này có quyền gì?" → query `user_roles` JOIN `role_permissions`.
- **Linh hoạt**: Admin có thể tạo role tuỳ chỉnh (`senior_specialist`) với tập permission riêng mà không sửa code.

#### Permission theo module

Cột `permissions.module` phân loại permission theo schema chủ quản (`marketing`, `sales`...). Giúp lọc nhanh: "Tất cả quyền của module Sales" mà không cần đọc toàn bộ `code`.

#### Refresh Token — Soft Delete

`revoked_at` thay vì xoá row khi logout hoặc đổi mật khẩu. Lý do:
- Giữ được audit trail (token nào đã revoke, khi nào).
- Cleanup job định kỳ xoá token đã hết hạn, không ảnh hưởng logic runtime.

---

## 3. Schema `marketing` — Chiến dịch & Quản lý Lead

### Mục tiêu nghiệp vụ

Tạo và vận hành chiến dịch marketing đa kênh, thu thập lead từ nhiều nguồn, chấm điểm tự động và chuyển đổi lead qualified thành customer.

### Các bảng

| Bảng | Vai trò |
|------|---------|
| `campaigns` | Chiến dịch marketing (Email / SMS / Social / Event) |
| `campaign_channels` | Cấu hình từng kênh trong chiến dịch |
| `web_forms` | Form nhúng website để thu thập lead |
| `leads` | Thông tin prospect chưa thành customer |
| `lead_scores` | Log từng điểm cộng/trừ của lead |
| `lead_activities` | Hành vi của lead (mở email, click link, điền form…) |

### Quyết định thiết kế

#### Tách `campaign_channels` khỏi `campaigns`

Một chiến dịch thường chạy trên nhiều kênh cùng lúc (gửi email + chạy Facebook Ads + SMS). Nếu gom vào `campaigns`, sẽ cần nhiều cột nullable (`email_config`, `sms_config`, `facebook_config`...). Tách ra `campaign_channels` cho phép mỗi kênh có `configuration JSONB` riêng và `budget` riêng, dễ thêm kênh mới mà không sửa schema `campaigns`.

#### Lead Scoring: bảng `lead_scores` append-only

Điểm của lead không lưu trực tiếp vào `leads.score` từ đầu, mà tích lũy qua các sự kiện:

| Hành vi | Điểm |
|---------|------|
| EmailOpened | +5 |
| LinkClicked | +10 |
| FormSubmitted | +20 |
| VisitPricing | +15 |

Mỗi sự kiện tạo 1 row trong `lead_scores`. `leads.score = SUM(lead_scores.points)`. Cách này cho phép:
- **Truy vết**: "Tại sao lead này đạt 80 điểm?" → query `lead_scores`.
- **Điều chỉnh formula**: Thay đổi trọng số không cần migrate lại dữ liệu cũ.
- **BR-M01**: Auto-qualify khi `score >= 80` — chỉ cần 1 UPDATE trigger hoặc event handler.

#### `lead_activities` vs `lead_scores`

- `lead_activities`: **raw event** — "lúc 9h, lead click vào link pricing page".
- `lead_scores`: **scored impact** — "click đó được +10 điểm theo rule hiện tại".

Tách 2 bảng vì raw event và scoring rule là 2 concern khác nhau. Khi thay đổi scoring rule, có thể re-score từ raw events mà không mất dữ liệu gốc.

#### Soft reference `converted_customer_id`

Khi lead được convert, `converted_customer_id` được điền nhưng **không có FK** đến `customer.customers`. Lý do: lead tạo trước, customer tạo sau thông qua domain event. Nếu tạo FK thì schema `marketing` phụ thuộc schema `customer` — gây circular dependency khi migration.

---

## 4. Schema `customer` — Customer 360°

### Mục tiêu nghiệp vụ

Là **trung tâm của toàn hệ thống CRM**. Lưu trữ toàn bộ thông tin khách hàng từ khi mới convert từ lead đến khi trở thành Loyal Customer, bao gồm contact, phân khúc, timeline toàn lịch sử, và ghi chú nội bộ.

### Các bảng

| Bảng | Vai trò |
|------|---------|
| `customers` | Entity trung tâm — mọi module đều join vào đây |
| `contacts` | Người liên hệ cụ thể trong một công ty |
| `customer_segments` | Định nghĩa phân khúc (criteria JSON) |
| `customer_segment_members` | Junction N:M — customer thuộc segment nào |
| `customer_timeline` | Audit trail toàn lịch sử tương tác cross-module |
| `customer_notes` | Ghi chú nội bộ của team |

### Quyết định thiết kế

#### `customers` hỗ trợ cả cá nhân lẫn doanh nghiệp

Cột `type = 'Individual' | 'Company'` trên cùng 1 bảng thay vì tách 2 bảng. Lý do: phần lớn thuộc tính (email, phone, address, owner...) là chung nhau. Chỉ có `tax_code`, `industry`, `company_size` là dành cho Company — 3 cột nullable này không đáng để tách bảng.

#### Address — 10 cột phẳng (Flattened Value Object)

Customer có 2 địa chỉ (Billing + Shipping), mỗi cái 5 trường (`street`, `city`, `state`, `country`, `zip`). Lưu thẳng 10 cột trên `customers` thay vì JSONB hoặc bảng riêng vì:

| Tiêu chí | Flattened columns ✅ | JSONB |
|----------|---------------------|-------|
| EF Core Owned Type mapping | Tự nhiên, zero config | Cần custom converter |
| Query & filter | `WHERE billing_city = 'HCM'` — dùng B-tree index | `WHERE billing_address->>'city' = 'HCM'` — cần GIN index riêng |
| Validation | NOT NULL / CHECK constraint trên từng cột | Phải validate ở application |

Tách bảng riêng cũng không hợp lý vì quan hệ là 1:1 cố định (2 địa chỉ) → chỉ thêm JOIN không có lợi ích normalization.

#### Health Score — Lưu sẵn, không tính on-the-fly

```
HealthScore = PurchaseFrequency(25%) + TicketMetric(20%) + NPS(20%)
            + LastInteractionTime(20%) + PaymentHistory(15%)
```

`health_score` được lưu sẵn trên `customers` vì:
1. **Dashboard performance**: Trang danh sách customer cần filter/sort theo score — nếu compute on-the-fly thì N+1 subquery cho hàng nghìn row.
2. **Segment filtering**: `WHERE health_score > 80` — chỉ cần B-tree index scan.
3. **CRON churn detection** (BR-C07): `WHERE health_score < 30 AND status = 'Active'` chạy mỗi ngày.

Score được tính lại theo 2 cơ chế: event-driven (khi deal won, ticket resolved, survey responded) và scheduled (CRON mỗi đêm để catch-up).

#### `customer_timeline` — Cross-module audit trail

Mọi sự kiện quan trọng liên quan đến customer từ **tất cả module** đều được ghi vào đây:

| event_source | event_type ví dụ |
|---|---|
| Marketing | `LeadConverted` |
| Sales | `DealCreated`, `DealWon`, `QuotationSent` |
| Support | `TicketOpened`, `TicketResolved`, `SurveySent` |
| Activities | `MeetingHeld`, `CallLogged`, `NoteAdded` |

Cột `metadata JSONB` lưu context (`dealId`, `amount`, `ticketId`...). Đây là nguồn dữ liệu cho trang **Customer 360° View** — không cần JOIN 10 bảng, chỉ cần query 1 bảng timeline.

#### `customer_segments` — Criteria-based segmentation

`criteria JSONB` lưu điều kiện phân khúc, ví dụ:

```json
{"revenue_gt": 100000, "industry": "Tech", "lifecycle_stage": "LoyalCustomer"}
```

Khi `auto_assign = true`, background job định kỳ evaluate criteria và cập nhật `customer_segment_members`. Giúp marketing tạo chiến dịch nhắm vào segment cụ thể mà không cần viết query thủ công mỗi lần.

---

## 5. Schema `sales` — Pipeline & Quản lý Deal

### Mục tiêu nghiệp vụ

Quản lý toàn bộ chu trình bán hàng: từ deal mở đến Won/Lost, theo dõi tiến trình qua từng stage của pipeline, quản lý sản phẩm, và tạo báo giá chính thức.

### Các bảng

| Bảng | Vai trò |
|------|---------|
| `pipelines` | Định nghĩa pipeline (có thể có nhiều pipeline cho từng loại deal) |
| `pipeline_stages` | Các stage trong pipeline (Prospecting → Negotiation → Won) |
| `products` | Catalog sản phẩm/dịch vụ |
| `deals` | Deal cụ thể của một customer |
| `deal_products` | Line items sản phẩm trong deal (snapshot giá) |
| `deal_stage_history` | Lịch sử chuyển stage — audit trail + analytics |
| `quotations` | Báo giá chính thức gửi cho khách |
| `quotation_items` | Line items của báo giá |

### Quyết định thiết kế

#### Pipeline linh hoạt — không hardcode stage

`pipeline_stages` là bảng cấu hình, không phải enum trong code. Admin có thể tạo pipeline riêng cho từng loại deal (Enterprise pipeline thêm stage "Legal Review", SMB pipeline đơn giản hơn). Cột `display_order` xác định thứ tự, `probability` tự động cập nhật vào `deals.probability` khi deal chuyển stage.

`is_won_stage` và `is_lost_stage` là flag thay vì hardcode tên "Won"/"Lost" — cho phép tên stage tuỳ chỉnh theo ngôn ngữ/nghiệp vụ của từng công ty.

#### `deal_products` — Snapshot giá tại thời điểm thêm

Cột `product_name varchar(200)` lưu lại tên sản phẩm **tại thời điểm được thêm vào deal**, không join lại `products.name`. Lý do: sản phẩm có thể đổi tên hoặc bị deactivate sau này, nhưng deal cũ phải giữ nguyên dữ liệu lịch sử. `unit_price` cũng là snapshot — không phụ thuộc vào `products.base_price` hiện tại.

#### `deal_stage_history` — Audit trail chuyên biệt

Mỗi lần deal chuyển stage, 1 row được thêm với `duration_seconds` = thời gian deal ở stage trước đó. Mục đích:
- **Funnel analytics**: "Average time in Negotiation stage".
- **Bottleneck detection**: Stage nào deal bị stuck lâu nhất.
- **BR-S05**: Bắt buộc ghi log mọi stage change.

Dùng bảng chuyên biệt (không phải generic audit log) vì cần typed columns (`from_stage_id UUID`, `duration_seconds BIGINT`) để aggregate hiệu quả:

```sql
-- Thời gian trung bình ở stage "Đàm phán"
SELECT AVG(duration_seconds) FROM sales.deal_stage_history
WHERE to_stage_id = 'negotiation-stage-uuid';
```

#### `quotations` tách khỏi `deals`

Một deal có thể có nhiều quotation (bản draft, khách chê giá, tạo lại bản mới). Tách bảng cho phép track versioning. `quotation_number` auto-generate (`QUO-20260001`) để tham chiếu trong email/hợp đồng. `quotation_items` tách riêng (thay vì JSONB) để query "sản phẩm nào được báo giá nhiều nhất".

---

## 6. Schema `activities` — Hoạt động & Cộng tác

### Mục tiêu nghiệp vụ

Module **cross-cutting** phục vụ toàn hệ thống: ghi nhận mọi hoạt động tương tác với khách hàng (Call, Email, Meeting, Task, Note), quản lý thông báo real-time qua SignalR, và cung cấp nền tảng cộng tác (comments, attachments) cho tất cả module khác.

### Các bảng

| Bảng | Vai trò |
|------|---------|
| `activities` | Base record cho mọi loại activity (có lifecycle) |
| `tasks` | Subtype 1:1 — type=Task, có assignee và deadline |
| `task_assignment_history` | Audit trail mỗi lần reassign task |
| `meetings` | Subtype 1:1 — type=Meeting, có start/end time, location |
| `meeting_attendees` | Junction N:M — người tham dự meeting + RSVP |
| `call_logs` | Subtype 1:1 — type=Call, có direction, duration, outcome |
| `email_logs` | Subtype 1:1 — type=Email, có tracking open/click |
| `comments` | Threaded comments polymorphic — gắn lên bất kỳ entity nào |
| `notifications` | Hộp thư thông báo real-time (inbox) |
| `notification_preferences` | Cài đặt snooze/mute per user per event type |
| `attachments` | File đính kèm polymorphic cho toàn hệ thống |

### Quyết định thiết kế

#### Activity Subtype Pattern (1:1 Extension Tables)

Activity có 5 loại, mỗi loại có thuộc tính riêng. So sánh 3 phương án:

| Phương án | Ưu điểm | Nhược điểm |
|-----------|---------|------------|
| **Single fat table** | Query đơn giản | ~30 cột nullable, vi phạm 3NF |
| **Full table inheritance** (mỗi type = bảng riêng hoàn toàn) | Type-safe | Không query chung được, mất "All Activities" list |
| **1:1 subtype extension** ✅ | Query chung + JOIN chi tiết khi cần | Cần JOIN khi lấy full detail |

Cấu trúc được chọn:

```
activities (base: subject, status, priority, due_date, owner_id)
    ├── tasks         (assigned_to, deadline, is_overdue)
    ├── meetings      (start_time, end_time, location, online_link)
    │     └── meeting_attendees (junction)
    ├── call_logs     (direction, duration, outcome, recording_url)
    └── email_logs    (sender, recipient, opened_at, clicked_at)
```

- "All activities của tôi hôm nay" → `SELECT FROM activities WHERE owner_id = ?` không cần UNION.
- Mỗi subtype tự có constraint riêng (`deadline NOT NULL` ở tasks, `end_time > start_time` ở meetings).
- EF Core 8 hỗ trợ Table-per-Type (TPT) strategy tự nhiên cho pattern này.

#### `comments` — KHÔNG phải subtype của `activities`

`comments` được đặt trong schema `activities` nhưng **không phải** là một loại activity. Sự khác biệt:

| | `activities` (table) | `comments` |
|--|---|---|
| Có lifecycle | ✅ Planned → Completed | ❌ Chỉ create/archive |
| Có deadline, priority | ✅ | ❌ |
| Mục đích | Công việc cần track tiến độ | Annotation cộng tác, thảo luận |
| Gắn lên entity nào | 1 entity cụ thể | Bất kỳ entity nào (polymorphic) |

`comments` dùng pattern `(entity_type, entity_id)` để gắn lên bất kỳ entity nào mà không cần tạo 5 bảng riêng. Cột `parent_comment_id` tự tham chiếu → hỗ trợ thread reply có độ sâu tuỳ ý.

#### `notifications` vs `notification_preferences`

Hai bảng tách biệt vì vòng đời khác nhau:

| | `notifications` | `notification_preferences` |
|--|---|---|
| Là gì | Inbox — dữ liệu runtime | Settings của user |
| Số lượng rows | Rất nhiều (mỗi sự kiện tạo N rows) | Ít (mỗi user × loại × kênh) |
| Tồn tại bao lâu | Archive sau 90 ngày | Vĩnh viễn |

Khi xử lý sự kiện, system check preferences trước (`is_enabled`, `snoozed_until`) rồi mới quyết định tạo notification qua kênh nào (InApp / Email).

#### Notification Dedup bằng `event_id`

Khi event handler (MediatR) fail và retry, notification có thể bị INSERT 2 lần:

```
TaskAssignedEvent → handler → INSERT notification → SignalR push
                              ↑ SignalR fail → retry → INSERT AGAIN (duplicate!)
```

Giải pháp: mỗi notification mang `event_id = ID của domain event gốc` + unique partial index:

```sql
CREATE UNIQUE INDEX ix_notifications_event_dedup
    ON activities.notifications(event_id)
    WHERE event_id IS NOT NULL;
```

INSERT lần 2 trùng `event_id` → unique violation → handler catch và skip. Notification thủ công có `event_id = NULL` → partial index bỏ qua, không bị ảnh hưởng.

#### Indices quan trọng

| Index | Pattern query | Mục đích |
|-------|--------------|----------|
| `(user_id, is_read, created_at DESC)` | `WHERE user_id = ? AND is_read = FALSE` | Tải unread notifications |
| `(entity_type, entity_id)` on comments | `WHERE entity_type = 'Deal' AND entity_id = ?` | Tải thread comments của 1 entity |
| `due_date WHERE status IN ('Planned','InProgress')` | CRON reminder | Chỉ scan activity chưa hoàn thành |
| `deadline WHERE is_overdue = FALSE` | CRON overdue check | Chỉ scan task chưa quá hạn |

---

## 7. Schema `support` — Dịch vụ Khách hàng & Customer Success

### Mục tiêu nghiệp vụ

Tiếp nhận và xử lý yêu cầu hỗ trợ theo SLA, phát hiện cơ hội upsell/cross-sell từ khách hàng trung thành, đo lường sự hài lòng qua NPS/CSAT, và cung cấp self-service qua Knowledge Base.

### Các bảng

| Bảng | Vai trò |
|------|---------|
| `slas` | Cấu hình SLA theo priority (thời hạn response/resolve) |
| `tickets` | Ticket hỗ trợ với SLA checkpoint timestamps |
| `ticket_messages` | Cuộc trò chuyện trong ticket (Agent ↔ Customer) |
| `upsell_opportunities` | Cơ hội upsell/cross-sell/renewal |
| `customer_surveys` | Khảo sát NPS và CSAT |
| `knowledge_base_articles` | Bài viết tự phục vụ |

### Quyết định thiết kế

#### SLA — Config table + Pre-computed deadlines

`slas` là bảng cấu hình với 4 tiers:

| Priority | First Response | Resolution |
|----------|---------------|------------|
| Critical | 1 giờ | 4 giờ |
| High | 4 giờ | 8 giờ |
| Medium | 8 giờ | 24 giờ |
| Low | 24 giờ | 72 giờ |

Khi ticket được tạo, hệ thống tính ngay `sla_response_deadline` và `sla_resolve_deadline` rồi lưu thẳng vào `tickets`. Tại sao không tính on-the-fly?

1. **CRON job đơn giản**: `WHERE sla_response_deadline < NOW() AND first_response_at IS NULL` — dùng partial index, không cần JOIN.
2. **SLA snapshot**: Nếu admin sửa SLA config sau này, các ticket cũ giữ nguyên deadline gốc (đúng nghiệp vụ).
3. **Partial index tối ưu**: `WHERE status IN ('New','Open') AND first_response_at IS NULL` — index cực nhỏ, scan cực nhanh.

#### `ticket_messages` — Hỗ trợ internal note

Cột `is_internal = true` biến message thành **internal note** — hiển thị cho agent nhưng ẩn với customer (tương tự Zendesk). `sender_type = 'Agent' | 'Customer'` và `sender_name` hỗ trợ cả customer không có tài khoản hệ thống (gửi qua email portal).

#### `upsell_opportunities` — Bridge giữa Support và Sales

Được tạo tự động khi `health_score > 80` (BR-CS05). Lifecycle:

```
Identified → Proposed → Accepted → Converted
                      ↘ Rejected
```

Khi Accepted, specialist tạo Deal mới trong Sales và điền `converted_deal_id` (soft ref — không có FK vì cross-schema boundary). Bảng này đóng vai trò bridge giữa Support và Sales, đảm bảo cơ hội upsell không bị bỏ qua.

#### `customer_surveys` — NPS và CSAT dùng chung bảng

2 loại survey dùng chung 1 bảng vì cấu trúc gần giống nhau:
- **NPS** (Net Promoter Score): 0–10, gửi 24h sau khi ticket Resolved.
- **CSAT** (Customer Satisfaction): 1–5, gửi sau khi ticket Closed.

Kết quả survey tác động đến tính lại `health_score` của customer (20% trọng số NPS trong formula BR-C02).

#### `knowledge_base_articles` — Fuzzy search với GIN trigram

Cột `title` có GIN trigram index (`pg_trgm`) với partial condition `WHERE is_published = TRUE`:
- Index nhỏ (chỉ bài đã publish).
- Hỗ trợ `ILIKE '%keyword%'` và similarity match — tìm "ngung" ra "ngừng dịch vụ".
- Tự động gợi ý bài liên quan khi customer tạo ticket mới, giảm ticket volume.

---

## 8. Tổng kết

### Luồng dữ liệu xuyên module

```
[marketing] Lead được tạo (web form / campaign)
    ↓ score >= 80 → LeadQualifiedEvent
[marketing → customer] Convert Lead → tạo Customer
    ↓ DealCreatedEvent → ghi vào customer_timeline
[sales] Deal được tạo, đi qua pipeline stages
    ↓ DealWonEvent → update total_revenue, recalc health_score
[customer] health_score tăng → lifecycle_stage = LoyalCustomer
    ↓ HighHealthScoreEvent → tạo upsell_opportunity
[support] Upsell → Accepted → tạo Deal mới trong Sales
[activities] Toàn bộ quá trình: activities, tasks, meetings, emails, comments
             được ghi nhận và thông báo real-time qua notifications (SignalR)
```

### So sánh với database cũ

| Tiêu chí | Database cũ | Database v2 |
|-----------|------------|-------------|
| Tổng số bảng | 16 | **43** |
| CHECK constraints | 0 | **30+** |
| Partial indexes | 0 | **6** |
| Trigram search | Không | **Có** (customer name, KB title) |
| Seed data | Không | Roles + Pipeline stages + SLAs |
| Polymorphic support | Cơ bản | **Đầy đủ** (comments, attachments, notifications) |
| SLA tracking | Không | **Pre-computed deadlines + partial index** |
| Notification dedup | Không | **event_id idempotency** |
| Audit trail | Không | **deal_stage_history + task_assignment_history** |
| Lead scoring | 1 cột số | **Append-only log + raw events** |

Database v2 được thiết kế để phản ánh đúng nghiệp vụ, hỗ trợ real-time, mở rộng được khi thêm module mới, và production-grade với constraints + indexes đầy đủ.

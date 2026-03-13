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


## Giải thích chi tiết các trường (Fields) trong từng bảng

### Module / Schema: `Activities`

#### Bảng: `identity.users`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `activities.activities`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `type` | `varchar(20)` | Có | `-` | Phân loại dữ liệu (Enum/String). |
| `subject` | `varchar(300)` | Có | `-` | Tiêu đề chính của loại hoạt động (Task, Email, Call...). |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `status` | `varchar(20)` | Có | `'Planned'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `priority` | `varchar(10)` | Có | `'Medium'` | Mức độ ưu tiên (Low, Medium, High). |
| `due_date` | `timestamptz` | Không | `-` | Hạn chót dự kiến (bao gồm giờ). |
| `completed_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động completed. |
| `related_entity_type` | `varchar(50)` | Không | `-` | Customer | Deal | Lead | Ticket — polymorphic discriminator |
| `related_entity_id` | `uuid` | Không | `-` | polymorphic FK (no DB constraint) |
| `owner_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng owner. |
| `is_archived` | `boolean` | Có | `false` | Cờ đánh dấu lưu trữ (ẩn đi nhưng không xóa). |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

#### Bảng: `activities.tasks`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `activity_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng activity. |
| `assigned_to` | `uuid` | Có | `-` | User ID của người được phân công phụ trách. |
| `assigned_by` | `uuid` | Có | `-` | User ID của người đã thực hiện thao tác phân công. |
| `deadline` | `timestamptz` | Có | `-` | Thời hạn hoàn thành tối đa. |
| `priority` | `varchar(10)` | Có | `'Medium'` | Mức độ ưu tiên (Low, Medium, High). |
| `is_overdue` | `boolean` | Có | `false` | Cờ đánh dấu nếu hoạt động đã bị quá hạn so với deadline. |

#### Bảng: `activities.task_assignment_history`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `task_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng task. |
| `old_assignee` | `uuid` | Không | `-` | NULL = initial assignment |
| `new_assignee` | `uuid` | Có | `-` | Lưu trữ dữ liệu thuộc tính new_assignee. |
| `changed_by` | `uuid` | Có | `-` | Lưu trữ dữ liệu thuộc tính changed_by. |
| `reason` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính reason. |
| `changed_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động changed. |

#### Bảng: `activities.meetings`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `activity_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng activity. |
| `location` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính location. |
| `online_link` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính online_link. |
| `start_time` | `timestamptz` | Có | `-` | Lưu trữ dữ liệu thuộc tính start_time. |
| `end_time` | `timestamptz` | Có | `-` | must be > start_time |
| `reminder_before` | `int` | Không | `-` | minutes before start_time; NULL = no reminder |

#### Bảng: `activities.meeting_attendees`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `meeting_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng meeting. |
| `user_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng user. |
| `rsvp` | `varchar(20)` | Không | `'Pending'` | Lưu trữ dữ liệu thuộc tính rsvp. |

#### Bảng: `activities.call_logs`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `activity_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng activity. |
| `direction` | `varchar(10)` | Có | `-` | Inbound | Outbound |
| `duration` | `int` | Có | `0` | seconds |
| `outcome` | `varchar(20)` | Không | `-` | Answered | NoAnswer | Voicemail | Busy |
| `recording_url` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính recording_url. |

#### Bảng: `activities.email_logs`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `activity_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng activity. |
| `sender` | `varchar(255)` | Có | `-` | Lưu trữ dữ liệu thuộc tính sender. |
| `recipient` | `varchar(255)` | Có | `-` | Lưu trữ dữ liệu thuộc tính recipient. |
| `cc` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính cc. |
| `subject` | `varchar(300)` | Có | `-` | Tiêu đề chính của loại hoạt động (Task, Email, Call...). |
| `body` | `text` | Không | `-` | Lưu trữ dữ liệu thuộc tính body. |
| `sent_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động sent. |
| `opened_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động opened. |
| `clicked_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động clicked. |

#### Bảng: `activities.comments`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `entity_type` | `varchar(50)` | Có | `-` | Lưu trữ dữ liệu thuộc tính entity_type. |
| `entity_id` | `uuid` | Có | `-` | polymorphic FK (no DB constraint) |
| `content` | `text` | Có | `-` | Nội dung chi tiết (Text, HTML). |
| `created_by` | `uuid` | Có | `-` | Khóa ngoại liên kết tới User thực hiện hành động tạo. |
| `parent_comment_id` | `uuid` | Không | `-` | self-ref for thread nesting; NULL = root |
| `is_archived` | `boolean` | Có | `false` | Cờ đánh dấu lưu trữ (ẩn đi nhưng không xóa). |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `activities.notifications`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `user_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng user. |
| `type` | `varchar(30)` | Có | `-` | Phân loại dữ liệu (Enum/String). |
| `title` | `varchar(200)` | Có | `-` | Lưu trữ dữ liệu thuộc tính title. |
| `message` | `text` | Không | `-` | Lưu trữ dữ liệu thuộc tính message. |
| `is_read` | `boolean` | Có | `false` | Cờ đánh dấu tài liệu/thông báo đã được đọc hay chưa. |
| `read_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động read. |
| `action_url` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính action_url. |
| `related_entity_type` | `varchar(50)` | Không | `-` | Lưu trữ dữ liệu thuộc tính related_entity_type. |
| `related_entity_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng related_entity. |
| `event_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng event. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `activities.notification_preferences`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `user_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng user. |
| `event_type` | `varchar(30)` | Có | `-` | matches notifications.type values |
| `channel` | `varchar(20)` | Có | `'InApp'` | Lưu trữ dữ liệu thuộc tính channel. |
| `is_enabled` | `boolean` | Có | `true` | Lưu trữ dữ liệu thuộc tính is_enabled. |
| `snoozed_until` | `timestamptz` | Không | `-` | NULL = not snoozed |

#### Bảng: `activities.attachments`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `entity_type` | `varchar(50)` | Có | `-` | Lưu trữ dữ liệu thuộc tính entity_type. |
| `entity_id` | `uuid` | Có | `-` | polymorphic FK (no DB constraint) |
| `file_name` | `varchar(255)` | Có | `-` | Lưu trữ dữ liệu thuộc tính file_name. |
| `file_url` | `varchar(500)` | Có | `-` | Lưu trữ dữ liệu thuộc tính file_url. |
| `file_size` | `int` | Có | `-` | bytes; max 10 MB enforced in application |
| `content_type` | `varchar(100)` | Có | `-` | MIME type e.g. application/pdf, image/png |
| `uploaded_by` | `uuid` | Có | `-` | Lưu trữ dữ liệu thuộc tính uploaded_by. |
| `uploaded_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động uploaded. |

### Module / Schema: `Customer`

#### Bảng: `identity.users`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `customer.customers`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `type` | `varchar(20)` | Có | `'Individual'` | Phân loại dữ liệu (Enum/String). |
| `name` | `varchar(300)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `email` | `varchar(255)` | Không | `-` | Địa chỉ email liên hệ. |
| `phone` | `varchar(50)` | Không | `-` | Lưu trữ dữ liệu thuộc tính phone. |
| `website` | `varchar(500)` | Không | `-` | Trang web trực tuyến (Website URL). |
| `industry` | `varchar(100)` | Không | `-` | Lĩnh vực / Ngành nghề kinh doanh của đối tác. |
| `company_size` | `varchar(30)` | Không | `-` | SMB | MidMarket | Enterprise |
| `tax_code` | `varchar(50)` | Không | `-` | Mã số thuế doanh nghiệp. |
| `billing_street` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính billing_street. |
| `billing_city` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính billing_city. |
| `billing_state` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính billing_state. |
| `billing_country` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính billing_country. |
| `billing_zip` | `varchar(20)` | Không | `-` | Lưu trữ dữ liệu thuộc tính billing_zip. |
| `shipping_street` | `varchar(500)` | Không | `-` | Lưu trữ dữ liệu thuộc tính shipping_street. |
| `shipping_city` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính shipping_city. |
| `shipping_state` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính shipping_state. |
| `shipping_country` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính shipping_country. |
| `shipping_zip` | `varchar(20)` | Không | `-` | Lưu trữ dữ liệu thuộc tính shipping_zip. |
| `lifecycle_stage` | `varchar(30)` | Có | `'Lead'` | Lưu trữ dữ liệu thuộc tính lifecycle_stage. |
| `health_score` | `int` | Có | `50` | Lưu trữ dữ liệu thuộc tính health_score. |
| `status` | `varchar(20)` | Có | `'Active'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `total_revenue` | `decimal(18,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính total_revenue. |
| `last_interaction_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động last_interaction. |
| `account_owner_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng account_owner. |
| `created_from_lead_id` | `uuid` | Không | `-` | soft ref → marketing.leads (no FK — cross-schema boundary) |
| `tags` | `text[]` | Không | `-` | Lưu trữ dữ liệu thuộc tính tags. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

#### Bảng: `customer.contacts`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `first_name` | `varchar(100)` | Không | `-` | Tên khách hàng/người dùng. |
| `last_name` | `varchar(100)` | Không | `-` | Họ khách hàng/người dùng. |
| `email` | `varchar(255)` | Không | `-` | Địa chỉ email liên hệ. |
| `phone` | `varchar(50)` | Không | `-` | Lưu trữ dữ liệu thuộc tính phone. |
| `job_title` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính job_title. |
| `department` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính department. |
| `is_primary` | `boolean` | Có | `false` | Lưu trữ dữ liệu thuộc tính is_primary. |
| `is_billing_contact` | `boolean` | Có | `false` | Lưu trữ dữ liệu thuộc tính is_billing_contact. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `customer.customer_segments`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `name` | `varchar(200)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `criteria` | `jsonb` | Có | `-` | Lưu trữ dữ liệu thuộc tính criteria. |

#### Bảng: `customer.customer_segment_members`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `segment_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng segment. |
| `assigned_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động assigned. |

#### Bảng: `customer.customer_timeline`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `event_type` | `varchar(50)` | Có | `-` | Lưu trữ dữ liệu thuộc tính event_type. |
| `event_source` | `varchar(50)` | Có | `-` | Lưu trữ dữ liệu thuộc tính event_source. |
| `title` | `varchar(300)` | Có | `-` | Lưu trữ dữ liệu thuộc tính title. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `metadata` | `jsonb` | Không | `-` | Lưu trữ dữ liệu thuộc tính metadata. |

#### Bảng: `customer.customer_notes`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `content` | `text` | Có | `-` | Nội dung chi tiết (Text, HTML). |
| `created_by` | `uuid` | Có | `-` | Khóa ngoại liên kết tới User thực hiện hành động tạo. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

### Module / Schema: `Identity`

#### Bảng: `identity.users`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `email` | `varchar(255)` | Có | `-` | Địa chỉ email liên hệ. |
| `password_hash` | `varchar(500)` | Có | `-` | Mật khẩu đã được mã hóa (băm) an toàn bằng thuật toán. |
| `full_name` | `varchar(200)` | Có | `-` | Họ và tên đầy đủ. |
| `phone_number` | `varchar(50)` | Không | `-` | Số điện thoại liên lạc. |
| `avatar_url` | `varchar(500)` | Không | `-` | Đường dẫn HTTP (URL) chứa ảnh đại diện. |
| `is_active` | `boolean` | Có | `true` | Trạng thái kích hoạt (hoạt động/vô hiệu hóa). |
| `last_login_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động last_login. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

#### Bảng: `identity.roles`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `code` | `varchar(50)` | Có | `-` | Mã định danh (mã duy nhất do người dùng/hệ thống định nghĩa). |
| `name` | `varchar(100)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |

#### Bảng: `identity.user_roles`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `user_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng user. |
| `role_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng role. |
| `assigned_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động assigned. |

#### Bảng: `identity.permissions`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `code` | `varchar(100)` | Có | `-` | Mã định danh (mã duy nhất do người dùng/hệ thống định nghĩa). |
| `module` | `varchar(50)` | Có | `-` | Tên module hệ thống mà dữ liệu này trực thuộc. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |

#### Bảng: `identity.role_permissions`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `role_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng role. |
| `permission_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng permission. |

#### Bảng: `identity.refresh_tokens`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `user_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng user. |
| `token` | `varchar(500)` | Có | `-` | Lưu trữ dữ liệu thuộc tính token. |
| `expires_at` | `timestamptz` | Có | `-` | Thời gian thực hiện hành động expires. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `revoked_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động revoked. |

### Module / Schema: `Marketing`

#### Bảng: `identity.users`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `marketing.campaigns`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `name` | `varchar(200)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `type` | `varchar(50)` | Có | `-` | Phân loại dữ liệu (Enum/String). |
| `status` | `varchar(50)` | Có | `'Draft'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `budget` | `decimal(18,2)` | Không | `-` | Lưu trữ dữ liệu thuộc tính budget. |
| `actual_cost` | `decimal(18,2)` | Không | `0` | Lưu trữ dữ liệu thuộc tính actual_cost. |
| `start_date` | `timestamptz` | Không | `-` | Lưu trữ dữ liệu thuộc tính start_date. |
| `end_date` | `timestamptz` | Không | `-` | Lưu trữ dữ liệu thuộc tính end_date. |
| `target_audience` | `jsonb` | Không | `-` | filter criteria JSON |
| `tags` | `text[]` | Không | `-` | Lưu trữ dữ liệu thuộc tính tags. |
| `created_by` | `uuid` | Có | `-` | Khóa ngoại liên kết tới User thực hiện hành động tạo. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

#### Bảng: `marketing.campaign_channels`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `campaign_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng campaign. |
| `channel_type` | `varchar(50)` | Có | `-` | Lưu trữ dữ liệu thuộc tính channel_type. |
| `configuration` | `jsonb` | Không | `-` | API keys, template refs, audience config |
| `budget` | `decimal(18,2)` | Không | `-` | Lưu trữ dữ liệu thuộc tính budget. |

#### Bảng: `marketing.web_forms`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `name` | `varchar(200)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `fields` | `jsonb` | Có | `-` | form field definitions array |
| `campaign_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng campaign. |
| `embed_code` | `text` | Không | `-` | Lưu trữ dữ liệu thuộc tính embed_code. |
| `is_active` | `boolean` | Có | `true` | Trạng thái kích hoạt (hoạt động/vô hiệu hóa). |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `marketing.leads`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `first_name` | `varchar(100)` | Không | `-` | Tên khách hàng/người dùng. |
| `last_name` | `varchar(100)` | Không | `-` | Họ khách hàng/người dùng. |
| `email` | `varchar(255)` | Không | `-` | Địa chỉ email liên hệ. |
| `phone` | `varchar(50)` | Không | `-` | Lưu trữ dữ liệu thuộc tính phone. |
| `company` | `varchar(200)` | Không | `-` | Lưu trữ dữ liệu thuộc tính company. |
| `job_title` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính job_title. |
| `source` | `varchar(50)` | Có | `'Web'` | Nguồn phân phối/Nơi tạo ra dữ liệu (VD: Web, Mobile, Referral). |
| `status` | `varchar(50)` | Có | `'New'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `score` | `int` | Có | `0` | Điểm số được hệ thống tự động/đánh giá (Scoring). |
| `assigned_to` | `uuid` | Không | `-` | User ID của người được phân công phụ trách. |
| `campaign_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng campaign. |
| `web_form_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng web_form. |
| `converted_customer_id` | `uuid` | Không | `-` | soft ref → customer.customers (no FK — cross-schema boundary) |
| `converted_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động converted. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

#### Bảng: `marketing.lead_scores`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `lead_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng lead. |
| `criteria` | `varchar(200)` | Có | `-` | Lưu trữ dữ liệu thuộc tính criteria. |
| `points` | `int` | Có | `-` | positive or negative |
| `evaluated_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động evaluated. |

#### Bảng: `marketing.lead_activities`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `lead_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng lead. |
| `activity_type` | `varchar(50)` | Có | `-` | Lưu trữ dữ liệu thuộc tính activity_type. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `occurred_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động occurred. |

### Module / Schema: `Sales`

#### Bảng: `identity.users`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `customer.customers`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `customer.contacts`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `sales.pipelines`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `name` | `varchar(200)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `is_default` | `boolean` | Có | `false` | Lưu trữ dữ liệu thuộc tính is_default. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `sales.pipeline_stages`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `pipeline_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng pipeline. |
| `name` | `varchar(100)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `display_order` | `int` | Có | `-` | Lưu trữ dữ liệu thuộc tính display_order. |
| `probability` | `int` | Có | `0` | Lưu trữ dữ liệu thuộc tính probability. |
| `color` | `varchar(7)` | Không | `-` | hex color e.g. #FF5733 |
| `is_won_stage` | `boolean` | Có | `false` | Lưu trữ dữ liệu thuộc tính is_won_stage. |
| `is_lost_stage` | `boolean` | Có | `false` | Lưu trữ dữ liệu thuộc tính is_lost_stage. |

#### Bảng: `sales.products`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `name` | `varchar(200)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `sku` | `varchar(50)` | Không | `-` | Lưu trữ dữ liệu thuộc tính sku. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `base_price` | `decimal(18,2)` | Có | `-` | Lưu trữ dữ liệu thuộc tính base_price. |
| `category` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính category. |
| `is_active` | `boolean` | Có | `true` | Trạng thái kích hoạt (hoạt động/vô hiệu hóa). |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `sales.deals`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `title` | `varchar(300)` | Có | `-` | Lưu trữ dữ liệu thuộc tính title. |
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `contact_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng contact. |
| `pipeline_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng pipeline. |
| `current_stage_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng current_stage. |
| `value` | `decimal(18,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính value. |
| `currency` | `varchar(10)` | Có | `'VND'` | Đơn vị tiền tệ (VD: USD, VND). |
| `probability` | `int` | Có | `0` | Lưu trữ dữ liệu thuộc tính probability. |
| `expected_close_date` | `date` | Không | `-` | Ngày dự kiến có thể chốt giao dịch sales. |
| `actual_close_date` | `date` | Không | `-` | Lưu trữ dữ liệu thuộc tính actual_close_date. |
| `status` | `varchar(10)` | Có | `'Open'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `lost_reason` | `varchar(500)` | Không | `-` | required when status = Lost |
| `owner_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng owner. |
| `source_lead_id` | `uuid` | Không | `-` | soft ref → marketing.leads (no FK) |
| `tags` | `text[]` | Không | `-` | Lưu trữ dữ liệu thuộc tính tags. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

#### Bảng: `sales.deal_products`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `deal_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng deal. |
| `product_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng product. |
| `product_name` | `varchar(200)` | Có | `-` | snapshot — guards against product renames |
| `quantity` | `int` | Có | `1` | Lưu trữ dữ liệu thuộc tính quantity. |
| `unit_price` | `decimal(18,2)` | Có | `-` | Lưu trữ dữ liệu thuộc tính unit_price. |
| `discount` | `decimal(5,2)` | Có | `0` | 0-100 % |
| `total_price` | `decimal(18,2)` | Có | `-` | Lưu trữ dữ liệu thuộc tính total_price. |

#### Bảng: `sales.deal_stage_history`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `deal_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng deal. |
| `from_stage_id` | `uuid` | Không | `-` | NULL on first entry into pipeline |
| `to_stage_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng to_stage. |
| `moved_by` | `uuid` | Có | `-` | Lưu trữ dữ liệu thuộc tính moved_by. |
| `duration_seconds` | `bigint` | Không | `-` | seconds spent in the previous stage |
| `moved_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động moved. |

#### Bảng: `sales.quotations`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `quotation_number` | `varchar(20)` | Có | `-` | Lưu trữ dữ liệu thuộc tính quotation_number. |
| `deal_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng deal. |
| `status` | `varchar(20)` | Có | `'Draft'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `sub_total` | `decimal(18,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính sub_total. |
| `tax_rate` | `decimal(5,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính tax_rate. |
| `tax_amount` | `decimal(18,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính tax_amount. |
| `discount_amount` | `decimal(18,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính discount_amount. |
| `total` | `decimal(18,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính total. |
| `valid_until` | `date` | Không | `-` | Lưu trữ dữ liệu thuộc tính valid_until. |
| `note` | `text` | Không | `-` | Lưu trữ dữ liệu thuộc tính note. |
| `sent_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động sent. |
| `created_by` | `uuid` | Có | `-` | Khóa ngoại liên kết tới User thực hiện hành động tạo. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `sales.quotation_items`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `quotation_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng quotation. |
| `product_id` | `uuid` | Không | `-` | nullable — custom line item |
| `product_name` | `varchar(200)` | Có | `-` | Lưu trữ dữ liệu thuộc tính product_name. |
| `quantity` | `int` | Có | `1` | Lưu trữ dữ liệu thuộc tính quantity. |
| `unit_price` | `decimal(18,2)` | Có | `-` | Lưu trữ dữ liệu thuộc tính unit_price. |
| `discount` | `decimal(5,2)` | Có | `0` | Lưu trữ dữ liệu thuộc tính discount. |
| `total_price` | `decimal(18,2)` | Có | `-` | Lưu trữ dữ liệu thuộc tính total_price. |

### Module / Schema: `Support`

#### Bảng: `identity.users`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `customer.customers`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `customer.contacts`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `sales.products`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `-` | Khóa chính (Primary Key) định danh duy nhất. |

#### Bảng: `support.slas`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `name` | `varchar(200)` | Có | `-` | Tên gọi/Tiêu đề của đối tượng. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `priority` | `varchar(20)` | Có | `-` | Mức độ ưu tiên (Low, Medium, High). |
| `first_response_hours` | `int` | Có | `-` | Lưu trữ dữ liệu thuộc tính first_response_hours. |
| `resolution_hours` | `int` | Có | `-` | Lưu trữ dữ liệu thuộc tính resolution_hours. |
| `business_hours_only` | `boolean` | Có | `true` | Lưu trữ dữ liệu thuộc tính business_hours_only. |
| `escalation_rules` | `jsonb` | Không | `-` | Lưu trữ dữ liệu thuộc tính escalation_rules. |

#### Bảng: `support.tickets`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `ticket_number` | `varchar(20)` | Có | `-` | Lưu trữ dữ liệu thuộc tính ticket_number. |
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `contact_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng contact. |
| `subject` | `varchar(300)` | Có | `-` | Tiêu đề chính của loại hoạt động (Task, Email, Call...). |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `category` | `varchar(30)` | Có | `'Question'` | Lưu trữ dữ liệu thuộc tính category. |
| `priority` | `varchar(20)` | Có | `'Medium'` | Mức độ ưu tiên (Low, Medium, High). |
| `status` | `varchar(20)` | Có | `'New'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `assigned_to` | `uuid` | Không | `-` | User ID của người được phân công phụ trách. |
| `sla_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng sla. |
| `first_response_at` | `timestamptz` | Không | `-` | set on first agent message |
| `resolved_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động resolved. |
| `closed_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động closed. |
| `sla_response_deadline` | `timestamptz` | Không | `-` | = created_at + sla.first_response_hours |
| `sla_resolve_deadline` | `timestamptz` | Không | `-` | = created_at + sla.resolution_hours |
| `satisfaction_rating` | `int` | Không | `-` | 1-5; collected after Closed via CSAT survey |
| `satisfaction_comment` | `varchar(1000)` | Không | `-` | Lưu trữ dữ liệu thuộc tính satisfaction_comment. |
| `tags` | `text[]` | Không | `-` | Lưu trữ dữ liệu thuộc tính tags. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

#### Bảng: `support.ticket_messages`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `ticket_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng ticket. |
| `sender_id` | `uuid` | Không | `-` | NULL for external customer without account |
| `sender_type` | `varchar(20)` | Có | `'Agent'` | Lưu trữ dữ liệu thuộc tính sender_type. |
| `sender_name` | `varchar(100)` | Không | `-` | display name for portal / unauthenticated senders |
| `content` | `text` | Có | `-` | Nội dung chi tiết (Text, HTML). |
| `is_internal` | `boolean` | Có | `false` | Lưu trữ dữ liệu thuộc tính is_internal. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `support.upsell_opportunities`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `type` | `varchar(20)` | Có | `'Upsell'` | Phân loại dữ liệu (Enum/String). |
| `title` | `varchar(300)` | Có | `-` | Lưu trữ dữ liệu thuộc tính title. |
| `description` | `text` | Không | `-` | Mô tả chi tiết/Nội dung văn bản dài. |
| `product_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng product. |
| `estimated_value` | `decimal(18,2)` | Không | `-` | Lưu trữ dữ liệu thuộc tính estimated_value. |
| `status` | `varchar(20)` | Có | `'Identified'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `identified_by` | `uuid` | Có | `-` | Lưu trữ dữ liệu thuộc tính identified_by. |
| `assigned_to` | `uuid` | Không | `-` | User ID của người được phân công phụ trách. |
| `converted_deal_id` | `uuid` | Không | `-` | soft ref → sales.deals (no FK); set when Accepted → new Deal created |
| `proposed_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động proposed. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |

#### Bảng: `support.customer_surveys`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `customer_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng customer. |
| `contact_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng contact. |
| `type` | `varchar(10)` | Có | `-` | NPS | CSAT |
| `score` | `int` | Không | `-` | NPS: 0-10 (Detractor<7, Passive 7-8, Promoter 9-10). CSAT: 1-5 |
| `feedback` | `text` | Không | `-` | Lưu trữ dữ liệu thuộc tính feedback. |
| `ticket_id` | `uuid` | Không | `-` | Khóa ngoại liên kết tới bảng ticket. |
| `status` | `varchar(20)` | Có | `'Sent'` | Trạng thái hiện tại của quy trình (vd: Active, Completed, Pending...). |
| `sent_at` | `timestamptz` | Có | `now()` | Thời gian thực hiện hành động sent. |
| `responded_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động responded. |
| `expired_at` | `timestamptz` | Không | `-` | Thời gian thực hiện hành động expired. |

#### Bảng: `support.knowledge_base_articles`

| Tên trường | Kiểu dữ liệu | Bắt buộc | Default | Ý nghĩa (Giải thích) |
|---|---|---|---|---|
| `id` | `uuid` | Có | `uuid_generate_v4()` | Khóa chính (Primary Key) định danh duy nhất. |
| `title` | `varchar(300)` | Có | `-` | Lưu trữ dữ liệu thuộc tính title. |
| `content` | `text` | Có | `-` | Markdown or HTML |
| `category` | `varchar(100)` | Không | `-` | Lưu trữ dữ liệu thuộc tính category. |
| `tags` | `text[]` | Không | `-` | Lưu trữ dữ liệu thuộc tính tags. |
| `view_count` | `int` | Có | `0` | Lưu trữ dữ liệu thuộc tính view_count. |
| `helpful_count` | `int` | Có | `0` | Lưu trữ dữ liệu thuộc tính helpful_count. |
| `is_published` | `boolean` | Có | `false` | Lưu trữ dữ liệu thuộc tính is_published. |
| `author_id` | `uuid` | Có | `-` | Khóa ngoại liên kết tới bảng author. |
| `created_at` | `timestamptz` | Có | `now()` | Thời điểm bản ghi được tạo hệ thống. |
| `updated_at` | `timestamptz` | Không | `-` | Thời điểm bản ghi được cập nhật lần cuối. |

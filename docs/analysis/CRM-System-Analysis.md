# 📋 CRM SYSTEM - PHÂN TÍCH & THIẾT KẾ HỆ THỐNG

> **Dự án:** Ứng dụng CRM quản lý toàn trình vòng đời khách hàng  
> **Phạm vi:** Marketing → Sales → Customer Success  
> **Bài toán cốt lõi:** Lead → Customer → Loyal Customer  
> **Ngày tạo:** 09/03/2026  
> **Phiên bản:** 1.0

---

## MỤC LỤC

1. [Tổng quan hệ thống](#1-tổng-quan-hệ-thống)
2. [Kiến trúc tổng thể](#2-kiến-trúc-tổng-thể)
3. [Module 1: Marketing & Lead](#3-module-1-marketing--lead-tiếp-thị--khách-tiềm-năng)
4. [Module 2: Sales Pipeline](#4-module-2-sales-pipeline-quy-trình-bán-hàng)
5. [Module 3: Customer Core](#5-module-3-customer-core-dữ-liệu-khách-hàng-trung-tâm)
6. [Module 4: Activities & Collaboration](#6-module-4-activities--collaboration-tương-tác--cộng-tác)
7. [Module 5: Customer Success](#7-module-5-customer-success-chăm-sóc--upsell)
8. [Real-time Architecture](#8-real-time-architecture)
9. [Database Schema](#9-database-schema)
10. [Phân quyền (RBAC)](#10-phân-quyền-rbac)
11. [Luồng sự kiện liên module](#11-luồng-sự-kiện-liên-module)
12. [Gợi ý công nghệ & triển khai](#12-gợi-ý-công-nghệ--triển-khai)

---

## 1. TỔNG QUAN HỆ THỐNG

### 1.1 Mục tiêu

Xây dựng ứng dụng CRM giúp quản lý **toàn trình vòng đời khách hàng**:

```
Tiếp thị (Campaign) ──→ Bán hàng (Sales) ──→ Chăm sóc (Support / Upsell)
```

Giải quyết bài toán chuyển đổi: **Lead → Customer → Loyal Customer**

### 1.2 Actors (Tác nhân hệ thống)

Hệ thống CRM có **9 actors** chính:

| # | Actor | Code | Mô tả | Xác thực |
|---|-------|------|--------|----------|
| 1 | **Guest** | `guest` | Người dùng chưa đăng nhập. Có thể xem landing page, điền WebForm thu thập Lead, xem Knowledge Base công khai | Không cần |
| 2 | **Lead** | `lead` | Khách hàng tiềm năng đã đăng ký qua WebForm/Campaign. Có thể xem trạng thái yêu cầu của mình, cập nhật thông tin liên hệ | Self-service portal |
| 3 | **Customer** | `customer` | Khách hàng đã mua hàng (có Deal Won). Có thể tạo Ticket, xem Ticket history, trả lời Survey (NPS/CSAT), xem Knowledge Base, xem báo giá | Portal login |
| 4 | **Specialist** | `specialist` | Nhân viên chuyên môn (Sales Rep, Marketing Executive). Xử lý leads, deals, activities được gán. Tạo báo giá, log calls/emails | JWT Auth |
| 5 | **Manager** | `manager` | Quản lý cấp trung (Marketing Manager, Sales Manager, Support Manager, CSM). Gán việc, xem dashboard team, quản lý pipeline/campaign/SLA, phê duyệt | JWT Auth |
| 6 | **Staff** | `staff` | Nhân viên nội bộ chung (back-office). Xem thông tin customer, tạo activities, comment, xem reports cơ bản | JWT Auth |
| 7 | **Business Owner** | `business_owner` | Chủ doanh nghiệp / Giám đốc. Xem toàn bộ dashboard real-time, revenue reports, churn rate, sales forecast. Quyền xem mọi dữ liệu nhưng không thao tác trực tiếp | JWT Auth |
| 8 | **Support Agent** | `support_agent` | Nhân viên hỗ trợ khách hàng. Xử lý tickets được gán, reply ticket, resolve/escalate, quản lý Knowledge Base | JWT Auth |
| 9 | **System Admin** | `admin` | Quản trị hệ thống. Toàn quyền: quản lý users, roles, cấu hình SLA, pipeline, system settings | JWT Auth |

**Sơ đồ phân cấp quyền:**

```
                    ┌──────────────┐
                    │ System Admin │  ← Toàn quyền
                    └──────┬───────┘
                           │
              ┌────────────┼────────────┐
              ▼            ▼            ▼
     ┌──────────────┐ ┌─────────┐ ┌──────────────┐
     │Business Owner│ │ Manager │ │Support Agent │
     │ (View-only)  │ │(CRUD+   │ │(Ticket ops)  │
     └──────────────┘ │ Assign) │ └──────────────┘
                      └────┬────┘
                           │
                  ┌────────┼────────┐
                  ▼        ▼        ▼
           ┌────────────┐ ┌─────┐ ┌──────────┐
           │ Specialist │ │Staff│ │ Customer │
           │(Lead/Deal  │ │(RO +│ │(Portal)  │
           │ operations)│ │basic│ └──────────┘
           └────────────┘ └─────┘
                                    ┌──────┐
                           ┌────────┤ Lead │ (Self-service)
                           │        └──────┘
                           ▼
                       ┌───────┐
                       │ Guest │ (Public access)
                       └───────┘
```

### 1.3 Yêu cầu cốt lõi: Real-time (Thời gian thực)

| # | Kịch bản | Hành vi mong đợi |
|---|----------|-------------------|
| 1 | Sếp gán việc cho nhân viên | Nhân viên nhận **thông báo ngay lập tức** |
| 2 | Khách hàng gửi Ticket | Màn hình Support **nảy số ticket mới** ngay |
| 3 | Sale kéo Deal sang cột "Won" | Dashboard của Sếp **nhảy số doanh thu** ngay |

### 1.3 Tổng quan 5 Module

| Module | Tên | Vai trò |
|--------|-----|---------|
| 1 | Marketing & Lead | Quản lý chiến dịch tiếp thị, thu thập & chấm điểm lead |
| 2 | Sales Pipeline | Quản lý quy trình bán hàng dạng Kanban, báo giá, deal |
| 3 | Customer Core | Dữ liệu khách hàng trung tâm, 360° view, health score |
| 4 | Activities & Collaboration | Quản lý hoạt động, task, notification, comment |
| 5 | Customer Success | Hỗ trợ ticket, SLA, upsell, NPS survey |

---

## 2. KIẾN TRÚC TỔNG THỂ

### 2.1 Kiến trúc đề xuất: Modular Monolith + Clean Architecture

Hệ thống được tổ chức theo kiểu **Modular Monolith** — một đơn vị triển khai duy nhất nhưng được chia thành các module độc lập, có ranh giới rõ ràng theo từng nghiệp vụ (Marketing, Customer, Sales, Activities, Support). Mỗi module sở hữu riêng schema database, logic nghiệp vụ và lớp dữ liệu của mình. Bên trong từng module, **Clean Architecture** (kiến trúc phân lớp) được áp dụng theo thứ tự: Domain → Application → Infrastructure → Presentation, với quy tắc phụ thuộc một chiều (lớp ngoài phụ thuộc lớp trong, không chiều ngược lại). Các luồng xử lý lệnh và truy vấn được tách biệt thông qua CQRS + MediatR.

**Lý do lựa chọn:**

| Yêu cầu phi chức năng | Giải pháp kiến trúc |
|---|---|
| **Khả năng bảo trì** | Clean Architecture cô lập logic nghiệp vụ tại tầng Domain, không bị ràng buộc bởi framework hay database |
| **Khả năng mở rộng (đội nhóm)** | Mỗi module có ranh giới rõ ràng, các developer có thể làm việc song song trên từng module mà ít xung đột |
| **Khả năng mở rộng (runtime)** | Redis backplane + SignalR cho phép scale ngang tầng thông báo mà không cần tách monolith |
| **Tái sử dụng** | `BuildingBlocks.Domain` chứa các value object, base entity, domain event dùng chung cho toàn hệ thống |
| **Khả năng kiểm thử** | CQRS tách rời đọc/ghi; handler tầng Application là class C# thuần, dễ unit test mà không cần khởi động infrastructure |
| **Lộ trình nâng cấp** | Modular Monolith có thể tách dần thành microservices theo từng module khi hệ thống lớn hơn, rủi ro thấp |

**Lý do chọn Modular Monolith thay vì Microservices:**

- Team nhỏ (course project), tránh over-engineering.
- Deployment đơn giản (1 artifact).
- Vẫn đảm bảo tách biệt module rõ ràng (bounded context).
- Có thể tách thành microservice sau khi cần scale.

### 2.2 Cấu trúc Solution

```
CRM-Solution/
├── src/
│   ├── BuildingBlocks/                    # ── Shared Kernel ──
│   │   ├── BuildingBlocks.Domain/         # Base Entity, Value Object, Domain Event interface
│   │   ├── BuildingBlocks.Application/    # CQRS interfaces, Pagination, Result pattern
│   │   ├── BuildingBlocks.Infrastructure/ # EF Core base, Redis, SignalR abstractions
│   │   └── BuildingBlocks.Presentation/   # Shared API conventions, middleware
│   │
│   ├── Modules/
│   │   ├── Marketing/                     # ── Module 1 ──
│   │   │   ├── Marketing.Domain/
│   │   │   ├── Marketing.Application/
│   │   │   ├── Marketing.Infrastructure/
│   │   │   └── Marketing.Presentation/
│   │   │
│   │   ├── Sales/                         # ── Module 2 ──
│   │   │   ├── Sales.Domain/
│   │   │   ├── Sales.Application/
│   │   │   ├── Sales.Infrastructure/
│   │   │   └── Sales.Presentation/
│   │   │
│   │   ├── CustomerCore/                  # ── Module 3 ──
│   │   │   ├── CustomerCore.Domain/
│   │   │   ├── CustomerCore.Application/
│   │   │   ├── CustomerCore.Infrastructure/
│   │   │   └── CustomerCore.Presentation/
│   │   │
│   │   ├── Activities/                    # ── Module 4 ──
│   │   │   ├── Activities.Domain/
│   │   │   ├── Activities.Application/
│   │   │   ├── Activities.Infrastructure/
│   │   │   └── Activities.Presentation/
│   │   │
│   │   └── CustomerSuccess/              # ── Module 5 ──
│   │       ├── CustomerSuccess.Domain/
│   │       ├── CustomerSuccess.Application/
│   │       ├── CustomerSuccess.Infrastructure/
│   │       └── CustomerSuccess.Presentation/
│   │
│   └── API/                               # ── API Host ──
│       └── CRM.API/                       # Startup, DI registration, SignalR hubs
│
├── tests/
│   ├── UnitTests/
│   └── IntegrationTests/
│
└── docs/                                  # Tài liệu hệ thống (file này)
```

### 2.3 Mỗi Module tuân theo Clean Architecture 4 lớp

```
┌─────────────────────────────────┐
│         Presentation            │  ← Controllers, API Endpoints
├─────────────────────────────────┤
│         Application             │  ← Use Cases (Commands, Queries, Handlers)
├─────────────────────────────────┤
│           Domain                │  ← Entities, Value Objects, Domain Events, Business Rules
├─────────────────────────────────┤
│        Infrastructure           │  ← EF DbContext, Repositories, External Services
└─────────────────────────────────┘
```

### 2.4 Tech Stack đề xuất

| Thành phần | Công nghệ |
|------------|-----------|
| Backend | .NET 8, ASP.NET Core Web API |
| Pattern | CQRS (MediatR), Domain Events |
| Validation | FluentValidation |
| Real-time | SignalR (WebSocket) |
| Database | PostgreSQL hoặc SQL Server |
| ORM | Entity Framework Core 8 |
| Caching / Pub-Sub | Redis |
| Authentication | JWT + Refresh Token |
| Authorization | Role-based Access Control (RBAC) |
| Frontend (tuỳ chọn) | React hoặc Blazor |

---

## 3. MODULE 1: MARKETING & LEAD (Tiếp thị & Khách tiềm năng)

**Bounded Context:** `marketing`  
**Schema DB:** `marketing.*`

### 3.1 Domain Entities

#### 3.1.1 Campaign (Chiến dịch tiếp thị)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Name | string (200) | Tên chiến dịch |
| Description | string (2000) | Mô tả |
| Type | Enum | Email, SMS, Social, Event, Mixed |
| Status | Enum | Draft, Active, Paused, Completed |
| Budget | decimal | Ngân sách dự kiến |
| ActualCost | decimal | Chi phí thực tế |
| StartDate | DateTime | Ngày bắt đầu |
| EndDate | DateTime | Ngày kết thúc |
| TargetAudience | string (JSON) | Đối tượng mục tiêu (criteria) |
| CreatedBy | GUID (FK → User) | Người tạo |
| Tags | string[] | Nhãn phân loại |
| CreatedAt | DateTime | Thời gian tạo |
| UpdatedAt | DateTime | Thời gian cập nhật |

#### 3.1.2 CampaignChannel (Kênh triển khai)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| CampaignId | GUID (FK) | Chiến dịch |
| ChannelType | Enum | Email, SMS, Facebook, Google, LinkedIn |
| Configuration | string (JSON) | Cấu hình kênh (API key, template, ...) |
| Budget | decimal | Ngân sách cho kênh |

#### 3.1.3 Lead (Khách hàng tiềm năng)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| FirstName | string (100) | Tên |
| LastName | string (100) | Họ |
| Email | string (255) | Email |
| Phone | string (20) | Số điện thoại |
| Company | string (200) | Công ty |
| JobTitle | string (100) | Chức vụ |
| Source | Enum | Web, Referral, Campaign, ColdCall, Social, Event |
| Status | Enum | New, Contacted, Qualified, Unqualified, Converted |
| Score | int | Điểm đánh giá (0-100) |
| AssignedTo | GUID (FK → User) | Nhân viên phụ trách |
| CampaignId | GUID? (FK) | Chiến dịch nguồn (nếu có) |
| ConvertedCustomerId | GUID? | ID khách hàng sau khi convert |
| CreatedAt | DateTime | Thời gian tạo |
| UpdatedAt | DateTime | Thời gian cập nhật |

#### 3.1.4 LeadScore (Chấm điểm Lead)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| LeadId | GUID (FK) | Lead liên quan |
| Criteria | string (200) | Tiêu chí (VD: "Opened Email", "Visited Pricing") |
| Points | int | Số điểm cộng/trừ |
| EvaluatedAt | DateTime | Thời điểm đánh giá |

#### 3.1.5 LeadActivity (Lịch sử tương tác Lead)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| LeadId | GUID (FK) | Lead liên quan |
| ActivityType | Enum | EmailOpened, LinkClicked, FormSubmitted, PageVisited, Called |
| Description | string (500) | Chi tiết |
| OccurredAt | DateTime | Thời điểm xảy ra |

#### 3.1.6 WebForm (Form thu thập Lead)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Name | string (200) | Tên form |
| Fields | string (JSON) | Danh sách field cấu hình |
| CampaignId | GUID? (FK) | Gắn chiến dịch |
| EmbedCode | string | Mã nhúng HTML |
| IsActive | bool | Trạng thái hoạt động |

### 3.2 Business Rules

| # | Rule | Chi tiết |
|---|------|----------|
| BR-M01 | Lead Scoring tự động | Mỗi hành vi (mở email +5, click link +10, điền form +20, visit pricing +15) tự động cộng điểm vào Lead.Score |
| BR-M02 | Auto-Qualify | Lead có Score ≥ 80 → tự động chuyển Status = `Qualified`, raise `LeadQualifiedEvent` |
| BR-M03 | Lead Conversion | Khi convert Lead → raise `LeadConvertedEvent` → Module 3 tạo Customer mới, Module 2 tạo Deal mới |
| BR-M04 | Campaign ROI | ROI = (Revenue từ Converted Leads - ActualCost) / ActualCost × 100% |
| BR-M05 | Duplicate Check | Khi tạo Lead mới → check trùng Email/Phone → cảnh báo nếu trùng |
| BR-M06 | Lead Assignment | Lead mới tạo từ Campaign → auto-assign theo round-robin cho Sales team |

### 3.3 Use Cases

| # | Use Case | Actor | Mô tả |
|---|----------|-------|--------|
| UC-M01 | Tạo chiến dịch | Manager | Tạo campaign mới (Draft) |
| UC-M02 | Kích hoạt chiến dịch | Manager | Chuyển campaign từ Draft → Active |
| UC-M03 | Tạm dừng / Hoàn thành chiến dịch | Manager | Pause hoặc Complete campaign |
| UC-M04 | Tạo Lead thủ công | Specialist, Staff | Nhập lead bằng tay |
| UC-M05 | Import Lead (CSV/Excel) | Manager | Import hàng loạt từ file |
| UC-M06 | Gán Lead cho nhân viên | Manager | Assign lead cho Specialist |
| UC-M07 | Chấm điểm Lead | System (tự động) | Cộng điểm dựa trên hành vi |
| UC-M08 | Qualify Lead | System (tự động), Specialist | Chuyển lead sang Qualified |
| UC-M09 | Convert Lead → Customer | Specialist | Chuyển lead thành customer + tạo deal |
| UC-M10 | Xem Dashboard chiến dịch | Manager, Business Owner | Tổng lead, conversion rate, cost-per-lead, ROI |
| UC-M11 | Lọc & tìm kiếm Lead | Specialist, Manager | Filter theo status, score, campaign, source |
| UC-M12 | Xem timeline Lead | Specialist, Manager | Xem lịch sử tương tác của lead |

### 3.4 Domain Events

| Event | Mô tả | Module nhận |
|-------|--------|------------|
| `LeadCreatedEvent` | Lead mới được tạo | Module 4 (Notification cho assigned user) |
| `LeadQualifiedEvent` | Lead đạt điểm qualified | Module 4 (Notify Sales Manager) |
| `LeadConvertedEvent` | Lead được convert | Module 3 (Tạo Customer), Module 2 (Tạo Deal) |
| `CampaignCompletedEvent` | Chiến dịch hoàn thành | Internal (Generate report) |
| `LeadAssignedEvent` | Lead được gán cho nhân viên | Module 4 (Real-time notification) |

### 3.5 API Endpoints

| Method | Endpoint | Mô tả |
|--------|----------|--------|
| POST | `/api/marketing/campaigns` | Tạo chiến dịch |
| GET | `/api/marketing/campaigns` | Danh sách chiến dịch (paging, filter) |
| GET | `/api/marketing/campaigns/{id}` | Chi tiết chiến dịch |
| PUT | `/api/marketing/campaigns/{id}` | Cập nhật chiến dịch |
| PUT | `/api/marketing/campaigns/{id}/activate` | Kích hoạt chiến dịch |
| PUT | `/api/marketing/campaigns/{id}/pause` | Tạm dừng |
| PUT | `/api/marketing/campaigns/{id}/complete` | Hoàn thành |
| GET | `/api/marketing/campaigns/{id}/dashboard` | Dashboard chiến dịch (thống kê) |
| POST | `/api/marketing/leads` | Tạo lead |
| POST | `/api/marketing/leads/import` | Import leads (CSV/Excel) |
| GET | `/api/marketing/leads` | Danh sách lead (filter: status, score, campaign, source) |
| GET | `/api/marketing/leads/{id}` | Chi tiết lead |
| PUT | `/api/marketing/leads/{id}` | Cập nhật lead |
| PUT | `/api/marketing/leads/{id}/assign` | Gán lead cho nhân viên |
| POST | `/api/marketing/leads/{id}/convert` | Convert lead → customer + deal |
| GET | `/api/marketing/leads/{id}/timeline` | Timeline tương tác của lead |
| GET | `/api/marketing/leads/{id}/scores` | Lịch sử chấm điểm |

---

## 4. MODULE 2: SALES PIPELINE (Quy trình bán hàng)

**Bounded Context:** `sales`  
**Schema DB:** `sales.*`

### 4.1 Domain Entities

#### 4.1.1 Pipeline (Quy trình bán hàng)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Name | string (200) | Tên pipeline |
| Description | string (1000) | Mô tả |
| IsDefault | bool | Pipeline mặc định |
| CreatedAt | DateTime | Thời gian tạo |

#### 4.1.2 PipelineStage (Giai đoạn)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| PipelineId | GUID (FK) | Pipeline cha |
| Name | string (100) | Tên giai đoạn |
| Order | int | Thứ tự hiển thị |
| Probability | int (%) | Xác suất thắng (VD: 20%, 50%, 75%) |
| Color | string (7) | Mã màu hex (#FF5733) |
| IsWonStage | bool | Đánh dấu cột Won |
| IsLostStage | bool | Đánh dấu cột Lost |

**Pipeline mặc định:**

| Order | Stage | Probability |
|-------|-------|-------------|
| 1 | Qualification | 20% |
| 2 | Needs Analysis | 40% |
| 3 | Proposal | 50% |
| 4 | Negotiation | 75% |
| 5 | Won | 100% |
| 6 | Lost | 0% |

#### 4.1.3 Deal (Cơ hội bán hàng)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Title | string (300) | Tiêu đề deal |
| CustomerId | GUID (FK → Customer) | Khách hàng |
| ContactId | GUID? (FK → Contact) | Người liên hệ |
| PipelineId | GUID (FK) | Pipeline |
| CurrentStageId | GUID (FK) | Giai đoạn hiện tại |
| Value | decimal | Giá trị deal (VND/USD) |
| Currency | string (3) | Đơn vị tiền tệ |
| ExpectedCloseDate | DateTime? | Ngày dự kiến chốt |
| ActualCloseDate | DateTime? | Ngày chốt thực tế |
| Probability | int (%) | Xác suất (auto từ stage hoặc manual) |
| OwnerId | GUID (FK → User) | Sale phụ trách |
| SourceLeadId | GUID? | Lead nguồn (nếu convert từ lead) |
| Status | Enum | Open, Won, Lost |
| LostReason | string? (500) | Lý do thua (nếu Lost) |
| Tags | string[] | Nhãn |
| CreatedAt | DateTime | Thời gian tạo |
| UpdatedAt | DateTime | Thời gian cập nhật |

#### 4.1.4 DealProduct (Sản phẩm trong Deal)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| DealId | GUID (FK) | Deal |
| ProductId | GUID (FK) | Sản phẩm |
| ProductName | string (200) | Tên SP (snapshot) |
| Quantity | int | Số lượng |
| UnitPrice | decimal | Đơn giá |
| Discount | decimal (%) | Chiết khấu |
| TotalPrice | decimal | Thành tiền = Qty × UnitPrice × (1 - Discount/100) |

#### 4.1.5 Product (Sản phẩm / Dịch vụ)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Name | string (200) | Tên SP |
| SKU | string (50) | Mã SP |
| Description | string (2000) | Mô tả |
| BasePrice | decimal | Giá gốc |
| Category | string (100) | Danh mục |
| IsActive | bool | Còn kinh doanh |

#### 4.1.6 Quotation (Báo giá)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| DealId | GUID (FK) | Deal liên quan |
| QuotationNumber | string (20) | Mã báo giá (auto-gen: QUO-20260001) |
| Items | List<QuotationItem> | Danh sách sản phẩm |
| SubTotal | decimal | Tổng phụ |
| TaxRate | decimal (%) | Thuế suất |
| TaxAmount | decimal | Tiền thuế |
| DiscountAmount | decimal | Giảm giá |
| Total | decimal | Tổng cộng |
| Status | Enum | Draft, Sent, Accepted, Rejected, Expired |
| ValidUntil | DateTime | Hiệu lực đến ngày |
| SentAt | DateTime? | Ngày gửi |
| Note | string (2000) | Ghi chú |
| CreatedAt | DateTime | Thời gian tạo |

#### 4.1.7 DealStageHistory (Lịch sử di chuyển Stage)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| DealId | GUID (FK) | Deal |
| FromStageId | GUID? (FK) | Stage cũ (null nếu là lần đầu) |
| ToStageId | GUID (FK) | Stage mới |
| MovedAt | DateTime | Thời điểm chuyển |
| MovedBy | GUID (FK → User) | Người thực hiện |
| DurationInPreviousStage | TimeSpan? | Thời gian ở stage cũ |

### 4.2 Business Rules

| # | Rule | Chi tiết |
|---|------|----------|
| BR-S01 | Stage Probability | Khi Deal chuyển stage → Probability tự động cập nhật theo Stage.Probability |
| BR-S02 | **Deal Won → Real-time** | Khi Deal chuyển sang Won → raise `DealWonEvent` → **Dashboard Sếp nhảy số doanh thu ngay** (SignalR) |
| BR-S03 | Deal Won → Update Customer | Cập nhật Customer.TotalRevenue trong Module 3 |
| BR-S04 | Deal Won → Trigger Upsell | Tạo UpsellOpportunity trong Module 5 |
| BR-S05 | Stage History | Mỗi lần chuyển stage → ghi DealStageHistory (phân tích bottleneck) |
| BR-S06 | Weighted Value | Weighted Pipeline Value = Σ(Deal.Value × Stage.Probability / 100) |
| BR-S07 | Deal Lost → LostReason | Bắt buộc nhập lý do khi chuyển sang Lost |
| BR-S08 | Quotation Expiry | Quotation quá ValidUntil → tự động chuyển status = Expired |
| BR-S09 | Sales Forecast | Expected Revenue theo tháng = Σ(Deal.Value × Probability) cho deal có ExpectedCloseDate trong tháng đó |

### 4.3 Use Cases

| # | Use Case | Actor | Mô tả |
|---|----------|-------|--------|
| UC-S01 | Tạo Deal | Specialist | Tạo deal mới (thủ công hoặc từ Lead convert) |
| UC-S02 | Chuyển Deal qua Stage | Specialist | Kéo thả Deal trên Kanban board |
| UC-S03 | Đánh dấu Won | Specialist | Chốt deal thành công |
| UC-S04 | Đánh dấu Lost | Specialist | Deal thất bại (bắt buộc nhập lý do) |
| UC-S05 | Tạo báo giá | Specialist | Soạn quotation cho deal |
| UC-S06 | Gửi báo giá | Specialist | Gửi quotation cho khách |
| UC-S07 | Xem Pipeline Board | Specialist, Manager | Kanban view toàn bộ deals |
| UC-S08 | Xem Sales Dashboard | Manager, Business Owner | Total revenue, win rate, avg deal size, cycle length |
| UC-S09 | Xem Sales Forecast | Manager, Business Owner | Dự báo doanh thu theo tháng/quý |
| UC-S10 | Quản lý Product | System Admin, Manager | CRUD sản phẩm/dịch vụ |
| UC-S11 | Xem Deal Timeline | Specialist | Lịch sử chuyển stage + activities |

### 4.4 Domain Events

| Event | Mô tả | Module nhận |
|-------|--------|------------|
| `DealCreatedEvent` | Deal mới | Module 4 (Notify owner) |
| `DealStageChangedEvent` | Deal chuyển stage | Module 4 (Real-time Kanban sync) |
| `DealWonEvent` | Deal Won | Module 3 (Update revenue), Module 5 (Create upsell), **Real-time Dashboard** |
| `DealLostEvent` | Deal Lost | Module 1 (Trigger follow-up campaign), Analytics |
| `QuotationSentEvent` | Báo giá đã gửi | Module 4 (Log activity) |
| `QuotationAcceptedEvent` | Báo giá được chấp nhận | Internal (Auto move deal stage) |

### 4.5 API Endpoints

| Method | Endpoint | Mô tả |
|--------|----------|--------|
| GET | `/api/sales/pipelines` | Danh sách pipeline |
| GET | `/api/sales/pipelines/{id}/board` | Kanban board data |
| POST | `/api/sales/pipelines` | Tạo pipeline |
| POST | `/api/sales/deals` | Tạo deal |
| GET | `/api/sales/deals` | Danh sách deal (filter: owner, stage, status, date) |
| GET | `/api/sales/deals/{id}` | Chi tiết deal |
| PUT | `/api/sales/deals/{id}` | Cập nhật deal |
| PUT | `/api/sales/deals/{id}/move` | Chuyển stage (body: `{ toStageId }`) |
| POST | `/api/sales/deals/{id}/win` | Đánh dấu Won |
| POST | `/api/sales/deals/{id}/lose` | Đánh dấu Lost (body: `{ lostReason }`) |
| GET | `/api/sales/deals/{id}/history` | Lịch sử chuyển stage |
| POST | `/api/sales/quotations` | Tạo báo giá |
| GET | `/api/sales/quotations/{id}` | Chi tiết báo giá |
| PUT | `/api/sales/quotations/{id}/send` | Gửi báo giá |
| PUT | `/api/sales/quotations/{id}/accept` | Chấp nhận báo giá |
| PUT | `/api/sales/quotations/{id}/reject` | Từ chối báo giá |
| GET | `/api/sales/dashboard` | Sales dashboard |
| GET | `/api/sales/forecast` | Dự báo doanh thu |
| GET | `/api/sales/products` | Danh sách sản phẩm |
| POST | `/api/sales/products` | Tạo sản phẩm |

---

## 5. MODULE 3: CUSTOMER CORE (Dữ liệu khách hàng trung tâm)

**Bounded Context:** `customer`  
**Schema DB:** `customer.*`

> ⚠️ Đây là **trái tim** của hệ thống. Mọi module đều reference tới dữ liệu Customer.

### 5.1 Domain Entities

#### 5.1.1 Customer (Khách hàng)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Type | Enum | Individual, Company |
| Name | string (300) | Tên KH / Tên công ty |
| Email | string (255) | Email chính |
| Phone | string (20) | SĐT chính |
| Website | string (500) | Website |
| Industry | string (100) | Ngành nghề |
| CompanySize | Enum | SMB, MidMarket, Enterprise |
| BillingAddress | Address (VO) | Địa chỉ thanh toán |
| ShippingAddress | Address (VO) | Địa chỉ giao hàng |
| Status | Enum | Active, Inactive, Churned |
| **LifecycleStage** | **Enum** | **Lead, Customer, LoyalCustomer** |
| **HealthScore** | **int (0-100)** | **Điểm sức khoẻ khách hàng** |
| TotalRevenue | decimal | Tổng doanh thu luỹ kế |
| CreatedFromLeadId | GUID? | Lead nguồn (nếu convert từ lead) |
| AccountOwnerId | GUID (FK → User) | Nhân viên phụ trách |
| Tags | string[] | Nhãn phân loại |
| CreatedAt | DateTime | Thời gian tạo |
| UpdatedAt | DateTime | Thời gian cập nhật |

**Value Object: Address**

| Thuộc tính | Kiểu dữ liệu |
|------------|---------------|
| Street | string (500) |
| City | string (100) |
| State | string (100) |
| Country | string (100) |
| ZipCode | string (20) |

#### 5.1.2 Contact (Người liên hệ)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| CustomerId | GUID (FK) | Khách hàng |
| FirstName | string (100) | Tên |
| LastName | string (100) | Họ |
| Email | string (255) | Email |
| Phone | string (20) | SĐT |
| JobTitle | string (100) | Chức vụ |
| Department | string (100) | Phòng ban |
| IsPrimary | bool | Liên hệ chính |
| IsBillingContact | bool | Liên hệ thanh toán |

#### 5.1.3 CustomerSegment (Phân khúc khách hàng)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Name | string (200) | Tên phân khúc |
| Description | string (1000) | Mô tả |
| Criteria | string (JSON) | Điều kiện phân khúc (VD: `{"revenue_gt": 100000, "industry": "Tech"}`) |
| AutoAssign | bool | Tự động gán customer vào phân khúc |
| CustomerCount | int | Số KH trong phân khúc (cached) |

#### 5.1.4 CustomerTimeline (Dòng thời gian tổng hợp)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| CustomerId | GUID (FK) | Khách hàng |
| EventType | string | Loại sự kiện (DealCreated, TicketOpened, NoteAdded, EmailSent, ...) |
| EventSource | string | Module nguồn (Marketing, Sales, Support, Activities) |
| Title | string (300) | Tiêu đề sự kiện |
| Description | string (2000) | Mô tả chi tiết |
| OccurredAt | DateTime | Thời điểm xảy ra |
| Metadata | string (JSON) | Data tuỳ chỉnh (dealId, ticketId, ...) |
| CreatedBy | GUID? | Người thực hiện |

#### 5.1.5 CustomerNote (Ghi chú)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| CustomerId | GUID (FK) | Khách hàng |
| Content | string (5000) | Nội dung ghi chú |
| CreatedBy | GUID (FK → User) | Người tạo |
| CreatedAt | DateTime | Thời gian tạo |

### 5.2 Business Rules

| # | Rule | Chi tiết |
|---|------|----------|
| BR-C01 | **Lifecycle Progression** | Lead → Customer (khi Deal Won) → Loyal Customer (khi HealthScore ≥ 80 VÀ TotalRevenue ≥ threshold VÀ NPS ≥ 8) |
| BR-C02 | **Health Score Calculation** | Tính tự động dựa trên: Tần suất mua hàng (25%), Số ticket đang mở (20%), NPS Score (20%), Thời gian không tương tác (20%), Payment history (15%) |
| BR-C03 | 360° View | Timeline tổng hợp mọi sự kiện từ tất cả module (marketing touch, deal, ticket, activity, note) |
| BR-C04 | Duplicate Detection | Khi tạo Customer → check trùng Email / Phone / Company Name → hiển thị merge suggestion |
| BR-C05 | Auto Segmentation | Customer thoả criteria → tự động gán vào segment |
| BR-C06 | Revenue Update | Khi Deal Won → cộng Deal.Value vào Customer.TotalRevenue |
| BR-C07 | Churn Detection | HealthScore < 30 liên tục 30 ngày → Status = Churned, raise `CustomerChurnedEvent` |
| BR-C08 | Lifecycle Downgrade | Nếu Loyal Customer có HealthScore < 50 → xuống lại Customer |

**Chi tiết Health Score Calculation:**

| Tiêu chí | Trọng số | Cách tính |
|-----------|----------|-----------|
| Tần suất mua hàng | 25% | Có deal won trong 90 ngày gần nhất → max 25 điểm |
| Số ticket đang mở | 20% | 0 ticket = 20đ, 1-2 = 15đ, 3-5 = 10đ, >5 = 5đ |
| NPS Score | 20% | NPS 9-10 = 20đ, 7-8 = 15đ, 5-6 = 10đ, <5 = 5đ |
| Thời gian không tương tác | 20% | <7 ngày = 20đ, 7-30 = 15đ, 30-60 = 10đ, >60 = 5đ |
| Payment history | 15% | Thanh toán đúng hạn = 15đ, trễ 1 lần = 10đ, trễ >1 = 5đ |

### 5.3 Use Cases

| # | Use Case | Actor | Mô tả |
|---|----------|-------|--------|
| UC-C01 | Tạo Customer | System (tự động), Specialist | Tạo khách hàng mới |
| UC-C02 | Cập nhật Customer | Specialist, Manager | Sửa thông tin KH |
| UC-C03 | Xem Customer 360° | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Timeline tổng hợp mọi tương tác |
| UC-C04 | Thêm Contact | Specialist, Manager | Thêm người liên hệ |
| UC-C05 | Merge Customers | System Admin, Manager | Gộp 2 customer trùng |
| UC-C06 | Tính Health Score | System (tự động) | Chạy hàng ngày hoặc event-driven |
| UC-C07 | Cập nhật Lifecycle Stage | System (tự động) | Lead → Customer → Loyal |
| UC-C08 | Phát hiện trùng | System (tự động) | Gợi ý merge khi phát hiện duplicate |
| UC-C09 | Tìm kiếm Customer | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Full-text search theo tên, email, phone, company |
| UC-C10 | Xem Dashboard KH | Manager, Business Owner | Tổng KH, KH mới, churn rate, avg health score |
| UC-C11 | Thêm ghi chú | Specialist, Staff, Support Agent | Ghi chú nội bộ về KH |
| UC-C12 | Phân khúc KH | Manager | Tạo/quản lý segment, auto-assign |

### 5.4 Domain Events

| Event | Mô tả | Module nhận |
|-------|--------|------------|
| `CustomerCreatedEvent` | Customer mới | All modules (sync reference) |
| `CustomerLifecycleChangedEvent` | Chuyển stage (Lead→Customer→Loyal) | Module 4 (Notification), Dashboard |
| `CustomerHealthScoreChangedEvent` | Health score thay đổi đáng kể | Module 5 (Alert nếu giảm mạnh) |
| `CustomerChurnedEvent` | Customer churn | Module 1 (Trigger win-back campaign) |

### 5.5 API Endpoints

| Method | Endpoint | Mô tả |
|--------|----------|--------|
| POST | `/api/customers` | Tạo customer |
| GET | `/api/customers` | Danh sách (filter: segment, lifecycle, health, status, search) |
| GET | `/api/customers/{id}` | Chi tiết customer |
| PUT | `/api/customers/{id}` | Cập nhật customer |
| GET | `/api/customers/{id}/360` | **360° View** (full timeline + summary) |
| GET | `/api/customers/{id}/timeline` | Timeline sự kiện |
| POST | `/api/customers/{id}/contacts` | Thêm contact |
| GET | `/api/customers/{id}/contacts` | Danh sách contacts |
| PUT | `/api/customers/{id}/contacts/{contactId}` | Cập nhật contact |
| POST | `/api/customers/{id}/notes` | Thêm ghi chú |
| GET | `/api/customers/{id}/notes` | Danh sách ghi chú |
| POST | `/api/customers/detect-duplicates` | Phát hiện trùng |
| POST | `/api/customers/merge` | Merge 2 customer (body: `{ sourceId, targetId }`) |
| GET | `/api/customers/segments` | Danh sách phân khúc |
| POST | `/api/customers/segments` | Tạo phân khúc |
| GET | `/api/customers/dashboard` | Dashboard tổng quan KH |

---

## 6. MODULE 4: ACTIVITIES & COLLABORATION (Tương tác & Cộng tác)

**Bounded Context:** `activities`  
**Schema DB:** `activities.*`

> Module này là **cross-cutting** – phục vụ mọi module khác (notification, task, comment).

### 6.1 Domain Entities

#### 6.1.1 Activity (Hoạt động)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Type | Enum | Call, Email, Meeting, Task, Note |
| Subject | string (300) | Tiêu đề |
| Description | string (5000) | Mô tả chi tiết |
| Status | Enum | Planned, InProgress, Completed, Cancelled |
| Priority | Enum | Low, Medium, High, Urgent |
| DueDate | DateTime? | Hạn chót |
| CompletedAt | DateTime? | Thời gian hoàn thành |
| OwnerId | GUID (FK → User) | Người tạo |
| RelatedEntityType | Enum | Customer, Deal, Lead, Ticket |
| RelatedEntityId | GUID | ID entity liên quan |
| CreatedAt | DateTime | Thời gian tạo |

#### 6.1.2 Task (Công việc được giao)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| ActivityId | GUID (FK) | Activity cha |
| AssignedTo | GUID (FK → User) | Người được giao |
| AssignedBy | GUID (FK → User) | Người giao (Sếp) |
| Deadline | DateTime | Hạn chót |
| ReminderBefore | int? (minutes) | Nhắc trước X phút |
| IsOverdue | bool | Đã quá hạn |
| CompletedAt | DateTime? | Thời gian hoàn thành |

#### 6.1.3 Meeting (Cuộc họp)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| ActivityId | GUID (FK) | Activity cha |
| Location | string (500) | Địa điểm |
| MeetingLink | string (500) | Link online (Zoom/Teams) |
| StartTime | DateTime | Bắt đầu |
| EndTime | DateTime | Kết thúc |
| Attendees | List<GUID> | Danh sách người tham dự (UserIds) |

#### 6.1.4 CallLog (Log cuộc gọi)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| ActivityId | GUID (FK) | Activity cha |
| Direction | Enum | Inbound, Outbound |
| Duration | TimeSpan | Thời lượng |
| RecordingUrl | string? (500) | URL file ghi âm |
| Outcome | Enum | Answered, NoAnswer, Voicemail, Busy |

#### 6.1.5 EmailLog (Log email)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| ActivityId | GUID (FK) | Activity cha |
| From | string (255) | Email gửi |
| To | string (255) | Email nhận |
| CC | string? | CC |
| Subject | string (300) | Tiêu đề |
| Body | string (text) | Nội dung |
| SentAt | DateTime | Thời gian gửi |
| OpenedAt | DateTime? | Thời gian mở (tracking) |
| ClickedAt | DateTime? | Thời gian click link (tracking) |

#### 6.1.6 Comment (Bình luận)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| EntityType | Enum | Customer, Deal, Lead, Ticket, Activity |
| EntityId | GUID | Entity liên quan |
| Content | string (5000) | Nội dung |
| CreatedBy | GUID (FK → User) | Người viết |
| CreatedAt | DateTime | Thời gian tạo |
| ParentCommentId | GUID? (FK → Comment) | Comment cha (threading) |

#### 6.1.7 Notification (Thông báo)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| UserId | GUID (FK → User) | Người nhận |
| Type | Enum | TaskAssigned, TicketNew, DealWon, Mention, Reminder, SLABreach |
| Title | string (200) | Tiêu đề |
| Message | string (1000) | Nội dung |
| IsRead | bool | Đã đọc |
| ReadAt | DateTime? | Thời gian đọc |
| ActionUrl | string? (500) | Link điều hướng khi click |
| RelatedEntityType | string? | Loại entity liên quan |
| RelatedEntityId | GUID? | ID entity liên quan |
| CreatedAt | DateTime | Thời gian tạo |

#### 6.1.8 Attachment (File đính kèm)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| EntityType | Enum | Customer, Deal, Ticket, Activity, Comment |
| EntityId | GUID | Entity liên quan |
| FileName | string (255) | Tên file |
| FileUrl | string (500) | URL lưu trữ |
| FileSize | long | Dung lượng (bytes) |
| ContentType | string (100) | MIME type |
| UploadedBy | GUID (FK → User) | Người upload |
| UploadedAt | DateTime | Thời gian upload |

### 6.2 Business Rules

| # | Rule | Chi tiết |
|---|------|----------|
| BR-A01 | **Task Assignment → Real-time** | Khi Sếp gán Task → **nhân viên nhận notification ngay lập tức qua SignalR** |
| BR-A02 | Task Overdue | Task quá Deadline → IsOverdue = true, gửi notification cho owner + manager |
| BR-A03 | Activity → Timeline | Mỗi Activity tạo → ghi vào CustomerTimeline (Module 3) nếu gắn với Customer |
| BR-A04 | Comment Threading | Comment hỗ trợ reply (ParentCommentId) |
| BR-A05 | Notification Badge | Real-time cập nhật unread count trên UI |
| BR-A06 | Reminder | Gửi notification trước Meeting/Task deadline theo ReminderBefore |
| BR-A07 | Attachment Limit | Max 10MB per file, max 5 files per entity |

### 6.3 Use Cases

| # | Use Case | Actor | Mô tả |
|---|----------|-------|--------|
| UC-A01 | Tạo Activity | Specialist, Manager, Staff, Support Agent, System Admin | Tạo hoạt động (call, email, meeting, task, note) |
| UC-A02 | Hoàn thành Activity | Specialist, Manager, Staff, Support Agent | Đánh dấu hoàn thành |
| UC-A03 | **Gán Task** | **Manager, System Admin** | **Gán việc cho nhân viên → Real-time notification** |
| UC-A04 | Log cuộc gọi | Specialist, Support Agent | Ghi nhận cuộc gọi |
| UC-A05 | Log email | Specialist | Ghi nhận email đã gửi |
| UC-A06 | Lên lịch Meeting | Specialist, Manager, Staff, Support Agent, System Admin | Tạo cuộc họp với attendees |
| UC-A07 | Thêm Comment | Specialist, Manager, Staff, Support Agent, System Admin | Bình luận trên entity (deal, ticket, ...) |
| UC-A08 | Reply Comment | Specialist, Manager, Staff, Support Agent, System Admin | Trả lời comment (threading) |
| UC-A09 | Xem My Tasks | Specialist, Manager, Staff, Support Agent | Task board cá nhân (filter: status, priority, overdue) |
| UC-A10 | Xem Overdue Tasks | Manager, System Admin | Danh sách task quá hạn của team |
| UC-A11 | Xem Notifications | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Danh sách thông báo (paging) |
| UC-A12 | Đánh dấu đã đọc | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Mark as read / Mark all as read |
| UC-A13 | Xem Activity Feed | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Feed hoạt động chung của team |
| UC-A14 | Upload File | Specialist, Manager, Staff, Support Agent, System Admin | Đính kèm file vào entity |

### 6.4 Domain Events

| Event | Mô tả | Hành vi |
|-------|--------|---------|
| `TaskAssignedEvent` | Task được gán | **Real-time push notification cho assignee** |
| `TaskOverdueEvent` | Task quá hạn | Notification cho owner + manager |
| `ActivityCompletedEvent` | Activity hoàn thành | Update CustomerTimeline (Module 3) |
| `MeetingReminderEvent` | Sắp đến giờ họp | Push notification cho attendees |
| `CommentAddedEvent` | Comment mới | Notify entity owner + mentioned users |

### 6.5 API Endpoints

| Method | Endpoint | Mô tả |
|--------|----------|--------|
| POST | `/api/activities` | Tạo activity |
| GET | `/api/activities` | Danh sách (filter: type, status, relatedTo, date) |
| GET | `/api/activities/{id}` | Chi tiết activity |
| PUT | `/api/activities/{id}` | Cập nhật activity |
| PUT | `/api/activities/{id}/complete` | Hoàn thành activity |
| POST | `/api/activities/tasks` | Tạo & gán task |
| GET | `/api/activities/tasks/my` | Task cá nhân (filter: status, priority) |
| GET | `/api/activities/tasks/overdue` | Task quá hạn (cho manager) |
| POST | `/api/activities/calls` | Log cuộc gọi |
| POST | `/api/activities/emails` | Log email |
| POST | `/api/activities/meetings` | Lên lịch meeting |
| GET | `/api/activities/feed` | Activity feed của team |
| POST | `/api/comments` | Thêm comment |
| GET | `/api/comments?entityType=&entityId=` | Comments của entity |
| POST | `/api/comments/{id}/reply` | Reply comment |
| GET | `/api/notifications` | Danh sách notification (paging) |
| GET | `/api/notifications/unread-count` | Số notification chưa đọc |
| PUT | `/api/notifications/{id}/read` | Đánh dấu đã đọc |
| PUT | `/api/notifications/read-all` | Đánh dấu tất cả đã đọc |
| POST | `/api/attachments` | Upload file |
| GET | `/api/attachments?entityType=&entityId=` | Files của entity |
| DELETE | `/api/attachments/{id}` | Xoá file |

---

## 7. MODULE 5: CUSTOMER SUCCESS (Chăm sóc & Upsell)

**Bounded Context:** `customersuccess`  
**Schema DB:** `support.*`

### 7.1 Domain Entities

#### 7.1.1 Ticket (Yêu cầu hỗ trợ)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| TicketNumber | string (20) | Mã ticket (auto-gen: TKT-20260001) |
| CustomerId | GUID (FK → Customer) | Khách hàng |
| ContactId | GUID? (FK → Contact) | Người liên hệ |
| Subject | string (300) | Tiêu đề |
| Description | string (5000) | Mô tả chi tiết |
| Category | Enum | Bug, Question, FeatureRequest, Complaint, Other |
| Priority | Enum | Low, Medium, High, Critical |
| Status | Enum | New, Open, Pending, Resolved, Closed, Reopened |
| AssignedTo | GUID? (FK → User) | Agent phụ trách |
| SLAId | GUID? (FK) | SLA áp dụng |
| FirstResponseAt | DateTime? | Thời gian phản hồi đầu tiên |
| ResolvedAt | DateTime? | Thời gian giải quyết |
| ClosedAt | DateTime? | Thời gian đóng |
| SatisfactionRating | int? (1-5) | Đánh giá hài lòng |
| SatisfactionComment | string? (1000) | Nhận xét |
| Tags | string[] | Nhãn |
| CreatedAt | DateTime | Thời gian tạo |
| UpdatedAt | DateTime | Thời gian cập nhật |

#### 7.1.2 TicketMessage (Tin nhắn trong Ticket)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| TicketId | GUID (FK) | Ticket |
| SenderId | GUID | Người gửi |
| SenderType | Enum | Agent, Customer |
| Content | string (text) | Nội dung |
| Attachments | List<Attachment> | File đính kèm |
| IsInternal | bool | Ghi chú nội bộ (KH không thấy) |
| CreatedAt | DateTime | Thời gian gửi |

#### 7.1.3 SLA (Service Level Agreement)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Name | string (200) | Tên SLA |
| Description | string (1000) | Mô tả |
| Priority | Enum | Low, Medium, High, Critical |
| FirstResponseTime | int (hours) | Thời gian phản hồi đầu tiên tối đa |
| ResolutionTime | int (hours) | Thời gian giải quyết tối đa |
| BusinessHoursOnly | bool | Chỉ tính giờ làm việc |
| EscalationRules | string (JSON) | Quy tắc leo thang |
| IsActive | bool | Đang sử dụng |

**SLA mặc định:**

| Priority | First Response | Resolution |
|----------|---------------|------------|
| Critical | 1 giờ | 4 giờ |
| High | 4 giờ | 8 giờ |
| Medium | 8 giờ | 24 giờ |
| Low | 24 giờ | 72 giờ |

#### 7.1.4 UpsellOpportunity (Cơ hội Upsell / Cross-sell)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| CustomerId | GUID (FK → Customer) | Khách hàng |
| Type | Enum | Upsell, CrossSell, Renewal |
| Title | string (300) | Tiêu đề |
| Description | string (2000) | Mô tả |
| ProductId | GUID? (FK → Product) | Sản phẩm đề xuất |
| EstimatedValue | decimal | Giá trị ước tính |
| Status | Enum | Identified, Proposed, Accepted, Rejected, Converted |
| IdentifiedBy | GUID (FK → User) | Người phát hiện |
| AssignedTo | GUID? (FK → User) | Người phụ trách |
| ConvertedDealId | GUID? | Deal ID (nếu đã convert) |
| ProposedAt | DateTime? | Ngày đề xuất |
| CreatedAt | DateTime | Thời gian tạo |

#### 7.1.5 CustomerSurvey (Khảo sát NPS/CSAT)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| CustomerId | GUID (FK → Customer) | Khách hàng |
| ContactId | GUID? (FK → Contact) | Người được khảo sát |
| Type | Enum | NPS, CSAT |
| Score | int? | Điểm (NPS: 0-10, CSAT: 1-5) |
| Feedback | string? (2000) | Nhận xét |
| TicketId | GUID? (FK) | Ticket liên quan (nếu survey sau resolve) |
| SentAt | DateTime | Ngày gửi |
| RespondedAt | DateTime? | Ngày phản hồi |
| Status | Enum | Sent, Responded, Expired |

#### 7.1.6 KnowledgeBase (Bài viết hỗ trợ)

| Thuộc tính | Kiểu dữ liệu | Mô tả |
|------------|---------------|--------|
| Id | GUID | Khoá chính |
| Title | string (300) | Tiêu đề |
| Content | string (text) | Nội dung (Markdown/HTML) |
| Category | string (100) | Danh mục |
| Tags | string[] | Nhãn |
| ViewCount | int | Lượt xem |
| HelpfulCount | int | Lượt vote hữu ích |
| IsPublished | bool | Đã công khai |
| AuthorId | GUID (FK → User) | Tác giả |
| CreatedAt | DateTime | Thời gian tạo |
| UpdatedAt | DateTime | Thời gian cập nhật |

### 7.2 Business Rules

| # | Rule | Chi tiết |
|---|------|----------|
| BR-CS01 | **Ticket Created → Real-time** | Khi KH gửi Ticket → **màn hình Support nảy số ngay** (SignalR counter update) |
| BR-CS02 | Ticket Auto-Assignment | Ticket mới → round-robin hoặc load-balancing (agent có ít ticket open nhất) |
| BR-CS03 | SLA Tracking | Tự động tính thời gian response/resolution. Sắp breach → escalation tự động |
| BR-CS04 | SLA Escalation | Nếu FirstResponseTime sắp hết (80%) → notify agent. Nếu 100% → notify manager + reassign |
| BR-CS05 | **Upsell Detection** | Customer có HealthScore > 80 + contract sắp hết hạn → tự động tạo UpsellOpportunity |
| BR-CS06 | Upsell → Deal | Khi UpsellOpportunity accepted → tạo Deal mới trong Module 2 (Sales) |
| BR-CS07 | NPS Survey Auto-send | Ticket resolved → đợi 24h → gửi NPS survey tự động |
| BR-CS08 | NPS Alert | NPS Score < 7 (Detractor) → alert Customer Success Manager |
| BR-CS09 | **Loyalty Promotion** | Upsell Won + NPS ≥ 8 + HealthScore ≥ 80 → chuyển Customer → **Loyal Customer** (Module 3) |
| BR-CS10 | Ticket → Health Score | Ticket resolved → cập nhật Customer HealthScore. Nhiều ticket open → giảm score |
| BR-CS11 | CSAT after Close | Tự động gửi CSAT survey khi ticket closed |
| BR-CS12 | Ticket Reopen | KH reply sau khi Resolved → tự động Reopen ticket |

### 7.3 Use Cases

| # | Use Case | Actor | Mô tả |
|---|----------|-------|--------|
| UC-CS01 | **Tạo Ticket** | Customer, Support Agent | Tạo ticket → **Real-time counter update** |
| UC-CS02 | Gán Ticket | System (tự động), Manager | Auto-assign hoặc manual assign |
| UC-CS03 | Reply Ticket | Support Agent, Manager | Phản hồi ticket (public hoặc internal note) |
| UC-CS04 | Resolve Ticket | Support Agent, Manager | Đánh dấu đã giải quyết |
| UC-CS05 | Close Ticket | Support Agent, System (tự động) | Đóng ticket |
| UC-CS06 | Reopen Ticket | Customer, Support Agent | Mở lại ticket |
| UC-CS07 | Kiểm tra SLA | System (tự động) | Check SLA breach mỗi 5 phút |
| UC-CS08 | Escalate Ticket | System (tự động), Manager | Leo thang ticket |
| UC-CS09 | Tạo Upsell Opportunity | Manager, System (tự động) | Tạo cơ hội upsell |
| UC-CS10 | Convert Upsell → Deal | Manager | Chuyển thành Deal trong Sales |
| UC-CS11 | Gửi NPS Survey | System (tự động) | Gửi survey sau resolve |
| UC-CS12 | Ghi nhận Survey Response | Customer | Ghi kết quả khảo sát |
| UC-CS13 | Xem Support Dashboard | Manager, Business Owner | Open tickets, avg response, SLA compliance %, CSAT |
| UC-CS14 | Tìm kiếm Knowledge Base | Guest, Customer, Support Agent | Search bài viết hỗ trợ |
| UC-CS15 | CRUD Knowledge Base | Support Agent, Manager | Quản lý bài viết |

### 7.4 Domain Events

| Event | Mô tả | Module nhận |
|-------|--------|------------|
| `TicketCreatedEvent` | Ticket mới | **Real-time: nảy số dashboard Support** + auto-assign |
| `TicketAssignedEvent` | Ticket được gán | Module 4 (Notification cho agent) |
| `TicketEscalatedEvent` | Ticket leo thang | Module 4 (Real-time notify manager) |
| `TicketResolvedEvent` | Ticket giải quyết | Module 3 (Update health score), Schedule NPS survey |
| `TicketClosedEvent` | Ticket đóng | Schedule CSAT survey |
| `UpsellIdentifiedEvent` | Cơ hội upsell phát hiện | Module 4 (Notify CSM) |
| `UpsellAcceptedEvent` | Upsell được chấp nhận | Module 2 (Create Deal) |
| `SurveyRespondedEvent` | KH trả lời survey | Module 3 (Update health score), Alert nếu NPS thấp |
| `SLABreachWarningEvent` | Sắp breach SLA | **Real-time alert cho agent + manager** |

### 7.5 API Endpoints

| Method | Endpoint | Mô tả |
|--------|----------|--------|
| POST | `/api/support/tickets` | Tạo ticket |
| GET | `/api/support/tickets` | Danh sách (filter: status, priority, assignee, customer, SLA) |
| GET | `/api/support/tickets/{id}` | Chi tiết ticket |
| PUT | `/api/support/tickets/{id}` | Cập nhật ticket |
| PUT | `/api/support/tickets/{id}/assign` | Gán ticket |
| POST | `/api/support/tickets/{id}/messages` | Reply ticket |
| PUT | `/api/support/tickets/{id}/resolve` | Resolve |
| PUT | `/api/support/tickets/{id}/close` | Close |
| PUT | `/api/support/tickets/{id}/reopen` | Reopen |
| PUT | `/api/support/tickets/{id}/escalate` | Escalate |
| GET | `/api/support/tickets/customer/{customerId}` | Tickets của KH |
| GET | `/api/support/dashboard` | Support dashboard (real-time) |
| GET | `/api/support/sla` | Danh sách SLA |
| POST | `/api/support/sla` | Tạo SLA |
| PUT | `/api/support/sla/{id}` | Cập nhật SLA |
| POST | `/api/success/upsell` | Tạo upsell opportunity |
| GET | `/api/success/upsell` | Danh sách upsell (filter: status, customer) |
| PUT | `/api/success/upsell/{id}/propose` | Đề xuất cho KH |
| PUT | `/api/success/upsell/{id}/accept` | KH chấp nhận |
| POST | `/api/success/upsell/{id}/convert-to-deal` | Convert sang Deal |
| GET | `/api/success/surveys` | Kết quả survey |
| POST | `/api/success/surveys/{id}/respond` | Ghi nhận phản hồi |
| GET | `/api/success/surveys/nps-summary` | NPS summary (Promoter/Passive/Detractor %) |
| GET | `/api/support/knowledge-base` | Danh sách bài viết (search, filter) |
| GET | `/api/support/knowledge-base/{id}` | Chi tiết bài viết |
| POST | `/api/support/knowledge-base` | Tạo bài viết |
| PUT | `/api/support/knowledge-base/{id}` | Cập nhật bài viết |

---

## 8. REAL-TIME ARCHITECTURE

### 8.1 Công nghệ: SignalR (WebSocket)

SignalR cho phép server push dữ liệu xuống client ngay lập tức mà không cần client polling.

### 8.2 Tổng hợp SignalR Hubs

| Hub | URL | Chức năng | Ai kết nối |
|-----|-----|-----------|-----------|
| `NotificationHub` | `/hubs/notifications` | Push notification cá nhân, badge count | Mọi user đã login |
| `DashboardHub` | `/hubs/dashboard` | Cập nhật số liệu dashboard real-time | Manager / Admin |
| `SupportHub` | `/hubs/support` | Live ticket counter, SLA alerts | Support team |
| `PipelineHub` | `/hubs/pipeline` | Kanban board real-time sync | Sales team |
| `ActivityFeedHub` | `/hubs/activity-feed` | Live activity stream | Mọi user |

### 8.3 Chi tiết từng Hub

#### NotificationHub (`/hubs/notifications`)

**Server → Client Methods:**

| Method | Payload | Khi nào |
|--------|---------|---------|
| `ReceiveNotification` | `{ id, type, title, message, actionUrl, createdAt }` | Có notification mới |
| `UpdateUnreadCount` | `{ count: number }` | Sau mỗi notification mới hoặc mark as read |

**Client → Server Methods:**

| Method | Payload | Mô tả |
|--------|---------|-------|
| `MarkAsRead` | `{ notificationId }` | Đánh dấu đã đọc |

**Group:** Mỗi user join group = `user_{userId}`

#### DashboardHub (`/hubs/dashboard`)

**Server → Client Methods:**

| Method | Payload | Khi nào |
|--------|---------|---------|
| `RevenueUpdated` | `{ totalRevenue, monthRevenue, dealTitle, dealValue }` | **Deal Won** → Sếp thấy nhảy số |
| `DealCountUpdated` | `{ totalDeals, wonDeals, lostDeals, openDeals }` | Deal status thay đổi |
| `CustomerCountUpdated` | `{ totalCustomers, newThisMonth, churnRate }` | Customer mới / churn |
| `TicketCountUpdated` | `{ openTickets, resolvedToday, avgResponseTime }` | Ticket status thay đổi |

**Group:** `dashboard_managers`

#### SupportHub (`/hubs/support`)

**Server → Client Methods:**

| Method | Payload | Khi nào |
|--------|---------|---------|
| `NewTicketReceived` | `{ ticketId, ticketNumber, subject, priority, customerName }` | **Ticket mới tạo** → nảy số |
| `TicketCountUpdated` | `{ new, open, pending, resolved, total }` | Bất kỳ ticket status change |
| `SLABreachWarning` | `{ ticketId, ticketNumber, breachType, timeRemaining }` | Sắp breach SLA |
| `TicketAssigned` | `{ ticketId, ticketNumber, assignedTo }` | Ticket được gán |

**Group:** `support_team`

#### PipelineHub (`/hubs/pipeline`)

**Server → Client Methods:**

| Method | Payload | Khi nào |
|--------|---------|---------|
| `DealMoved` | `{ dealId, fromStageId, toStageId, movedBy }` | Deal chuyển stage (Kanban sync) |
| `DealCreated` | `{ deal }` | Deal mới |
| `DealWon` | `{ dealId, title, value }` | Deal Won |
| `DealLost` | `{ dealId, title, reason }` | Deal Lost |

**Group:** `pipeline_{pipelineId}`

### 8.4 Flow minh hoạ: 3 kịch bản Real-time chính

#### Kịch bản 1: Sếp gán việc → Nhân viên nhận thông báo ngay

```
[Sếp]                    [API Server]              [SignalR]              [Nhân viên]
  │                           │                        │                       │
  │ POST /api/activities/tasks│                        │                       │
  │  { assignedTo: "NV_01",  │                        │                       │
  │    subject: "Gọi KH X" } │                        │                       │
  │ ─────────────────────────>│                        │                       │
  │                           │ 1. Create Task         │                       │
  │                           │ 2. Create Notification │                       │
  │                           │ 3. Raise TaskAssigned  │                       │
  │                           │    Event               │                       │
  │                           │───────────────────────>│                       │
  │                           │                        │ ReceiveNotification   │
  │                           │                        │  to group user_NV_01  │
  │                           │                        │──────────────────────>│
  │                           │                        │ UpdateUnreadCount     │
  │                           │                        │──────────────────────>│
  │   200 OK                  │                        │                       │ 🔔 "Bạn được gán
  │ <─────────────────────────│                        │                       │     task: Gọi KH X"
```

#### Kịch bản 2: Khách hàng gửi Ticket → Support nảy số ngay

```
[Khách hàng]              [API Server]              [SignalR]              [Support Team]
  │                           │                        │                       │
  │ POST /api/support/tickets │                        │                       │
  │  { subject: "Lỗi app",   │                        │                       │
  │    priority: "High" }     │                        │                       │
  │ ─────────────────────────>│                        │                       │
  │                           │ 1. Create Ticket       │                       │
  │                           │    (TKT-20260042)      │                       │
  │                           │ 2. Auto-assign (agent) │                       │
  │                           │ 3. Raise TicketCreated │                       │
  │                           │    Event               │                       │
  │                           │───────────────────────>│                       │
  │                           │                        │ NewTicketReceived     │
  │                           │                        │  to group support_team│
  │                           │                        │──────────────────────>│
  │                           │                        │ TicketCountUpdated    │
  │                           │                        │  { new: 5, open: 12 }│
  │                           │                        │──────────────────────>│
  │   201 Created             │                        │                       │ 📢 Ticket count
  │ <─────────────────────────│                        │                       │    nảy từ 4 → 5
```

#### Kịch bản 3: Sale kéo Deal sang "Won" → Dashboard Sếp nhảy số

```
[Sale]                    [API Server]              [SignalR]              [Sếp - Dashboard]
  │                           │                        │                       │
  │ POST /api/sales/deals/    │                        │                       │
  │   {dealId}/win            │                        │                       │
  │ ─────────────────────────>│                        │                       │
  │                           │ 1. Deal.Status = Won   │                       │
  │                           │ 2. ActualCloseDate=now │                       │
  │                           │ 3. Update Customer     │                       │
  │                           │    .TotalRevenue       │                       │
  │                           │ 4. Raise DealWonEvent  │                       │
  │                           │───────────────────────>│                       │
  │                           │                        │ RevenueUpdated        │
  │                           │                        │  { totalRevenue:      │
  │                           │                        │    2,500,000,000,     │
  │                           │                        │    dealTitle: "...",  │
  │                           │                        │    dealValue:         │
  │                           │                        │    500,000,000 }      │
  │                           │                        │──────────────────────>│
  │                           │                        │ DealCountUpdated      │
  │                           │                        │──────────────────────>│
  │   200 OK                  │                        │                       │ 💰 Doanh thu nhảy
  │ <─────────────────────────│                        │                       │    2.0B → 2.5B
  │                           │                        │                       │
  │                           │ 5. Create Upsell       │                       │
  │                           │    Opportunity (Mod 5) │                       │
```

---

## 9. DATABASE SCHEMA

### 9.1 Tổ chức Database: 1 Database, Schema-per-Module

| Schema | Module | Bảng chính |
|--------|--------|-----------|
| `marketing` | Module 1 | campaigns, campaign_channels, leads, lead_scores, lead_activities, web_forms |
| `sales` | Module 2 | pipelines, pipeline_stages, deals, deal_products, deal_stage_history, products, quotations, quotation_items |
| `customer` | Module 3 | customers, contacts, customer_segments, customer_segment_members, customer_timeline, customer_notes, customer_tags |
| `activities` | Module 4 | activities, tasks, meetings, meeting_attendees, call_logs, email_logs, comments, notifications, attachments |
| `support` | Module 5 | tickets, ticket_messages, slas, upsell_opportunities, customer_surveys, knowledge_base_articles |
| `identity` | Auth/User | users, roles, user_roles, permissions, role_permissions, refresh_tokens |

### 9.2 Entity Relationship tổng quan (Cross-module references)

```
┌──────────────────────┐
│   identity.users     │◄──────────────────────────────────────────────────┐
│   (UserId)           │◄────────────────────────────────────┐             │
└──────────┬───────────┘                                     │             │
           │ FK: AssignedTo, OwnerId, CreatedBy              │             │
           ▼                                                 │             │
┌──────────────────────┐    LeadConvertedEvent    ┌─────────────────────┐  │
│  marketing.leads     │─────────────────────────>│  customer.customers │  │
│  (LeadId)            │                          │  (CustomerId)       │  │
└──────────┬───────────┘                          └────────┬────────────┘  │
           │ LeadConvertedEvent                            │               │
           ▼                                               │ FK            │
┌──────────────────────┐    DealWonEvent (revenue)         │               │
│   sales.deals        │──────────────────────────────────>│               │
│   (DealId)           │                                   │               │
└──────────┬───────────┘                                   │               │
           │ DealWonEvent                                  │               │
           ▼                                               │               │
┌──────────────────────┐    TicketResolved (health)        │               │
│  support.tickets     │──────────────────────────────────>│               │
│  (TicketId)          │                                                   │
└──────────────────────┘                                                   │
                                                                           │
┌──────────────────────┐                                                   │
│ activities.activities│───────────────────────────────────────────────────>│
│ activities.tasks     │  FK: AssignedTo, AssignedBy, OwnerId              │
│ activities.notifs    │  FK: UserId                                        │
└──────────────────────┘
```

### 9.3 Indexes đề xuất (Performance)

| Table | Index | Loại | Lý do |
|-------|-------|------|-------|
| leads | (Status, Score) | Composite | Filter lead theo status + score |
| leads | (AssignedTo) | Single | Leads của nhân viên |
| leads | (Email) | Unique | Duplicate check |
| deals | (PipelineId, CurrentStageId) | Composite | Kanban board query |
| deals | (OwnerId, Status) | Composite | Deals của sale |
| deals | (ExpectedCloseDate) | Single | Forecast query |
| customers | (Email) | Unique | Duplicate check |
| customers | (LifecycleStage, HealthScore) | Composite | Filter + dashboard |
| customers | (Name) | GIN/Full-text | Search |
| tickets | (Status, Priority) | Composite | Dashboard query |
| tickets | (AssignedTo, Status) | Composite | Agent's tickets |
| tickets | (CustomerId) | Single | Customer's tickets |
| notifications | (UserId, IsRead, CreatedAt) | Composite | Notification list |
| activities | (RelatedEntityType, RelatedEntityId) | Composite | Timeline query |
| customer_timeline | (CustomerId, OccurredAt DESC) | Composite | 360° view |

---

## 10. PHÂN QUYỀN (RBAC)

### 10.1 Roles

| Role | Code | Mô tả |
|------|------|--------|
| System Admin | `admin` | Toàn quyền quản trị hệ thống |
| Business Owner | `business_owner` | Xem toàn bộ báo cáo, tổng quan (View-only) |
| Manager | `manager` | Quản lý cấp trung (Marketing, Sales, Support), có quyền assign việc và quản lý team |
| Specialist | `specialist` | Nhân viên chuyên môn (Sales, Marketing), thực hiện các tác vụ tạo/sửa đổi |
| Staff | `staff` | Nhân viên nội bộ (back-office), xem thông tin cơ bản và tương tác nội bộ |
| Support Agent | `support_agent` | Nhân viên hỗ trợ khách hàng, xử lý tickets và knowledge base |
| Customer | `customer` | Khách hàng đã mua hàng (có Deal Won) |
| Lead | `lead` | Khách hàng tiềm năng đã đăng ký |
| Guest | `guest` | Người dùng chưa đăng nhập, thao tác self-service |

### 10.2 Permission Matrix (Internal Roles)

| Permission | System Admin | Business Owner | Manager | Specialist | Staff | Support Agent |
|-----------|-------|---------|-----------|-----------|---------|-----------|
| **Marketing** | | | | | | |
| Campaign.Create | ✅ | | ✅ | | | |
| Campaign.Update | ✅ | | ✅ | | | |
| Campaign.View | ✅ | ✅ | ✅ | ✅ | ✅ | |
| Lead.Create | ✅ | | ✅ | ✅ | | |
| Lead.ViewAll | ✅ | ✅ | ✅ | | ✅ | |
| Lead.ViewOwn | ✅ | | ✅ | ✅ | | |
| Lead.Assign | ✅ | | ✅ | | | |
| Lead.Convert | ✅ | | ✅ | ✅ | | |
| **Sales** | | | | | | |
| Pipeline.Manage | ✅ | | ✅ | | | |
| Deal.Create | ✅ | | ✅ | ✅ | | |
| Deal.ViewAll | ✅ | ✅ | ✅ | | ✅ | |
| Deal.ViewOwn | ✅ | | ✅ | ✅ | | |
| Deal.Move | ✅ | | ✅ | ✅ | | |
| Deal.Win/Lose | ✅ | | ✅ | ✅ | | |
| Quotation.Manage | ✅ | | ✅ | ✅ | | |
| Sales.Dashboard | ✅ | ✅ | ✅ | | | |
| **Customer** | | | | | | |
| Customer.Create | ✅ | | ✅ | ✅ | | |
| Customer.ViewAll | ✅ | ✅ | ✅ | | ✅ | ✅ |
| Customer.ViewOwn | ✅ | | ✅ | ✅ | | ✅ |
| Customer.Update | ✅ | | ✅ | ✅ | | |
| Customer.Merge | ✅ | | ✅ | | | |
| Customer.360View | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Activities** | | | | | | |
| Task.Assign | ✅ | | ✅ | | | |
| Task.ViewTeam | ✅ | ✅ | ✅ | | | |
| Activity.Create | ✅ | | ✅ | ✅ | ✅ | ✅ |
| Comment.Create | ✅ | | ✅ | ✅ | ✅ | ✅ |
| **Support** | | | | | | |
| Ticket.ViewAll | ✅ | ✅ | ✅ | | ✅ | ✅ |
| Ticket.ViewAssigned | ✅ | | ✅ | | | ✅ |
| Ticket.Assign | ✅ | | ✅ | | | |
| Ticket.Reply | ✅ | | ✅ | | | ✅ |
| Ticket.Resolve | ✅ | | ✅ | | | ✅ |
| Ticket.Escalate | ✅ | | ✅ | | | ✅ |
| SLA.Manage | ✅ | | ✅ | | | |
| Support.Dashboard | ✅ | ✅ | ✅ | | | |
| **Customer Success** | | | | | | |
| Upsell.Manage | ✅ | | ✅ | | | |
| Survey.Manage | ✅ | | ✅ | | | |
| KnowledgeBase.Manage | ✅ | | ✅ | | | ✅ |
| KnowledgeBase.View | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

### 10.3 Authentication Flow

```
[User]                       [API]                    [JWT Service]
  │ POST /api/auth/login      │                            │
  │  { email, password }      │                            │
  │──────────────────────────>│                            │
  │                           │ Validate credentials       │
  │                           │───────────────────────────>│
  │                           │                            │ Generate:
  │                           │                            │ - Access Token (15min)
  │                           │                            │ - Refresh Token (7 days)
  │                           │<───────────────────────────│
  │  { accessToken,           │                            │
  │    refreshToken }         │                            │
  │<──────────────────────────│                            │
  │                           │                            │
  │ GET /api/sales/deals      │                            │
  │ Header: Bearer {token}    │                            │
  │──────────────────────────>│                            │
  │                           │ Validate token + check     │
  │                           │ role permissions            │
  │  200 OK / 403 Forbidden   │                            │
  │<──────────────────────────│                            │
```

---

## 11. LUỒNG SỰ KIỆN LIÊN MODULE

### 11.1 Full Journey: Lead → Customer → Loyal Customer

```
╔═══════════════════════════════════════════════════════════════════════════════════╗
║                        VÒNG ĐỜI KHÁCH HÀNG (Full Journey)                      ║
╠═══════════════════════════════════════════════════════════════════════════════════╣
║                                                                                 ║
║  ┌─────────────────────────────────────────────────────────────────────────┐     ║
║  │ PHASE 1: ACQUISITION (Thu hút)                              [Module 1] │     ║
║  │                                                                        │     ║
║  │  Campaign Created → Campaign Active → Leads Generated                  │     ║
║  │       │                                      │                         │     ║
║  │       │                                      ▼                         │     ║
║  │       │                              Lead Scoring (auto)               │     ║
║  │       │                                      │                         │     ║
║  │       │                              Score ≥ 80?                       │     ║
║  │       │                              YES → Qualified                   │     ║
║  │       │                                      │                         │     ║
║  │       │                              Lead Assigned to Specialist        │     ║
║  │       │                                      │                         │     ║
║  └───────│──────────────────────────────────────│─────────────────────────┘     ║
║          │                                      │                               ║
║          │              LeadConvertedEvent       │                               ║
║          │                                      ▼                               ║
║  ┌───────│────────────────────────────────────────────────────────────────┐     ║
║  │ PHASE 2: CONVERSION (Chuyển đổi)                           [Module 2] │     ║
║  │       │                                                               │     ║
║  │       │    Deal Created ← (from Lead)                                 │     ║
║  │       │         │                                                     │     ║
║  │       │         ▼                                                     │     ║
║  │       │    Qualification → Needs Analysis → Proposal → Negotiation    │     ║
║  │       │                                                      │        │     ║
║  │       │                                              Won? ◄──┘        │     ║
║  │       │                                              │    │           │     ║
║  │       │                                             YES   NO → Lost   │     ║
║  │       │                                              │                │     ║
║  └───────│──────────────────────────────────────────────│────────────────┘     ║
║          │                                              │                       ║
║          │                          DealWonEvent        │                       ║
║          │                                              ▼                       ║
║  ┌───────│──────────────────────────────────────────────────────────────┐      ║
║  │ PHASE 3: ONBOARDING (Khai thác)                         [Module 3]  │      ║
║  │       │                                                             │      ║
║  │       │    Customer Created (LifecycleStage = Customer)             │      ║
║  │       │    TotalRevenue updated                                     │      ║
║  │       │    HealthScore calculated                                   │      ║
║  │       │    360° Timeline started                                    │      ║
║  │       │         │                                                   │      ║
║  └───────│─────────│───────────────────────────────────────────────────┘      ║
║          │         │                                                          ║
║          │         ▼                                                          ║
║  ┌───────│─────────────────────────────────────────────────────────────┐      ║
║  │ PHASE 4: RETENTION (Giữ chân)                           [Module 5]  │      ║
║  │       │                                                             │      ║
║  │       │    Support Tickets → Resolve → NPS Survey                   │      ║
║  │       │    Upsell Opportunities identified                          │      ║
║  │       │         │                                                   │      ║
║  │       │         ▼                                                   │      ║
║  │       │    Upsell Accepted → New Deal (back to Module 2)            │      ║
║  │       │                                                             │      ║
║  └───────│─────────────────────────────────────────────────────────────┘      ║
║          │                                                                    ║
║          │    HealthScore ≥ 80 + NPS ≥ 8 + Upsell Won                        ║
║          │                                                                    ║
║          ▼                                                                    ║
║  ┌────────────────────────────────────────────────────────────────────┐       ║
║  │ PHASE 5: LOYALTY (Trung thành)                          [Module 3] │       ║
║  │                                                                    │       ║
║  │    LifecycleStage = LoyalCustomer  🌟                              │       ║
║  │    VIP treatment, priority support, exclusive offers               │       ║
║  │                                                                    │       ║
║  │    ⚠️ Nếu HealthScore < 50 → Downgrade về Customer                │       ║
║  │    ⚠️ Nếu HealthScore < 30 (30 ngày) → Churned                   │       ║
║  │       → Trigger Win-back Campaign (Module 1) → Quay lại Phase 1   │       ║
║  │                                                                    │       ║
║  └────────────────────────────────────────────────────────────────────┘       ║
║                                                                               ║
╚═══════════════════════════════════════════════════════════════════════════════╝

    [Module 4: Activities & Collaboration xuyên suốt mọi phase]
    → Task assignment, notifications, comments, meetings, call logs
    → Real-time notifications tại MỌI bước chuyển đổi
```

### 11.2 Event Matrix (Module gửi → Module nhận)

| Event | Nguồn | → Module 1 | → Module 2 | → Module 3 | → Module 4 | → Module 5 |
|-------|-------|-----------|-----------|-----------|-----------|-----------|
| LeadCreatedEvent | M1 | | | | ✅ Notify | |
| LeadQualifiedEvent | M1 | | | | ✅ Notify Mgr | |
| LeadConvertedEvent | M1 | | ✅ Create Deal | ✅ Create Customer | ✅ Notify | |
| DealStageChangedEvent | M2 | | | | ✅ Real-time Kanban | |
| DealWonEvent | M2 | | | ✅ Update Revenue | ✅ Real-time Dashboard | ✅ Create Upsell |
| DealLostEvent | M2 | ✅ Follow-up | | | ✅ Notify | |
| CustomerCreatedEvent | M3 | | | | ✅ Log Timeline | |
| CustomerChurnedEvent | M3 | ✅ Win-back | | | ✅ Notify | |
| CustomerHealthChangedEvent | M3 | | | | ✅ Alert | ✅ Check Upsell |
| TaskAssignedEvent | M4 | | | | | |
| TicketCreatedEvent | M5 | | | | ✅ Real-time Counter | |
| TicketResolvedEvent | M5 | | | ✅ Update Health | ✅ Log Timeline | |
| UpsellAcceptedEvent | M5 | | ✅ Create Deal | | ✅ Notify | |
| SurveyRespondedEvent | M5 | | | ✅ Update Health | ✅ Alert if low | |
| SLABreachWarningEvent | M5 | | | | ✅ Real-time Alert | |

---

## 12. GỢI Ý CÔNG NGHỆ & TRIỂN KHAI

### 12.1 Thứ tự triển khai đề xuất

| Sprint | Module | Lý do |
|--------|--------|-------|
| 1-2 | **BuildingBlocks** + **Identity/Auth** | Nền tảng: Base entity, CQRS, JWT, RBAC |
| 3-4 | **Module 3: Customer Core** | Trái tim hệ thống, mọi module phụ thuộc |
| 5-6 | **Module 4: Activities** | Cross-cutting: Notification (SignalR), Task, Comment |
| 7-8 | **Module 1: Marketing & Lead** | Đầu phễu: Campaign, Lead, Lead Scoring |
| 9-11 | **Module 2: Sales Pipeline** | Giữa phễu: Deal, Pipeline, Kanban, Quotation |
| 12-14 | **Module 5: Customer Success** | Cuối phễu: Ticket, SLA, Upsell, NPS |
| 15-16 | **Integration & Polish** | Cross-module events, Dashboard tổng hợp, Testing |

### 12.2 Công nghệ chi tiết

| Thành phần | Lựa chọn | Lý do |
|------------|----------|-------|
| Runtime | .NET 8 LTS | Stable, long-term support |
| API Framework | ASP.NET Core Minimal API hoặc Controllers | Tuỳ team preference |
| CQRS | MediatR 12+ | Tách Command/Query, pipeline behaviors |
| Validation | FluentValidation | Declarative, testable |
| ORM | EF Core 8 | Code-first, migration support |
| Database | PostgreSQL 16 | Free, JSON support, full-text search |
| Real-time | SignalR | Native .NET, WebSocket + fallback |
| Caching | Redis (StackExchange.Redis) | Cache + Pub/Sub cho cross-module events |
| Auth | ASP.NET Core Identity + JWT | Built-in, mature |
| Logging | Serilog + Seq | Structured logging |
| API Docs | Swagger / Scalar | Auto-generated API documentation |
| Testing | xUnit + Moq + FluentAssertions | Standard .NET testing stack |
| File Storage | Azure Blob / MinIO / Local | Attachments storage |

### 12.3 Non-functional Requirements

| Yêu cầu | Mục tiêu |
|----------|----------|
| Response Time (API) | < 200ms (p95) cho CRUD operations |
| Real-time Latency | < 500ms từ event đến client nhận |
| Concurrent Users | 100-500 users đồng thời |
| Data Retention | Giữ toàn bộ lịch sử (audit trail) |
| Availability | 99.5% uptime |
| Security | OWASP Top 10 compliance, data encryption at rest & transit |

---

## PHỤ LỤC

### A. Glossary (Thuật ngữ)

| Thuật ngữ | Giải thích |
|-----------|-----------|
| Guest | Người dùng chưa đăng nhập, truy cập tài nguyên công khai (WebForm, Knowledge Base) |
| Lead | Khách hàng tiềm năng, chưa mua hàng. Cũng là actor có thể xem trạng thái của mình qua portal |
| Customer | Khách hàng đã mua hàng (có Deal Won). Là actor có thể tạo Ticket, trả lời Survey qua portal |
| Specialist | Nhân viên chuyên môn (Sales Rep, Marketing Executive) xử lý leads, deals, activities |
| Manager | Quản lý cấp trung, gán việc, xem dashboard team, phê duyệt |
| Staff | Nhân viên nội bộ back-office, quyền hạn cơ bản |
| Business Owner | Chủ doanh nghiệp / Giám đốc, chủ yếu xem dashboard và reports |
| Support Agent | Nhân viên hỗ trợ khách hàng, xử lý tickets |
| System Admin | Quản trị viên hệ thống, toàn quyền |
| Loyal Customer | Khách hàng trung thành (HealthScore cao + NPS cao + mua thêm) |
| Deal | Cơ hội bán hàng, có giá trị tiền |
| Pipeline | Quy trình bán hàng gồm nhiều giai đoạn |
| Ticket | Yêu cầu hỗ trợ từ khách hàng |
| SLA | Cam kết thời gian phản hồi/giải quyết |
| Upsell | Bán thêm sản phẩm/dịch vụ cho KH hiện tại |
| Cross-sell | Bán chéo sản phẩm khác cho KH hiện tại |
| NPS | Net Promoter Score - Chỉ số đo lường sự hài lòng (0-10) |
| CSAT | Customer Satisfaction Score - Đánh giá hài lòng (1-5) |
| Health Score | Điểm sức khoẻ khách hàng (0-100) |
| 360° View | Cái nhìn toàn diện về khách hàng từ mọi module |
| Churn | Khách hàng rời bỏ / ngừng sử dụng |
| Bounded Context | Ranh giới logic của một module trong DDD |

### B. Enum Values Reference

**User.Role:** Guest, Lead, Customer, Specialist, Manager, Staff, BusinessOwner, SupportAgent, Admin  
**Lead.Source:** Web, Referral, Campaign, ColdCall, Social, Event
**Lead.Status:** New, Contacted, Qualified, Unqualified, Converted
**Campaign.Type:** Email, SMS, Social, Event, Mixed
**Campaign.Status:** Draft, Active, Paused, Completed
**Deal.Status:** Open, Won, Lost
**Customer.Type:** Individual, Company
**Customer.LifecycleStage:** Lead, Customer, LoyalCustomer
**Customer.Status:** Active, Inactive, Churned
**Customer.CompanySize:** SMB, MidMarket, Enterprise
**Ticket.Status:** New, Open, Pending, Resolved, Closed, Reopened
**Ticket.Priority:** Low, Medium, High, Critical
**Ticket.Category:** Bug, Question, FeatureRequest, Complaint, Other
**Activity.Type:** Call, Email, Meeting, Task, Note
**Activity.Status:** Planned, InProgress, Completed, Cancelled
**Activity.Priority:** Low, Medium, High, Urgent
**Notification.Type:** TaskAssigned, TicketNew, DealWon, Mention, Reminder, SLABreach
**UpsellOpportunity.Type:** Upsell, CrossSell, Renewal
**UpsellOpportunity.Status:** Identified, Proposed, Accepted, Rejected, Converted
**Survey.Type:** NPS, CSAT
**Quotation.Status:** Draft, Sent, Accepted, Rejected, Expired

---

> 📝 **Ghi chú:** Tài liệu này là bản phân tích thiết kế hệ thống, mô tả chi tiết mọi khía cạnh cần thiết cho việc triển khai. Khi bắt tay vào code, tuân theo thứ tự triển khai ở mục 12.1.


# CRM SYSTEM - SYSTEM ANALYSIS & DESIGN

> **Project:** CRM application for end-to-end customer lifecycle management  
> **Scope:** Marketing -> Sales -> Customer Success  
> **Core problem:** Lead -> Customer -> Loyal Customer  
> **Created on:** 09/03/2026  
> **Version:** 1.0

---

## TABLE OF CONTENTS

1. [System Overview](#1-system-overview)
2. [Overall Architecture](#2-overall-architecture)
3. [Module 1: Marketing & Lead](#3-module-1-marketing--lead)
4. [Module 2: Sales Pipeline](#4-module-2-sales-pipeline)
5. [Module 3: Customer Core](#5-module-3-customer-core)
6. [Module 4: Activities & Collaboration](#6-module-4-activities--collaboration)
7. [Module 5: Customer Success](#7-module-5-customer-success)
8. [Real-time Architecture](#8-real-time-architecture)
9. [Database Schema](#9-database-schema)
10. [Authorization (RBAC)](#10-authorization-rbac)
11. [Cross-Module Event Flows](#11-cross-module-event-flows)
12. [Technology & Deployment Recommendations](#12-technology--deployment-recommendations)

---

## 1. SYSTEM OVERVIEW

### 1.1 Objectives

Build a CRM application that manages the **entire customer lifecycle**:

```
Marketing (Campaign) --> Sales --> Support / Upsell
```

Solve the conversion journey: **Lead -> Customer -> Loyal Customer**

### 1.2 Actors (System Roles)

The CRM system has **9 primary actors**:

| # | Actor | Code | Description | Authentication |
|---|-------|------|-------------|----------------|
| 1 | **Guest** | `guest` | Unauthenticated user. Can view landing pages, submit lead capture web forms, and view public Knowledge Base content | Not required |
| 2 | **Lead** | `lead` | Potential customer registered via WebForm/Campaign. Can track own request status and update contact information | Self-service portal |
| 3 | **Customer** | `customer` | Paying customer (has at least one Won Deal). Can create tickets, view ticket history, answer surveys (NPS/CSAT), read Knowledge Base, and view quotations | Portal login |
| 4 | **Specialist** | `specialist` | Specialized staff (Sales Rep, Marketing Executive). Handles assigned leads, deals, and activities. Creates quotations and logs calls/emails | JWT Auth |
| 5 | **Manager** | `manager` | Mid-level manager (Marketing Manager, Sales Manager, Support Manager, CSM). Assigns work, monitors team dashboards, manages pipeline/campaign/SLA, approves actions | JWT Auth |
| 6 | **Staff** | `staff` | Internal back-office staff. Can view customer information, create activities, comment, and view basic reports | JWT Auth |
| 7 | **Business Owner** | `business_owner` | Business owner / director. Sees all real-time dashboards, revenue reports, churn rate, sales forecast. View-all access but no direct operational actions | JWT Auth |
| 8 | **Support Agent** | `support_agent` | Customer support specialist. Handles assigned tickets, replies, resolves/escalates, and manages Knowledge Base | JWT Auth |
| 9 | **System Admin** | `admin` | System administrator. Full control: users, roles, SLA configuration, pipeline setup, system settings | JWT Auth |

**Role hierarchy:**

```
                    +--------------+
                    | System Admin |  <- Full access
                    +------+-------+
                           |
              +------------+------------+
              v            v            v
     +---------------+ +---------+ +---------------+
     |Business Owner | | Manager | |Support Agent  |
     | (View-only)   | |(CRUD +  | |(Ticket ops)   |
     +---------------+ | Assign) | +---------------+
                       +----+-----+
                            |
                   +--------+--------+
                   v        v        v
            +------------+ +-----+ +----------+
            | Specialist | |Staff| | Customer |
            |(Lead/Deal  | |(RO +| |(Portal)  |
            | operations)| |basic| +----------+
            +------------+ +-----+
                                     +------+
                            +--------| Lead | (Self-service)
                            |        +------+
                            v
                        +-------+
                        | Guest | (Public access)
                        +-------+
```

### 1.3 Core Requirement: Real-time

| # | Scenario | Expected behavior |
|---|----------|-------------------|
| 1 | Manager assigns a task to a staff member | Staff member receives an **instant notification** |
| 2 | Customer submits a ticket | Support screen **updates new ticket count immediately** |
| 3 | Sales moves a deal to the "Won" column | Executive dashboard **updates revenue instantly** |

### 1.4 Five-Module Summary

| Module | Name | Role |
|--------|------|------|
| 1 | Marketing & Lead | Manage campaigns, capture and score leads |
| 2 | Sales Pipeline | Manage Kanban-style sales process, quotations, and deals |
| 3 | Customer Core | Centralized customer data, 360 view, health score |
| 4 | Activities & Collaboration | Activities, tasks, notifications, comments |
| 5 | Customer Success | Ticketing support, SLA, upsell, NPS survey |

---

## 2. OVERALL ARCHITECTURE

### 2.1 Proposed architecture: Modular Monolith + Clean Architecture

**Why Modular Monolith instead of Microservices:**

- Small team (course project), avoid over-engineering.
- Simpler deployment (single artifact).
- Still keeps clear module boundaries (bounded contexts).
- Can be split into microservices later if scale is needed.

### 2.2 Solution structure

```
CRM-Solution/
|-- src/
|   |-- BuildingBlocks/                    # Shared Kernel
|   |   |-- BuildingBlocks.Domain/         # Base Entity, Value Object, Domain Event interface
|   |   |-- BuildingBlocks.Application/    # CQRS interfaces, Pagination, Result pattern
|   |   |-- BuildingBlocks.Infrastructure/ # EF Core base, Redis, SignalR abstractions
|   |   `-- BuildingBlocks.Presentation/   # Shared API conventions, middleware
|   |
|   |-- Modules/
|   |   |-- Marketing/                     # Module 1
|   |   |   |-- Marketing.Domain/
|   |   |   |-- Marketing.Application/
|   |   |   |-- Marketing.Infrastructure/
|   |   |   `-- Marketing.Presentation/
|   |   |
|   |   |-- Sales/                         # Module 2
|   |   |   |-- Sales.Domain/
|   |   |   |-- Sales.Application/
|   |   |   |-- Sales.Infrastructure/
|   |   |   `-- Sales.Presentation/
|   |   |
|   |   |-- CustomerCore/                  # Module 3
|   |   |   |-- CustomerCore.Domain/
|   |   |   |-- CustomerCore.Application/
|   |   |   |-- CustomerCore.Infrastructure/
|   |   |   `-- CustomerCore.Presentation/
|   |   |
|   |   |-- Activities/                    # Module 4
|   |   |   |-- Activities.Domain/
|   |   |   |-- Activities.Application/
|   |   |   |-- Activities.Infrastructure/
|   |   |   `-- Activities.Presentation/
|   |   |
|   |   `-- CustomerSuccess/               # Module 5
|   |       |-- CustomerSuccess.Domain/
|   |       |-- CustomerSuccess.Application/
|   |       |-- CustomerSuccess.Infrastructure/
|   |       `-- CustomerSuccess.Presentation/
|   |
|   `-- API/                               # API Host
|       `-- CRM.API/                       # Startup, DI registration, SignalR hubs
|
|-- tests/
|   |-- UnitTests/
|   `-- IntegrationTests/
|
`-- docs/                                  # System documentation (this file)
```

### 2.3 Each module follows 4-layer Clean Architecture

```
+---------------------------------+
|         Presentation            |  <- Controllers, API Endpoints
+---------------------------------+
|         Application             |  <- Use Cases (Commands, Queries, Handlers)
+---------------------------------+
|           Domain                |  <- Entities, Value Objects, Domain Events, Business Rules
+---------------------------------+
|        Infrastructure           |  <- EF DbContext, Repositories, External Services
+---------------------------------+
```

### 2.4 Recommended tech stack

| Component | Technology |
|-----------|------------|
| Backend | .NET 8, ASP.NET Core Web API |
| Pattern | CQRS (MediatR), Domain Events |
| Validation | FluentValidation |
| Real-time | SignalR (WebSocket) |
| Database | PostgreSQL or SQL Server |
| ORM | Entity Framework Core 8 |
| Caching / Pub-Sub | Redis |
| Authentication | JWT + Refresh Token |
| Authorization | Role-based Access Control (RBAC) |
| Frontend (optional) | React or Blazor |

---

## 3. MODULE 1: MARKETING & LEAD

**Bounded Context:** `marketing`  
**DB Schema:** `marketing.*`

### 3.1 Domain Entities

#### 3.1.1 Campaign

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Name | string (200) | Campaign name |
| Description | string (2000) | Description |
| Type | Enum | Email, SMS, Social, Event, Mixed |
| Status | Enum | Draft, Active, Paused, Completed |
| Budget | decimal | Planned budget |
| ActualCost | decimal | Actual cost |
| StartDate | DateTime | Start date |
| EndDate | DateTime | End date |
| TargetAudience | string (JSON) | Target criteria |
| CreatedBy | GUID (FK -> User) | Created by |
| Tags | string[] | Classification tags |
| CreatedAt | DateTime | Created time |
| UpdatedAt | DateTime | Updated time |

#### 3.1.2 CampaignChannel

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| CampaignId | GUID (FK) | Campaign |
| ChannelType | Enum | Email, SMS, Facebook, Google, LinkedIn |
| Configuration | string (JSON) | Channel configuration (API key, template, ...) |
| Budget | decimal | Channel budget |

#### 3.1.3 Lead

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| FirstName | string (100) | First name |
| LastName | string (100) | Last name |
| Email | string (255) | Email |
| Phone | string (20) | Phone number |
| Company | string (200) | Company |
| JobTitle | string (100) | Job title |
| Source | Enum | Web, Referral, Campaign, ColdCall, Social, Event |
| Status | Enum | New, Contacted, Qualified, Unqualified, Converted |
| Score | int | Lead score (0-100) |
| AssignedTo | GUID (FK -> User) | Assigned specialist |
| CampaignId | GUID? (FK) | Source campaign (if any) |
| ConvertedCustomerId | GUID? | Customer ID after conversion |
| CreatedAt | DateTime | Created time |
| UpdatedAt | DateTime | Updated time |

#### 3.1.4 LeadScore

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| LeadId | GUID (FK) | Related lead |
| Criteria | string (200) | Criteria (e.g. "Opened Email", "Visited Pricing") |
| Points | int | Added/subtracted points |
| EvaluatedAt | DateTime | Evaluation time |

#### 3.1.5 LeadActivity

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| LeadId | GUID (FK) | Related lead |
| ActivityType | Enum | EmailOpened, LinkClicked, FormSubmitted, PageVisited, Called |
| Description | string (500) | Details |
| OccurredAt | DateTime | Occurrence time |

#### 3.1.6 WebForm

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Name | string (200) | Form name |
| Fields | string (JSON) | Configured field list |
| CampaignId | GUID? (FK) | Linked campaign |
| EmbedCode | string | Embedded HTML code |
| IsActive | bool | Active status |

### 3.2 Business Rules

| # | Rule | Details |
|---|------|---------|
| BR-M01 | Automatic Lead Scoring | Each behavior (open email +5, click link +10, submit form +20, visit pricing +15) automatically updates Lead.Score |
| BR-M02 | Auto-Qualify | Lead score >= 80 -> automatically set Status = `Qualified`, raise `LeadQualifiedEvent` |
| BR-M03 | Lead Conversion | On lead conversion -> raise `LeadConvertedEvent` -> Module 3 creates Customer, Module 2 creates Deal |
| BR-M04 | Campaign ROI | ROI = (Revenue from Converted Leads - ActualCost) / ActualCost x 100% |
| BR-M05 | Duplicate Check | On new lead creation -> check duplicate Email/Phone -> warn on duplicates |
| BR-M06 | Lead Assignment | New campaign leads -> auto-assign round-robin to Sales team |

### 3.3 Use Cases

| # | Use Case | Actor | Description |
|---|----------|-------|-------------|
| UC-M01 | Create campaign | Manager | Create new campaign (Draft) |
| UC-M02 | Activate campaign | Manager | Move campaign from Draft -> Active |
| UC-M03 | Pause / Complete campaign | Manager | Pause or complete campaign |
| UC-M04 | Create lead manually | Specialist, Staff | Manual lead entry |
| UC-M05 | Import lead (CSV/Excel) | Manager | Bulk import from file |
| UC-M06 | Assign lead | Manager | Assign lead to specialist |
| UC-M07 | Score lead | System (automatic) | Add points by behavior |
| UC-M08 | Qualify lead | System (automatic), Specialist | Move lead to Qualified |
| UC-M09 | Convert Lead -> Customer | Specialist | Convert lead and create deal |
| UC-M10 | View campaign dashboard | Manager, Business Owner | Total leads, conversion rate, cost-per-lead, ROI |
| UC-M11 | Filter & search leads | Specialist, Manager | Filter by status, score, campaign, source |
| UC-M12 | View lead timeline | Specialist, Manager | View interaction history |

### 3.4 Domain Events

| Event | Description | Subscriber Modules |
|-------|-------------|--------------------|
| `LeadCreatedEvent` | New lead created | Module 4 (notification for assigned user) |
| `LeadQualifiedEvent` | Lead reached qualified score | Module 4 (notify Sales Manager) |
| `LeadConvertedEvent` | Lead converted | Module 3 (create Customer), Module 2 (create Deal) |
| `CampaignCompletedEvent` | Campaign completed | Internal (generate report) |
| `LeadAssignedEvent` | Lead assigned to specialist | Module 4 (real-time notification) |

### 3.5 API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/marketing/campaigns` | Create campaign |
| GET | `/api/marketing/campaigns` | Campaign list (paging, filter) |
| GET | `/api/marketing/campaigns/{id}` | Campaign detail |
| PUT | `/api/marketing/campaigns/{id}` | Update campaign |
| PUT | `/api/marketing/campaigns/{id}/activate` | Activate campaign |
| PUT | `/api/marketing/campaigns/{id}/pause` | Pause campaign |
| PUT | `/api/marketing/campaigns/{id}/complete` | Complete campaign |
| GET | `/api/marketing/campaigns/{id}/dashboard` | Campaign dashboard (stats) |
| POST | `/api/marketing/leads` | Create lead |
| POST | `/api/marketing/leads/import` | Import leads (CSV/Excel) |
| GET | `/api/marketing/leads` | Lead list (filter: status, score, campaign, source) |
| GET | `/api/marketing/leads/{id}` | Lead detail |
| PUT | `/api/marketing/leads/{id}` | Update lead |
| PUT | `/api/marketing/leads/{id}/assign` | Assign lead |
| POST | `/api/marketing/leads/{id}/convert` | Convert lead -> customer + deal |
| GET | `/api/marketing/leads/{id}/timeline` | Lead interaction timeline |
| GET | `/api/marketing/leads/{id}/scores` | Score history |

---

## 4. MODULE 2: SALES PIPELINE

**Bounded Context:** `sales`  
**DB Schema:** `sales.*`

### 4.1 Domain Entities

#### 4.1.1 Pipeline

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Name | string (200) | Pipeline name |
| Description | string (1000) | Description |
| IsDefault | bool | Default pipeline |
| CreatedAt | DateTime | Created time |

#### 4.1.2 PipelineStage

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| PipelineId | GUID (FK) | Parent pipeline |
| Name | string (100) | Stage name |
| Order | int | Display order |
| Probability | int (%) | Win probability (e.g. 20%, 50%, 75%) |
| Color | string (7) | Hex color code (#FF5733) |
| IsWonStage | bool | Marks Won column |
| IsLostStage | bool | Marks Lost column |

**Default pipeline:**

| Order | Stage | Probability |
|-------|-------|-------------|
| 1 | Qualification | 20% |
| 2 | Needs Analysis | 40% |
| 3 | Proposal | 50% |
| 4 | Negotiation | 75% |
| 5 | Won | 100% |
| 6 | Lost | 0% |

#### 4.1.3 Deal

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Title | string (300) | Deal title |
| CustomerId | GUID (FK -> Customer) | Customer |
| ContactId | GUID? (FK -> Contact) | Contact person |
| PipelineId | GUID (FK) | Pipeline |
| CurrentStageId | GUID (FK) | Current stage |
| Value | decimal | Deal value (VND/USD) |
| Currency | string (3) | Currency code |
| ExpectedCloseDate | DateTime? | Expected close date |
| ActualCloseDate | DateTime? | Actual close date |
| Probability | int (%) | Probability (auto from stage or manual) |
| OwnerId | GUID (FK -> User) | Deal owner |
| SourceLeadId | GUID? | Source lead (if converted) |
| Status | Enum | Open, Won, Lost |
| LostReason | string? (500) | Lost reason (if Lost) |
| Tags | string[] | Tags |
| CreatedAt | DateTime | Created time |
| UpdatedAt | DateTime | Updated time |

#### 4.1.4 DealProduct

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| DealId | GUID (FK) | Deal |
| ProductId | GUID (FK) | Product |
| ProductName | string (200) | Product name snapshot |
| Quantity | int | Quantity |
| UnitPrice | decimal | Unit price |
| Discount | decimal (%) | Discount |
| TotalPrice | decimal | Total = Qty x UnitPrice x (1 - Discount/100) |

#### 4.1.5 Product

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Name | string (200) | Product name |
| SKU | string (50) | SKU |
| Description | string (2000) | Description |
| BasePrice | decimal | Base price |
| Category | string (100) | Category |
| IsActive | bool | Active for sale |

#### 4.1.6 Quotation

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| DealId | GUID (FK) | Related deal |
| QuotationNumber | string (20) | Quotation code (auto-gen: QUO-20260001) |
| Items | List<QuotationItem> | Product list |
| SubTotal | decimal | Subtotal |
| TaxRate | decimal (%) | Tax rate |
| TaxAmount | decimal | Tax amount |
| DiscountAmount | decimal | Discount amount |
| Total | decimal | Grand total |
| Status | Enum | Draft, Sent, Accepted, Rejected, Expired |
| ValidUntil | DateTime | Valid until |
| SentAt | DateTime? | Sent date |
| Note | string (2000) | Note |
| CreatedAt | DateTime | Created time |

#### 4.1.7 DealStageHistory

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| DealId | GUID (FK) | Deal |
| FromStageId | GUID? (FK) | Previous stage (null if first transition) |
| ToStageId | GUID (FK) | New stage |
| MovedAt | DateTime | Transition time |
| MovedBy | GUID (FK -> User) | User who moved |
| DurationInPreviousStage | TimeSpan? | Time spent in previous stage |

### 4.2 Business Rules

| # | Rule | Details |
|---|------|---------|
| BR-S01 | Stage Probability | When a deal changes stage, probability auto-updates from Stage.Probability |
| BR-S02 | **Deal Won -> Real-time** | When a deal moves to Won -> raise `DealWonEvent` -> **executive dashboard updates revenue instantly** (SignalR) |
| BR-S03 | Deal Won -> Update Customer | Update Customer.TotalRevenue in Module 3 |
| BR-S04 | Deal Won -> Trigger Upsell | Create UpsellOpportunity in Module 5 |
| BR-S05 | Stage History | Every stage transition writes DealStageHistory (bottleneck analysis) |
| BR-S06 | Weighted Value | Weighted Pipeline Value = sum(Deal.Value x Stage.Probability / 100) |
| BR-S07 | Deal Lost -> LostReason | Lost reason is required when moving to Lost |
| BR-S08 | Quotation Expiry | Quotations past ValidUntil auto-update status to Expired |
| BR-S09 | Sales Forecast | Monthly expected revenue = sum(Deal.Value x Probability) for deals closing in that month |

### 4.3 Use Cases

| # | Use Case | Actor | Description |
|---|----------|-------|-------------|
| UC-S01 | Create deal | Specialist | Create a deal (manual or from lead conversion) |
| UC-S02 | Move deal across stages | Specialist | Drag-and-drop deal on Kanban board |
| UC-S03 | Mark as Won | Specialist | Close deal successfully |
| UC-S04 | Mark as Lost | Specialist | Mark failed deal (lost reason required) |
| UC-S05 | Create quotation | Specialist | Draft quotation |
| UC-S06 | Send quotation | Specialist | Send quotation to customer |
| UC-S07 | View pipeline board | Specialist, Manager | Kanban view of all deals |
| UC-S08 | View sales dashboard | Manager, Business Owner | Total revenue, win rate, average deal size, cycle length |
| UC-S09 | View sales forecast | Manager, Business Owner | Revenue forecast by month/quarter |
| UC-S10 | Manage products | System Admin, Manager | Product/service CRUD |
| UC-S11 | View deal timeline | Specialist | Stage transition history + activities |

### 4.4 Domain Events

| Event | Description | Subscriber Modules |
|-------|-------------|--------------------|
| `DealCreatedEvent` | New deal created | Module 4 (notify owner) |
| `DealStageChangedEvent` | Deal stage changed | Module 4 (real-time Kanban sync) |
| `DealWonEvent` | Deal won | Module 3 (update revenue), Module 5 (create upsell), **real-time dashboard** |
| `DealLostEvent` | Deal lost | Module 1 (trigger follow-up campaign), analytics |
| `QuotationSentEvent` | Quotation sent | Module 4 (log activity) |
| `QuotationAcceptedEvent` | Quotation accepted | Internal (auto move deal stage) |

### 4.5 API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/api/sales/pipelines` | Pipeline list |
| GET | `/api/sales/pipelines/{id}/board` | Kanban board data |
| POST | `/api/sales/pipelines` | Create pipeline |
| POST | `/api/sales/deals` | Create deal |
| GET | `/api/sales/deals` | Deal list (filter: owner, stage, status, date) |
| GET | `/api/sales/deals/{id}` | Deal detail |
| PUT | `/api/sales/deals/{id}` | Update deal |
| PUT | `/api/sales/deals/{id}/move` | Move stage (body: `{ toStageId }`) |
| POST | `/api/sales/deals/{id}/win` | Mark as Won |
| POST | `/api/sales/deals/{id}/lose` | Mark as Lost (body: `{ lostReason }`) |
| GET | `/api/sales/deals/{id}/history` | Stage transition history |
| POST | `/api/sales/quotations` | Create quotation |
| GET | `/api/sales/quotations/{id}` | Quotation detail |
| PUT | `/api/sales/quotations/{id}/send` | Send quotation |
| PUT | `/api/sales/quotations/{id}/accept` | Accept quotation |
| PUT | `/api/sales/quotations/{id}/reject` | Reject quotation |
| GET | `/api/sales/dashboard` | Sales dashboard |
| GET | `/api/sales/forecast` | Revenue forecast |
| GET | `/api/sales/products` | Product list |
| POST | `/api/sales/products` | Create product |

---

## 5. MODULE 3: CUSTOMER CORE

**Bounded Context:** `customer`  
**DB Schema:** `customer.*`

> This is the **heart** of the system. Every module references Customer data.

### 5.1 Domain Entities

#### 5.1.1 Customer

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Type | Enum | Individual, Company |
| Name | string (300) | Customer name / company name |
| Email | string (255) | Primary email |
| Phone | string (20) | Primary phone |
| Website | string (500) | Website |
| Industry | string (100) | Industry |
| CompanySize | Enum | SMB, MidMarket, Enterprise |
| BillingAddress | Address (VO) | Billing address |
| ShippingAddress | Address (VO) | Shipping address |
| Status | Enum | Active, Inactive, Churned |
| **LifecycleStage** | **Enum** | **Lead, Customer, LoyalCustomer** |
| **HealthScore** | **int (0-100)** | **Customer health score** |
| TotalRevenue | decimal | Accumulated total revenue |
| CreatedFromLeadId | GUID? | Source lead (if converted) |
| AccountOwnerId | GUID (FK -> User) | Account owner |
| Tags | string[] | Classification tags |
| CreatedAt | DateTime | Created time |
| UpdatedAt | DateTime | Updated time |

**Value Object: Address**

| Property | Type |
|----------|------|
| Street | string (500) |
| City | string (100) |
| State | string (100) |
| Country | string (100) |
| ZipCode | string (20) |

#### 5.1.2 Contact

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| CustomerId | GUID (FK) | Customer |
| FirstName | string (100) | First name |
| LastName | string (100) | Last name |
| Email | string (255) | Email |
| Phone | string (20) | Phone |
| JobTitle | string (100) | Job title |
| Department | string (100) | Department |
| IsPrimary | bool | Primary contact |
| IsBillingContact | bool | Billing contact |

#### 5.1.3 CustomerSegment

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Name | string (200) | Segment name |
| Description | string (1000) | Description |
| Criteria | string (JSON) | Segment criteria (e.g. `{"revenue_gt": 100000, "industry": "Tech"}`) |
| AutoAssign | bool | Auto-assign customers into segment |
| CustomerCount | int | Number of customers in segment (cached) |

#### 5.1.4 CustomerTimeline

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| CustomerId | GUID (FK) | Customer |
| EventType | string | Event type (DealCreated, TicketOpened, NoteAdded, EmailSent, ...) |
| EventSource | string | Source module (Marketing, Sales, Support, Activities) |
| Title | string (300) | Event title |
| Description | string (2000) | Detailed description |
| OccurredAt | DateTime | Occurrence time |
| Metadata | string (JSON) | Custom data (dealId, ticketId, ...) |
| CreatedBy | GUID? | Performed by |

#### 5.1.5 CustomerNote

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| CustomerId | GUID (FK) | Customer |
| Content | string (5000) | Note content |
| CreatedBy | GUID (FK -> User) | Created by |
| CreatedAt | DateTime | Created time |

### 5.2 Business Rules

| # | Rule | Details |
|---|------|---------|
| BR-C01 | **Lifecycle Progression** | Lead -> Customer (on Deal Won) -> Loyal Customer (HealthScore >= 80 AND TotalRevenue >= threshold AND NPS >= 8) |
| BR-C02 | **Health Score Calculation** | Automatic calculation based on: purchase frequency (25%), number of open tickets (20%), NPS score (20%), inactivity duration (20%), payment history (15%) |
| BR-C03 | 360 View | Unified timeline from all modules (marketing touchpoints, deals, tickets, activities, notes) |
| BR-C04 | Duplicate Detection | On customer creation -> check Email / Phone / Company Name duplicates -> show merge suggestion |
| BR-C05 | Auto Segmentation | Auto-assign to segment when customer matches criteria |
| BR-C06 | Revenue Update | On Deal Won -> add Deal.Value to Customer.TotalRevenue |
| BR-C07 | Churn Detection | HealthScore < 30 for 30 days -> Status = Churned, raise `CustomerChurnedEvent` |
| BR-C08 | Lifecycle Downgrade | If a Loyal Customer has HealthScore < 50 -> downgrade back to Customer |

**Health Score calculation details:**

| Criterion | Weight | Rule |
|----------|--------|------|
| Purchase frequency | 25% | Has won deal in last 90 days -> max 25 points |
| Open ticket count | 20% | 0 tickets = 20, 1-2 = 15, 3-5 = 10, >5 = 5 |
| NPS score | 20% | NPS 9-10 = 20, 7-8 = 15, 5-6 = 10, <5 = 5 |
| Inactivity duration | 20% | <7 days = 20, 7-30 = 15, 30-60 = 10, >60 = 5 |
| Payment history | 15% | On-time payment = 15, one late payment = 10, multiple late payments = 5 |

### 5.3 Use Cases

| # | Use Case | Actor | Description |
|---|----------|-------|-------------|
| UC-C01 | Create customer | System (automatic), Specialist | Create customer |
| UC-C02 | Update customer | Specialist, Manager | Update customer info |
| UC-C03 | View customer 360 | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Unified timeline of all interactions |
| UC-C04 | Add contact | Specialist, Manager | Add contact person |
| UC-C05 | Merge customers | System Admin, Manager | Merge duplicate customers |
| UC-C06 | Calculate health score | System (automatic) | Run daily or event-driven |
| UC-C07 | Update lifecycle stage | System (automatic) | Lead -> Customer -> Loyal |
| UC-C08 | Detect duplicates | System (automatic) | Suggest merge on duplicate detection |
| UC-C09 | Search customers | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Full-text search by name, email, phone, company |
| UC-C10 | View customer dashboard | Manager, Business Owner | Total customers, new customers, churn rate, avg health score |
| UC-C11 | Add notes | Specialist, Staff, Support Agent | Internal customer notes |
| UC-C12 | Segment customers | Manager | Create/manage segments, auto-assign |

### 5.4 Domain Events

| Event | Description | Subscriber Modules |
|-------|-------------|--------------------|
| `CustomerCreatedEvent` | New customer created | All modules (reference sync) |
| `CustomerLifecycleChangedEvent` | Lifecycle stage changed (Lead->Customer->Loyal) | Module 4 (notification), dashboard |
| `CustomerHealthScoreChangedEvent` | Significant health score change | Module 5 (alert if sharp drop) |
| `CustomerChurnedEvent` | Customer churned | Module 1 (trigger win-back campaign) |

### 5.5 API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/customers` | Create customer |
| GET | `/api/customers` | List (filter: segment, lifecycle, health, status, search) |
| GET | `/api/customers/{id}` | Customer detail |
| PUT | `/api/customers/{id}` | Update customer |
| GET | `/api/customers/{id}/360` | **360 View** (full timeline + summary) |
| GET | `/api/customers/{id}/timeline` | Event timeline |
| POST | `/api/customers/{id}/contacts` | Add contact |
| GET | `/api/customers/{id}/contacts` | Contact list |
| PUT | `/api/customers/{id}/contacts/{contactId}` | Update contact |
| POST | `/api/customers/{id}/notes` | Add note |
| GET | `/api/customers/{id}/notes` | Notes list |
| POST | `/api/customers/detect-duplicates` | Detect duplicates |
| POST | `/api/customers/merge` | Merge two customers (body: `{ sourceId, targetId }`) |
| GET | `/api/customers/segments` | Segment list |
| POST | `/api/customers/segments` | Create segment |
| GET | `/api/customers/dashboard` | Customer overview dashboard |

---

## 6. MODULE 4: ACTIVITIES & COLLABORATION

**Bounded Context:** `activities`  
**DB Schema:** `activities.*`

> This is a **cross-cutting module** used by all other modules (notification, task, comment).

### 6.1 Domain Entities

#### 6.1.1 Activity

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Type | Enum | Call, Email, Meeting, Task, Note |
| Subject | string (300) | Subject |
| Description | string (5000) | Detailed description |
| Status | Enum | Planned, InProgress, Completed, Cancelled |
| Priority | Enum | Low, Medium, High, Urgent |
| DueDate | DateTime? | Due date |
| CompletedAt | DateTime? | Completion time |
| OwnerId | GUID (FK -> User) | Created by |
| RelatedEntityType | Enum | Customer, Deal, Lead, Ticket |
| RelatedEntityId | GUID | Related entity ID |
| CreatedAt | DateTime | Created time |

#### 6.1.2 Task

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| ActivityId | GUID (FK) | Parent activity |
| AssignedTo | GUID (FK -> User) | Assignee |
| AssignedBy | GUID (FK -> User) | Assigner (manager) |
| Deadline | DateTime | Deadline |
| ReminderBefore | int? (minutes) | Reminder before X minutes |
| IsOverdue | bool | Overdue flag |
| CompletedAt | DateTime? | Completion time |

#### 6.1.3 Meeting

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| ActivityId | GUID (FK) | Parent activity |
| Location | string (500) | Location |
| MeetingLink | string (500) | Online link (Zoom/Teams) |
| StartTime | DateTime | Start time |
| EndTime | DateTime | End time |
| Attendees | List<GUID> | Attendees (UserIds) |

#### 6.1.4 CallLog

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| ActivityId | GUID (FK) | Parent activity |
| Direction | Enum | Inbound, Outbound |
| Duration | TimeSpan | Duration |
| RecordingUrl | string? (500) | Recording URL |
| Outcome | Enum | Answered, NoAnswer, Voicemail, Busy |

#### 6.1.5 EmailLog

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| ActivityId | GUID (FK) | Parent activity |
| From | string (255) | Sender email |
| To | string (255) | Recipient email |
| CC | string? | CC |
| Subject | string (300) | Subject |
| Body | string (text) | Body |
| SentAt | DateTime | Sent time |
| OpenedAt | DateTime? | Open tracking time |
| ClickedAt | DateTime? | Link click tracking time |

#### 6.1.6 Comment

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| EntityType | Enum | Customer, Deal, Lead, Ticket, Activity |
| EntityId | GUID | Related entity |
| Content | string (5000) | Content |
| CreatedBy | GUID (FK -> User) | Author |
| CreatedAt | DateTime | Created time |
| ParentCommentId | GUID? (FK -> Comment) | Parent comment (threading) |

#### 6.1.7 Notification

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| UserId | GUID (FK -> User) | Recipient |
| Type | Enum | TaskAssigned, TicketNew, DealWon, Mention, Reminder, SLABreach |
| Title | string (200) | Title |
| Message | string (1000) | Message |
| IsRead | bool | Read flag |
| ReadAt | DateTime? | Read time |
| ActionUrl | string? (500) | Navigation URL on click |
| RelatedEntityType | string? | Related entity type |
| RelatedEntityId | GUID? | Related entity ID |
| CreatedAt | DateTime | Created time |

#### 6.1.8 Attachment

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| EntityType | Enum | Customer, Deal, Ticket, Activity, Comment |
| EntityId | GUID | Related entity |
| FileName | string (255) | File name |
| FileUrl | string (500) | Storage URL |
| FileSize | long | Size (bytes) |
| ContentType | string (100) | MIME type |
| UploadedBy | GUID (FK -> User) | Uploaded by |
| UploadedAt | DateTime | Upload time |

### 6.2 Business Rules

| # | Rule | Details |
|---|------|---------|
| BR-A01 | **Task Assignment -> Real-time** | When manager assigns a task -> **assignee gets instant SignalR notification** |
| BR-A02 | Task Overdue | If task exceeds deadline -> IsOverdue = true, notify owner + manager |
| BR-A03 | Activity -> Timeline | Every activity creation is written to CustomerTimeline (Module 3) when linked to Customer |
| BR-A04 | Comment Threading | Comments support replies (ParentCommentId) |
| BR-A05 | Notification Badge | Real-time unread count update on UI |
| BR-A06 | Reminder | Send notifications before meeting/task deadline based on ReminderBefore |
| BR-A07 | Attachment Limit | Max 10MB per file, max 5 files per entity |

### 6.3 Use Cases

| # | Use Case | Actor | Description |
|---|----------|-------|-------------|
| UC-A01 | Create activity | Specialist, Manager, Staff, Support Agent, System Admin | Create call/email/meeting/task/note |
| UC-A02 | Complete activity | Specialist, Manager, Staff, Support Agent | Mark complete |
| UC-A03 | **Assign task** | **Manager, System Admin** | **Assign work -> real-time notification** |
| UC-A04 | Log calls | Specialist, Support Agent | Record call logs |
| UC-A05 | Log emails | Specialist | Record sent emails |
| UC-A06 | Schedule meeting | Specialist, Manager, Staff, Support Agent, System Admin | Create meeting with attendees |
| UC-A07 | Add comment | Specialist, Manager, Staff, Support Agent, System Admin | Comment on entities |
| UC-A08 | Reply comment | Specialist, Manager, Staff, Support Agent, System Admin | Threaded reply |
| UC-A09 | View My Tasks | Specialist, Manager, Staff, Support Agent | Personal task board (status, priority, overdue filters) |
| UC-A10 | View Overdue Tasks | Manager, System Admin | Team overdue tasks |
| UC-A11 | View notifications | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Notification list (paging) |
| UC-A12 | Mark as read | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Mark one/all as read |
| UC-A13 | View activity feed | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Shared team activity stream |
| UC-A14 | Upload file | Specialist, Manager, Staff, Support Agent, System Admin | Attach files to entities |

### 6.4 Domain Events

| Event | Description | Behavior |
|-------|-------------|----------|
| `TaskAssignedEvent` | Task assigned | **Real-time push notification to assignee** |
| `TaskOverdueEvent` | Task overdue | Notify owner + manager |
| `ActivityCompletedEvent` | Activity completed | Update CustomerTimeline (Module 3) |
| `MeetingReminderEvent` | Upcoming meeting | Push notification to attendees |
| `CommentAddedEvent` | New comment | Notify entity owner + mentioned users |

### 6.5 API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/activities` | Create activity |
| GET | `/api/activities` | List (filter: type, status, relatedTo, date) |
| GET | `/api/activities/{id}` | Activity detail |
| PUT | `/api/activities/{id}` | Update activity |
| PUT | `/api/activities/{id}/complete` | Complete activity |
| POST | `/api/activities/tasks` | Create & assign task |
| GET | `/api/activities/tasks/my` | Personal tasks (filter: status, priority) |
| GET | `/api/activities/tasks/overdue` | Overdue tasks (manager view) |
| POST | `/api/activities/calls` | Log call |
| POST | `/api/activities/emails` | Log email |
| POST | `/api/activities/meetings` | Schedule meeting |
| GET | `/api/activities/feed` | Team activity feed |
| POST | `/api/comments` | Add comment |
| GET | `/api/comments?entityType=&entityId=` | Entity comments |
| POST | `/api/comments/{id}/reply` | Reply comment |
| GET | `/api/notifications` | Notification list (paging) |
| GET | `/api/notifications/unread-count` | Unread count |
| PUT | `/api/notifications/{id}/read` | Mark as read |
| PUT | `/api/notifications/read-all` | Mark all as read |
| POST | `/api/attachments` | Upload file |
| GET | `/api/attachments?entityType=&entityId=` | Entity files |
| DELETE | `/api/attachments/{id}` | Delete file |

---

## 7. MODULE 5: CUSTOMER SUCCESS

**Bounded Context:** `customersuccess`  
**DB Schema:** `support.*`

### 7.1 Domain Entities

#### 7.1.1 Ticket

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| TicketNumber | string (20) | Ticket code (auto-gen: TKT-20260001) |
| CustomerId | GUID (FK -> Customer) | Customer |
| ContactId | GUID? (FK -> Contact) | Contact person |
| Subject | string (300) | Subject |
| Description | string (5000) | Detailed description |
| Category | Enum | Bug, Question, FeatureRequest, Complaint, Other |
| Priority | Enum | Low, Medium, High, Critical |
| Status | Enum | New, Open, Pending, Resolved, Closed, Reopened |
| AssignedTo | GUID? (FK -> User) | Assigned agent |
| SLAId | GUID? (FK) | Applied SLA |
| FirstResponseAt | DateTime? | First response time |
| ResolvedAt | DateTime? | Resolved time |
| ClosedAt | DateTime? | Closed time |
| SatisfactionRating | int? (1-5) | Satisfaction rating |
| SatisfactionComment | string? (1000) | Feedback |
| Tags | string[] | Tags |
| CreatedAt | DateTime | Created time |
| UpdatedAt | DateTime | Updated time |

#### 7.1.2 TicketMessage

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| TicketId | GUID (FK) | Ticket |
| SenderId | GUID | Sender |
| SenderType | Enum | Agent, Customer |
| Content | string (text) | Content |
| Attachments | List<Attachment> | Attachments |
| IsInternal | bool | Internal note (not visible to customer) |
| CreatedAt | DateTime | Sent time |

#### 7.1.3 SLA (Service Level Agreement)

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Name | string (200) | SLA name |
| Description | string (1000) | Description |
| Priority | Enum | Low, Medium, High, Critical |
| FirstResponseTime | int (hours) | Max first response time |
| ResolutionTime | int (hours) | Max resolution time |
| BusinessHoursOnly | bool | Count business hours only |
| EscalationRules | string (JSON) | Escalation rules |
| IsActive | bool | Active |

**Default SLA:**

| Priority | First Response | Resolution |
|----------|----------------|------------|
| Critical | 1 hour | 4 hours |
| High | 4 hours | 8 hours |
| Medium | 8 hours | 24 hours |
| Low | 24 hours | 72 hours |

#### 7.1.4 UpsellOpportunity

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| CustomerId | GUID (FK -> Customer) | Customer |
| Type | Enum | Upsell, CrossSell, Renewal |
| Title | string (300) | Title |
| Description | string (2000) | Description |
| ProductId | GUID? (FK -> Product) | Suggested product |
| EstimatedValue | decimal | Estimated value |
| Status | Enum | Identified, Proposed, Accepted, Rejected, Converted |
| IdentifiedBy | GUID (FK -> User) | Identified by |
| AssignedTo | GUID? (FK -> User) | Owner |
| ConvertedDealId | GUID? | Converted deal ID |
| ProposedAt | DateTime? | Proposal date |
| CreatedAt | DateTime | Created time |

#### 7.1.5 CustomerSurvey

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| CustomerId | GUID (FK -> Customer) | Customer |
| ContactId | GUID? (FK -> Contact) | Survey participant |
| Type | Enum | NPS, CSAT |
| Score | int? | Score (NPS: 0-10, CSAT: 1-5) |
| Feedback | string? (2000) | Feedback |
| TicketId | GUID? (FK) | Related ticket (if survey after resolution) |
| SentAt | DateTime | Sent date |
| RespondedAt | DateTime? | Response date |
| Status | Enum | Sent, Responded, Expired |

#### 7.1.6 KnowledgeBase

| Property | Type | Description |
|----------|------|-------------|
| Id | GUID | Primary key |
| Title | string (300) | Title |
| Content | string (text) | Content (Markdown/HTML) |
| Category | string (100) | Category |
| Tags | string[] | Tags |
| ViewCount | int | View count |
| HelpfulCount | int | Helpful votes |
| IsPublished | bool | Published |
| AuthorId | GUID (FK -> User) | Author |
| CreatedAt | DateTime | Created time |
| UpdatedAt | DateTime | Updated time |

### 7.2 Business Rules

| # | Rule | Details |
|---|------|---------|
| BR-CS01 | **Ticket Created -> Real-time** | When customer creates a ticket -> **Support screen updates immediately** (SignalR counter update) |
| BR-CS02 | Ticket Auto-Assignment | New tickets use round-robin or load-balancing (agent with fewest open tickets) |
| BR-CS03 | SLA Tracking | Automatically track response/resolution times. Near breach -> auto escalation |
| BR-CS04 | SLA Escalation | At 80% of FirstResponseTime -> notify agent. At 100% -> notify manager + reassign |
| BR-CS05 | **Upsell Detection** | Customer with HealthScore > 80 and contract nearing expiration -> auto-create UpsellOpportunity |
| BR-CS06 | Upsell -> Deal | On accepted UpsellOpportunity -> create a new deal in Module 2 |
| BR-CS07 | NPS Auto-send | Ticket resolved -> wait 24h -> auto-send NPS survey |
| BR-CS08 | NPS Alert | NPS score < 7 (Detractor) -> alert Customer Success Manager |
| BR-CS09 | **Loyalty Promotion** | Upsell won + NPS >= 8 + HealthScore >= 80 -> promote to **Loyal Customer** (Module 3) |
| BR-CS10 | Ticket -> Health Score | Ticket resolution updates Customer HealthScore. Many open tickets reduce score |
| BR-CS11 | CSAT after Close | Auto-send CSAT survey when ticket is closed |
| BR-CS12 | Ticket Reopen | Customer reply after resolution -> auto reopen ticket |

### 7.3 Use Cases

| # | Use Case | Actor | Description |
|---|----------|-------|-------------|
| UC-CS01 | **Create ticket** | Customer, Support Agent | Create ticket -> **real-time counter update** |
| UC-CS02 | Assign ticket | System (automatic), Manager | Auto/manual assignment |
| UC-CS03 | Reply to ticket | Support Agent, Manager | Reply (public/internal note) |
| UC-CS04 | Resolve ticket | Support Agent, Manager | Mark resolved |
| UC-CS05 | Close ticket | Support Agent, System (automatic) | Close ticket |
| UC-CS06 | Reopen ticket | Customer, Support Agent | Reopen ticket |
| UC-CS07 | Check SLA | System (automatic) | Check SLA breach every 5 minutes |
| UC-CS08 | Escalate ticket | System (automatic), Manager | Escalate ticket |
| UC-CS09 | Create Upsell Opportunity | Manager, System (automatic) | Create upsell opportunity |
| UC-CS10 | Convert Upsell -> Deal | Manager | Convert to deal in Sales module |
| UC-CS11 | Send NPS Survey | System (automatic) | Send survey after resolution |
| UC-CS12 | Capture Survey Response | Customer | Save survey result |
| UC-CS13 | View Support Dashboard | Manager, Business Owner | Open tickets, avg response, SLA compliance, CSAT |
| UC-CS14 | Search Knowledge Base | Guest, Customer, Support Agent | Search support articles |
| UC-CS15 | Knowledge Base CRUD | Support Agent, Manager | Manage articles |

### 7.4 Domain Events

| Event | Description | Subscriber Modules |
|-------|-------------|--------------------|
| `TicketCreatedEvent` | New ticket | **Real-time support dashboard counter** + auto-assignment |
| `TicketAssignedEvent` | Ticket assigned | Module 4 (notify agent) |
| `TicketEscalatedEvent` | Ticket escalated | Module 4 (real-time manager notify) |
| `TicketResolvedEvent` | Ticket resolved | Module 3 (update health score), schedule NPS survey |
| `TicketClosedEvent` | Ticket closed | Schedule CSAT survey |
| `UpsellIdentifiedEvent` | Upsell opportunity identified | Module 4 (notify CSM) |
| `UpsellAcceptedEvent` | Upsell accepted | Module 2 (create deal) |
| `SurveyRespondedEvent` | Survey responded | Module 3 (update health), alert if low NPS |
| `SLABreachWarningEvent` | SLA near breach | **Real-time alert for agent + manager** |

### 7.5 API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/support/tickets` | Create ticket |
| GET | `/api/support/tickets` | List (filter: status, priority, assignee, customer, SLA) |
| GET | `/api/support/tickets/{id}` | Ticket detail |
| PUT | `/api/support/tickets/{id}` | Update ticket |
| PUT | `/api/support/tickets/{id}/assign` | Assign ticket |
| POST | `/api/support/tickets/{id}/messages` | Reply to ticket |
| PUT | `/api/support/tickets/{id}/resolve` | Resolve |
| PUT | `/api/support/tickets/{id}/close` | Close |
| PUT | `/api/support/tickets/{id}/reopen` | Reopen |
| PUT | `/api/support/tickets/{id}/escalate` | Escalate |
| GET | `/api/support/tickets/customer/{customerId}` | Customer tickets |
| GET | `/api/support/dashboard` | Support dashboard (real-time) |
| GET | `/api/support/sla` | SLA list |
| POST | `/api/support/sla` | Create SLA |
| PUT | `/api/support/sla/{id}` | Update SLA |
| POST | `/api/success/upsell` | Create upsell opportunity |
| GET | `/api/success/upsell` | Upsell list (filter: status, customer) |
| PUT | `/api/success/upsell/{id}/propose` | Propose to customer |
| PUT | `/api/success/upsell/{id}/accept` | Customer accepts |
| POST | `/api/success/upsell/{id}/convert-to-deal` | Convert to deal |
| GET | `/api/success/surveys` | Survey results |
| POST | `/api/success/surveys/{id}/respond` | Capture response |
| GET | `/api/success/surveys/nps-summary` | NPS summary (Promoter/Passive/Detractor %) |
| GET | `/api/support/knowledge-base` | Article list (search/filter) |
| GET | `/api/support/knowledge-base/{id}` | Article detail |
| POST | `/api/support/knowledge-base` | Create article |
| PUT | `/api/support/knowledge-base/{id}` | Update article |

---

## 8. REAL-TIME ARCHITECTURE

### 8.1 Technology: SignalR (WebSocket)

SignalR allows server push to clients instantly without client-side polling.

### 8.2 SignalR Hubs Summary

| Hub | URL | Function | Connected users |
|-----|-----|----------|-----------------|
| `NotificationHub` | `/hubs/notifications` | Personal notifications, badge count | All logged-in users |
| `DashboardHub` | `/hubs/dashboard` | Real-time dashboard metrics | Manager / Admin |
| `SupportHub` | `/hubs/support` | Live ticket counter, SLA alerts | Support team |
| `PipelineHub` | `/hubs/pipeline` | Real-time Kanban board sync | Sales team |
| `ActivityFeedHub` | `/hubs/activity-feed` | Live activity stream | All users |

### 8.3 Hub details

#### NotificationHub (`/hubs/notifications`)

**Server -> Client methods:**

| Method | Payload | Trigger |
|--------|---------|---------|
| `ReceiveNotification` | `{ id, type, title, message, actionUrl, createdAt }` | New notification |
| `UpdateUnreadCount` | `{ count: number }` | After new notification or mark as read |

**Client -> Server methods:**

| Method | Payload | Description |
|--------|---------|-------------|
| `MarkAsRead` | `{ notificationId }` | Mark as read |

**Group:** each user joins `user_{userId}`

#### DashboardHub (`/hubs/dashboard`)

**Server -> Client methods:**

| Method | Payload | Trigger |
|--------|---------|---------|
| `RevenueUpdated` | `{ totalRevenue, monthRevenue, dealTitle, dealValue }` | **Deal Won** |
| `DealCountUpdated` | `{ totalDeals, wonDeals, lostDeals, openDeals }` | Deal status changes |
| `CustomerCountUpdated` | `{ totalCustomers, newThisMonth, churnRate }` | New customer / churn |
| `TicketCountUpdated` | `{ openTickets, resolvedToday, avgResponseTime }` | Ticket status changes |

**Group:** `dashboard_managers`

#### SupportHub (`/hubs/support`)

**Server -> Client methods:**

| Method | Payload | Trigger |
|--------|---------|---------|
| `NewTicketReceived` | `{ ticketId, ticketNumber, subject, priority, customerName }` | **New ticket created** |
| `TicketCountUpdated` | `{ new, open, pending, resolved, total }` | Any ticket status change |
| `SLABreachWarning` | `{ ticketId, ticketNumber, breachType, timeRemaining }` | Near SLA breach |
| `TicketAssigned` | `{ ticketId, ticketNumber, assignedTo }` | Ticket assigned |

**Group:** `support_team`

#### PipelineHub (`/hubs/pipeline`)

**Server -> Client methods:**

| Method | Payload | Trigger |
|--------|---------|---------|
| `DealMoved` | `{ dealId, fromStageId, toStageId, movedBy }` | Deal stage moved (Kanban sync) |
| `DealCreated` | `{ deal }` | New deal |
| `DealWon` | `{ dealId, title, value }` | Deal won |
| `DealLost` | `{ dealId, title, reason }` | Deal lost |

**Group:** `pipeline_{pipelineId}`

### 8.4 Sample real-time flows

#### Scenario 1: Manager assigns task -> Staff receives instant notification

```
[Manager]                 [API Server]              [SignalR]             [Staff]
  |                           |                         |                    |
  | POST /api/activities/tasks|                         |                    |
  | { assignedTo: "EMP_01",  |                         |                    |
  |   subject: "Call Customer" }                       |                    |
  | ------------------------->|                         |                    |
  |                           | 1. Create Task          |                    |
  |                           | 2. Create Notification  |                    |
  |                           | 3. Raise TaskAssigned   |                    |
  |                           |    Event                |                    |
  |                           |------------------------>|                    |
  |                           |                         | ReceiveNotification|
  |                           |                         | to user_EMP_01     |
  |                           |                         |------------------->|
  |                           |                         | UpdateUnreadCount  |
  |                           |                         |------------------->|
  | 200 OK                    |                         |                    | "You were assigned: Call Customer"
  |<--------------------------|                         |                    |
```

#### Scenario 2: Customer submits ticket -> Support count updates instantly

```
[Customer]                [API Server]              [SignalR]            [Support Team]
  |                           |                         |                    |
  | POST /api/support/tickets |                         |                    |
  | { subject: "App error",  |                         |                    |
  |   priority: "High" }      |                         |                    |
  | ------------------------->|                         |                    |
  |                           | 1. Create Ticket        |                    |
  |                           |    (TKT-20260042)       |                    |
  |                           | 2. Auto-assign agent    |                    |
  |                           | 3. Raise TicketCreated  |                    |
  |                           |    Event                |                    |
  |                           |------------------------>|                    |
  |                           |                         | NewTicketReceived  |
  |                           |                         | to support_team    |
  |                           |                         |------------------->|
  |                           |                         | TicketCountUpdated |
  |                           |                         | { new: 5, open:12 }|
  |                           |                         |------------------->|
  | 201 Created               |                         |                    | Counter jumps 4 -> 5
  |<--------------------------|                         |                    |
```

#### Scenario 3: Sales marks deal as Won -> Executive dashboard revenue updates

```
[Sales]                   [API Server]              [SignalR]            [Executive Dashboard]
  |                           |                         |                    |
  | POST /api/sales/deals/    |                         |                    |
  |   {dealId}/win            |                         |                    |
  | ------------------------->|                         |                    |
  |                           | 1. Deal.Status = Won    |                    |
  |                           | 2. ActualCloseDate=now  |                    |
  |                           | 3. Update Customer      |                    |
  |                           |    .TotalRevenue        |                    |
  |                           | 4. Raise DealWonEvent   |                    |
  |                           |------------------------>|                    |
  |                           |                         | RevenueUpdated     |
  |                           |                         | { totalRevenue:    |
  |                           |                         |   2,500,000,000,   |
  |                           |                         |   dealValue:       |
  |                           |                         |   500,000,000 }    |
  |                           |                         |------------------->|
  |                           |                         | DealCountUpdated   |
  |                           |                         |------------------->|
  | 200 OK                    |                         |                    | Revenue jumps 2.0B -> 2.5B
  |<--------------------------|                         |                    |
  |                           | 5. Create Upsell        |                    |
  |                           |    Opportunity (Mod 5)  |                    |
```

---

## 9. DATABASE SCHEMA

### 9.1 Database organization: Single DB, schema per module

| Schema | Module | Main tables |
|--------|--------|-------------|
| `marketing` | Module 1 | campaigns, campaign_channels, leads, lead_scores, lead_activities, web_forms |
| `sales` | Module 2 | pipelines, pipeline_stages, deals, deal_products, deal_stage_history, products, quotations, quotation_items |
| `customer` | Module 3 | customers, contacts, customer_segments, customer_segment_members, customer_timeline, customer_notes, customer_tags |
| `activities` | Module 4 | activities, tasks, meetings, meeting_attendees, call_logs, email_logs, comments, notifications, attachments |
| `support` | Module 5 | tickets, ticket_messages, slas, upsell_opportunities, customer_surveys, knowledge_base_articles |
| `identity` | Auth/User | users, roles, user_roles, permissions, role_permissions, refresh_tokens |

### 9.2 Entity relationship overview (cross-module references)

```
+----------------------+  <----------------------------------------------+
|   identity.users     |<-----------------------------------+            |
|   (UserId)           |                                    |            |
+----------+-----------+                                    |            |
           | FK: AssignedTo, OwnerId, CreatedBy            |            |
           v                                                |            |
+----------------------+   LeadConvertedEvent   +----------------------+ |
|  marketing.leads     |----------------------->|  customer.customers  | |
|  (LeadId)            |                        |  (CustomerId)        | |
+----------+-----------+                        +----------+-----------+ |
           | LeadConvertedEvent                            | FK         |
           v                                               |            |
+----------------------+   DealWonEvent (revenue)          |            |
|   sales.deals        |---------------------------------->|            |
|   (DealId)           |                                   |            |
+----------+-----------+                                   |            |
           | DealWonEvent                                  |            |
           v                                               |            |
+----------------------+   TicketResolved (health)         |            |
|  support.tickets     |---------------------------------->|            |
|  (TicketId)          |                                                |
+----------------------+                                                |
                                                                        |
+----------------------+                                                |
| activities.activities|----------------------------------------------->|
| activities.tasks     | FK: AssignedTo, AssignedBy, OwnerId           |
| activities.notifs    | FK: UserId                                     |
+----------------------+
```

### 9.3 Recommended indexes (performance)

| Table | Index | Type | Reason |
|-------|-------|------|--------|
| leads | (Status, Score) | Composite | Filter leads by status + score |
| leads | (AssignedTo) | Single | Employee leads |
| leads | (Email) | Unique | Duplicate check |
| deals | (PipelineId, CurrentStageId) | Composite | Kanban board query |
| deals | (OwnerId, Status) | Composite | Salesperson deals |
| deals | (ExpectedCloseDate) | Single | Forecast query |
| customers | (Email) | Unique | Duplicate check |
| customers | (LifecycleStage, HealthScore) | Composite | Filter + dashboard |
| customers | (Name) | GIN/Full-text | Search |
| tickets | (Status, Priority) | Composite | Dashboard query |
| tickets | (AssignedTo, Status) | Composite | Agent tickets |
| tickets | (CustomerId) | Single | Customer tickets |
| notifications | (UserId, IsRead, CreatedAt) | Composite | Notification list |
| activities | (RelatedEntityType, RelatedEntityId) | Composite | Timeline query |
| customer_timeline | (CustomerId, OccurredAt DESC) | Composite | 360 view |

---

## 10. AUTHORIZATION (RBAC)

### 10.1 Roles

| Role | Code | Description |
|------|------|-------------|
| System Admin | `admin` | Full system administration privileges |
| Business Owner | `business_owner` | Full report/overview visibility (view-only) |
| Manager | `manager` | Mid-level management (Marketing, Sales, Support), team assignment and management |
| Specialist | `specialist` | Functional specialist (Sales, Marketing), execution and updates |
| Staff | `staff` | Back-office internal staff, basic visibility and internal collaboration |
| Support Agent | `support_agent` | Customer support specialist, tickets and knowledge base |
| Customer | `customer` | Paying customer (has Won Deal) |
| Lead | `lead` | Registered prospect |
| Guest | `guest` | Unauthenticated user, self-service interactions |

### 10.2 Permission Matrix (Internal Roles)

| Permission | System Admin | Business Owner | Manager | Specialist | Staff | Support Agent |
|-----------|-------|---------|-----------|-----------|---------|-----------|
| **Marketing** | | | | | | |
| Campaign.Create | Y | | Y | | | |
| Campaign.Update | Y | | Y | | | |
| Campaign.View | Y | Y | Y | Y | Y | |
| Lead.Create | Y | | Y | Y | | |
| Lead.ViewAll | Y | Y | Y | | Y | |
| Lead.ViewOwn | Y | | Y | Y | | |
| Lead.Assign | Y | | Y | | | |
| Lead.Convert | Y | | Y | Y | | |
| **Sales** | | | | | | |
| Pipeline.Manage | Y | | Y | | | |
| Deal.Create | Y | | Y | Y | | |
| Deal.ViewAll | Y | Y | Y | | Y | |
| Deal.ViewOwn | Y | | Y | Y | | |
| Deal.Move | Y | | Y | Y | | |
| Deal.Win/Lose | Y | | Y | Y | | |
| Quotation.Manage | Y | | Y | Y | | |
| Sales.Dashboard | Y | Y | Y | | | |
| **Customer** | | | | | | |
| Customer.Create | Y | | Y | Y | | |
| Customer.ViewAll | Y | Y | Y | | Y | Y |
| Customer.ViewOwn | Y | | Y | Y | | Y |
| Customer.Update | Y | | Y | Y | | |
| Customer.Merge | Y | | Y | | | |
| Customer.360View | Y | Y | Y | Y | Y | Y |
| **Activities** | | | | | | |
| Task.Assign | Y | | Y | | | |
| Task.ViewTeam | Y | Y | Y | | | |
| Activity.Create | Y | | Y | Y | Y | Y |
| Comment.Create | Y | | Y | Y | Y | Y |
| **Support** | | | | | | |
| Ticket.ViewAll | Y | Y | Y | | Y | Y |
| Ticket.ViewAssigned | Y | | Y | | | Y |
| Ticket.Assign | Y | | Y | | | |
| Ticket.Reply | Y | | Y | | | Y |
| Ticket.Resolve | Y | | Y | | | Y |
| Ticket.Escalate | Y | | Y | | | Y |
| SLA.Manage | Y | | Y | | | |
| Support.Dashboard | Y | Y | Y | | | |
| **Customer Success** | | | | | | |
| Upsell.Manage | Y | | Y | | | |
| Survey.Manage | Y | | Y | | | |
| KnowledgeBase.Manage | Y | | Y | | | Y |
| KnowledgeBase.View | Y | Y | Y | Y | Y | Y |

### 10.3 Authentication Flow

```
[User]                      [API]                    [JWT Service]
  | POST /api/auth/login      |                            |
  | { email, password }       |                            |
  |-------------------------->|                            |
  |                           | Validate credentials       |
  |                           |--------------------------->|
  |                           |                            | Generate:
  |                           |                            | - Access Token (15 min)
  |                           |                            | - Refresh Token (7 days)
  |                           |<---------------------------|
  | { accessToken,            |                            |
  |   refreshToken }          |                            |
  |<--------------------------|                            |
  |                           |                            |
  | GET /api/sales/deals      |                            |
  | Header: Bearer {token}    |                            |
  |-------------------------->|                            |
  |                           | Validate token + check role permissions
  | 200 OK / 403 Forbidden    |                            |
  |<--------------------------|                            |
```

---

## 11. CROSS-MODULE EVENT FLOWS

### 11.1 Full Journey: Lead -> Customer -> Loyal Customer

```
+--------------------------------------------------------------------------------+
|                    CUSTOMER LIFECYCLE (Full Journey)                           |
+--------------------------------------------------------------------------------+
|                                                                                |
|  Phase 1: ACQUISITION [Module 1]                                               |
|  Campaign -> Active -> Leads -> Scoring -> Qualified -> Assigned               |
|                              |                                                 |
|                              v                                                 |
|                         LeadConvertedEvent                                     |
|                              |                                                 |
|  Phase 2: CONVERSION [Module 2]                                                |
|  Deal Created -> Qualification -> Analysis -> Proposal -> Negotiation -> Won   |
|                              |                                                 |
|                              v                                                 |
|                           DealWonEvent                                         |
|                              |                                                 |
|  Phase 3: ONBOARDING [Module 3]                                                |
|  Customer created, revenue updated, health score calculated, 360 timeline      |
|                              |                                                 |
|                              v                                                 |
|  Phase 4: RETENTION [Module 5]                                                 |
|  Support ticket handling, NPS survey, upsell opportunities                     |
|                              |                                                 |
|                              v                                                 |
|  Phase 5: LOYALTY [Module 3]                                                   |
|  LifecycleStage = LoyalCustomer                                                |
|  If HealthScore < 50 -> downgrade to Customer                                  |
|  If HealthScore < 30 for 30 days -> Churned -> Win-back campaign (Module 1)   |
|                                                                                |
|  [Module 4 runs across all phases: tasks, notifications, comments, meetings]  |
+--------------------------------------------------------------------------------+
```

### 11.2 Event Matrix (Source Module -> Target Module)

| Event | Source | -> M1 | -> M2 | -> M3 | -> M4 | -> M5 |
|-------|--------|------|------|------|------|------|
| LeadCreatedEvent | M1 | | | | Y Notify | |
| LeadQualifiedEvent | M1 | | | | Y Notify Manager | |
| LeadConvertedEvent | M1 | | Y Create Deal | Y Create Customer | Y Notify | |
| DealStageChangedEvent | M2 | | | | Y Real-time Kanban | |
| DealWonEvent | M2 | | | Y Update Revenue | Y Real-time Dashboard | Y Create Upsell |
| DealLostEvent | M2 | Y Follow-up | | | Y Notify | |
| CustomerCreatedEvent | M3 | | | | Y Log Timeline | |
| CustomerChurnedEvent | M3 | Y Win-back | | | Y Notify | |
| CustomerHealthChangedEvent | M3 | | | | Y Alert | Y Check Upsell |
| TaskAssignedEvent | M4 | | | | | |
| TicketCreatedEvent | M5 | | | | Y Real-time Counter | |
| TicketResolvedEvent | M5 | | | Y Update Health | Y Log Timeline | |
| UpsellAcceptedEvent | M5 | | Y Create Deal | | Y Notify | |
| SurveyRespondedEvent | M5 | | | Y Update Health | Y Alert if low | |
| SLABreachWarningEvent | M5 | | | | Y Real-time Alert | |

---

## 12. TECHNOLOGY & DEPLOYMENT RECOMMENDATIONS

### 12.1 Recommended implementation order

| Sprint | Module | Reason |
|--------|--------|--------|
| 1-2 | **BuildingBlocks** + **Identity/Auth** | Foundation: base entity, CQRS, JWT, RBAC |
| 3-4 | **Module 3: Customer Core** | System heart, all modules depend on it |
| 5-6 | **Module 4: Activities** | Cross-cutting: SignalR notifications, tasks, comments |
| 7-8 | **Module 1: Marketing & Lead** | Top of funnel: campaigns, leads, lead scoring |
| 9-11 | **Module 2: Sales Pipeline** | Mid funnel: deals, pipeline, Kanban, quotations |
| 12-14 | **Module 5: Customer Success** | Bottom funnel: ticketing, SLA, upsell, NPS |
| 15-16 | **Integration & Polish** | Cross-module events, consolidated dashboards, testing |

### 12.2 Detailed technology choices

| Component | Choice | Reason |
|-----------|--------|--------|
| Runtime | .NET 8 LTS | Stable, long-term support |
| API Framework | ASP.NET Core Minimal API or Controllers | Team preference |
| CQRS | MediatR 12+ | Command/query separation, pipeline behaviors |
| Validation | FluentValidation | Declarative and testable |
| ORM | EF Core 8 | Code-first + migrations |
| Database | PostgreSQL 16 | Free, JSON support, full-text search |
| Real-time | SignalR | Native .NET, WebSocket + fallback |
| Caching | Redis (StackExchange.Redis) | Cache + Pub/Sub for cross-module events |
| Auth | ASP.NET Core Identity + JWT | Built-in and mature |
| Logging | Serilog + Seq | Structured logging |
| API Docs | Swagger / Scalar | Auto-generated API docs |
| Testing | xUnit + Moq + FluentAssertions | Standard .NET testing stack |
| File Storage | Azure Blob / MinIO / Local | Attachment storage |

### 12.3 Non-functional requirements

| Requirement | Target |
|-------------|--------|
| API Response Time | < 200ms (p95) for CRUD operations |
| Real-time Latency | < 500ms from event to client |
| Concurrent Users | 100-500 concurrent users |
| Data Retention | Keep full history (audit trail) |
| Availability | 99.5% uptime |
| Security | OWASP Top 10 compliance, encryption at rest and in transit |

---

## APPENDIX

### A. Glossary

| Term | Meaning |
|------|---------|
| Guest | Unauthenticated user with access to public resources (WebForm, Knowledge Base) |
| Lead | Prospect who has not purchased yet; can track own status via portal |
| Customer | Paying customer (has a Won Deal); can create tickets and respond to surveys via portal |
| Specialist | Functional specialist (Sales Rep, Marketing Executive) handling leads, deals, activities |
| Manager | Mid-level manager who assigns tasks, reviews team dashboards, approves actions |
| Staff | Internal back-office staff with basic permissions |
| Business Owner | Business owner/director who mainly tracks dashboards and reports |
| Support Agent | Customer support specialist handling tickets |
| System Admin | Full-access system administrator |
| Loyal Customer | Loyal customer (high HealthScore + high NPS + repeat purchases) |
| Deal | Sales opportunity with monetary value |
| Pipeline | Multi-stage sales process |
| Ticket | Customer support request |
| SLA | Response/resolution time commitment |
| Upsell | Sell additional products/services to current customer |
| Cross-sell | Sell complementary products to current customer |
| NPS | Net Promoter Score (0-10) |
| CSAT | Customer Satisfaction Score (1-5) |
| Health Score | Customer health score (0-100) |
| 360 View | Comprehensive customer view across all modules |
| Churn | Customer leaves/stops using service |
| Bounded Context | Logical boundary of a module in DDD |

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

> Note: This document is a system analysis and design specification that describes all implementation-critical aspects. When coding, follow the implementation order in section 12.1.

# SOFTWARE REQUIREMENTS SPECIFICATION (RDS/SRS)
**Module 4: Activities & Collaboration**

## Record of Changes
| Version | Date | Author | Description of Change |
|---------|------|--------|-----------------------|
| 1.0 | 09/03/2026 | System Team | Initialized RDS document for Module 4 |

## I. Overview

### I.1 Project Information
*   **Project Name:** End-to-end CRM customer lifecycle management system
*   **Module Name:** Module 4 - Activities & Collaboration
*   **Description:** A core cross-cutting module responsible for managing all interaction activities (calls, emails, meetings, tasks), comment/thread collaboration features, and the real-time notification system across other CRM modules.

### I.2 Project Team
*   **(Fill in your project team information here)**

## II. Requirement Specification

### II.1 Problem Description
The volume of work, customer interactions, and internal communication in a CRM system is very large. Staff members (Specialist, Support Agent), managers, and departments need a centralized tool to:
*   Assign tasks, set reminders, and track task progress (Task Management).
*   Record all customer touchpoint history (Call, Email, Meeting) to enrich Customer 360 data.
*   Discuss directly on specific objects such as Deal, Ticket, Customer (Comment Threading).
*   Receive instant updates about status changes or assignments without page reload (Real-time Notification).
Without this module, the system becomes fragmented, information remains siloed, and collaboration across departments (Marketing, Sales, Support) breaks down.

### II.2 Major Features
*   **Activity Management:** Create, update, and complete activities (Call, Email, Meeting, Task, Note). Serves as the central activity logging entry point.
*   **Task & Assignment Management:** Assign tasks to staff, set deadlines, configure reminders, and monitor overdue tasks.
*   **Collaboration & Commenting:** Multi-level threaded comments on all entities (Deal, Ticket, Customer, Lead). Supports @mentions and file attachments.
*   **Real-time Notification:** SignalR push notifications for events such as TaskAssigned, TicketCreated, Mention, Reminder, and SLABreach.

### II.3 Context Diagram
Module 4 acts as a central connector, receiving and sending information to other modules.
*   **Linked Entities:** Customer (Module 3), Deal (Module 2), Lead (Module 1), Ticket (Module 5).
*   **Clients:** Internal company Web/Mobile apps (Manager, Specialist, Staff, Support Agent, Business Owner, System Admin).

### II.4 Non-functional Requirements
| # | Feature | System Function | Description |
|---|---------|-----------------|-------------|
| 1 | Performance | Activity/Task/Comment CRUD | The system shall process CRUD APIs for `Activity`, `Task`, `Comment`, and `Notification` with p95 < 200ms and p99 < 400ms under normal operating conditions. |
| 2 | Performance | Task & Notification Query | The system shall return `My Tasks` and `Notifications` queries (page size 20) with p95 < 300ms. |
| 3 | Performance | Unread Badge Count | The system shall update unread notification badge count with p95 < 100ms when served from Redis cache. |
| 4 | Real-time | SignalR Event Delivery | The system shall deliver `TaskAssigned`, `Mention`, `Reminder`, and `SLABreach` events to clients with end-to-end latency p95 < 500ms and p99 < 1s. |
| 5 | Throughput | Notification Hub Capacity | `NotificationHub` shall support at least 5,000 concurrent connections and at least 1,000 notification events/minute without violating latency SLAs. |
| 6 | Availability | Module 4 Service Access | Module 4 shall maintain at least 99.9% monthly uptime; if SignalR is degraded, CRUD operations shall remain available. |
| 7 | Reliability | Notification Persistence | The system shall persist notifications so offline users can receive them after reconnect/login. |
| 8 | Data Integrity | Event Deduplication | The system shall prevent duplicate notifications using `EventId`-based deduplication during retry/replay flows. |
| 9 | Consistency | Unread Count Synchronization | Unread count between DB, cache, and client shall reach eventual consistency within <= 2 seconds. |
| 10 | Security | Authentication & Authorization | All Module 4 APIs and hubs shall require valid JWT and RBAC checks aligned with Module 4 permissions. |
| 11 | Security | Comment and Attachment Protection | The system shall sanitize comment/note content against XSS; attachments shall pass MIME/extension validation and malware scanning before URL publication. |
| 12 | Storage | Attachment Limits | The system shall enforce a maximum of 10MB per file and 5 files per entity. |
| 13 | Scalability | Multi-node SignalR | For multi-node deployment, the system shall use Redis backplane for SignalR synchronization and horizontal scale-out. |
| 14 | Observability | Monitoring & Alerting | The system shall emit structured logs with `CorrelationId`, track latency/error rate/connection count, and alert when realtime p95 > 1s for 5 minutes or disconnect rate > 5%. |

### II.5 Functional Requirements

#### II.5.1 Actors
Uses the system's 9 standard actors, with focus on internal roles:
1.  **System Admin:** Full management rights for all activities and system configuration.
2.  **Business Owner:** Read-only access to activity feed and high-level notification dashboard.
3.  **Manager:** Assign tasks, monitor team overdue tasks, create/update activities, comment, and manage notifications.
4.  **Specialist / Staff / Support Agent:** Receive tasks, report completion, log calls/emails, create meetings, comment, attach files, receive and mark notifications.

#### II.5.2 Use Cases

##### II.5.2.1 Diagram(s)
*(Draw UML Use Case Diagram by connecting Actors to the Use Cases listed below.)*

##### II.5.2.2 Use Case Descriptions

| UC ID | Use Case Name | Actor | Short Description |
|---|---|---|---|
| **UC-A01** | Create Activity | Specialist, Manager, Staff, Support Agent, System Admin | Create a new activity (Call, Email, Meeting, Task, Note) linked to a specific entity. |
| **UC-A02** | Complete Activity | Specialist, Manager, Staff, Support Agent | Mark an activity (e.g., Task) as completed (`Status = Completed`). |
| **UC-A03** | Assign Task | Manager, System Admin | Create and assign an owner (AssignedTo) for a task. System triggers *TaskAssignedEvent*. |
| **UC-A04** | Log Call | Specialist, Support Agent | Record call details (duration, recording file, inbound/outbound result). |
| **UC-A05** | Log Email | Specialist | Record sent email (Subject, Body, Recipient) for traceability. |
| **UC-A06** | Schedule Meeting | Specialist, Manager, Staff, Support Agent, System Admin | Create meeting schedule, invite attendees, set time and online link. |
| **UC-A07** | Add Comment | Specialist, Manager, Staff, Support Agent, System Admin | Write comments on Deal, Ticket, Lead, etc. |
| **UC-A08** | Reply Comment | Specialist, Manager, Staff, Support Agent, System Admin | Reply to an existing comment to form threaded discussion. |
| **UC-A09** | View My Tasks | Specialist, Manager, Staff, Support Agent | View personal task list with filters by priority, status, and due date. |
| **UC-A10** | View Overdue Tasks | Manager, System Admin | List overdue tasks for team members. |
| **UC-A11** | View Notifications | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | View paginated personal notifications and unread badge count. |
| **UC-A12** | Mark as Read | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | Mark one or all notifications as read. |
| **UC-A13** | View Activity Feed | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent | View shared activity timeline of team/department. |
| **UC-A14** | Upload File | Specialist, Manager, Staff, Support Agent, System Admin | Attach files (images, documents) to Activity or Comment. |
| **UC-A15** | Reassign Task | Manager, System Admin | Reassign a task to another assignee while preserving assignment history and triggering notification for the new assignee. |
| **UC-A16** | Snooze/Mute Notification | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin | Temporarily snooze or mute notifications by event type/time window to reduce notification noise. |
| **UC-A17** | Manage Notification Preferences | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin | Configure preferred channels and event categories (in-app, email) for Module 4 notifications. |
| **UC-A18** | Search Activities/Comments | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin | Perform full-text search by keyword, related entity, creator, and time range. |
| **UC-A19** | Archive/Restore Activity | Manager, System Admin | Archive or restore activities/comments to clean operational views without losing audit trail. |
| **UC-A20** | Notification Reconciliation After Reconnect | System (automatic) | After SignalR reconnect, the system reconciles unread/read state to prevent badge-count drift. |

##### II.5.2.3 Functional Description Tables

**UC ID and Name: UC-A01 - Create Activity**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | System |
| Trigger | User selects the create activity function from a related screen. |
| Description | Create a new activity of type Call, Email, Meeting, Task, or Note and link it to a specific entity. |
| Preconditions | User is authenticated; user has create permission; related entity exists. |
| Postconditions | Activity is persisted; audit trail is recorded; notification or timeline update may be triggered. |
| Normal Flow | 1. User opens the create activity form.<br>2. User enters activity type and required fields.<br>3. User selects related entity.<br>4. System validates input.<br>5. System saves activity and returns success. |
| Alternative Flows | 3a. If the activity type is Task or Meeting, the system requests additional fields such as deadline or attendees. |
| Exceptions | Missing required data; insufficient permission; related entity does not exist. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A01 |
| Other Information | Activity templates may be introduced later per activity type. |
| Assumptions | Valid users and related entities are already available in the system. |

**UC ID and Name: UC-A02 - Complete Activity**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | User chooses the Complete action on an activity. |
| Description | Mark an activity as completed and update its execution status. |
| Preconditions | User is authenticated; user has update permission; activity is in a completable state. |
| Postconditions | `Status = Completed`; `CompletedAt` is updated; timeline or notification side effects may occur. |
| Normal Flow | 1. User opens the activity.<br>2. User selects Complete.<br>3. System validates the state transition.<br>4. System updates status and completion time.<br>5. System returns success. |
| Alternative Flows | 2a. User adds a completion note before confirming. |
| Exceptions | Activity is already completed/cancelled; insufficient permission; activity not found. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A02 |
| Other Information | Can be used to trigger `CustomerTimeline` synchronization. |
| Assumptions | Activity lifecycle is clearly defined in the domain model. |

**UC ID and Name: UC-A03 - Assign Task**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | Assignee, System |
| Trigger | Manager creates a new task and selects an assignee. |
| Description | Create a task and assign it to a specific employee for execution tracking. |
| Preconditions | User is authenticated; user has assign permission; assignee exists and is active. |
| Postconditions | Task is created; notification is stored; `TaskAssignedEvent` is raised; assignee sees the task in the personal task list. |
| Normal Flow | 1. Manager opens the create task form.<br>2. Manager enters subject, deadline, and priority.<br>3. Manager selects assignee.<br>4. System saves task.<br>5. System creates notification.<br>6. SignalR pushes notification to assignee. |
| Alternative Flows | 3a. If the assignee is offline, the system stores the notification for later delivery. |
| Exceptions | Invalid assignee; invalid deadline; realtime push failure. |
| Priority | Critical |
| Frequency of Use | High |
| Business Rules | BR-A03 |
| Other Information | This is one of the key realtime flows of Module 4. |
| Assumptions | SignalR hub and notification service are configured. |

**UC ID and Name: UC-A04 - Log Call**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Support Agent |
| Secondary Actor | System |
| Trigger | User chooses to log a call during or after the call. |
| Description | Record detailed call information for traceability and interaction history. |
| Preconditions | User is authenticated; user has create permission; related entity exists. |
| Postconditions | Call activity and CallLog record are saved. |
| Normal Flow | 1. User selects Log Call.<br>2. User enters duration, direction, outcome, and recording URL if available.<br>3. User selects related entity.<br>4. System validates and saves data. |
| Alternative Flows | 2a. If no recording exists, `RecordingUrl` remains empty. |
| Exceptions | Invalid duration; related entity does not exist. |
| Priority | Medium |
| Frequency of Use | High |
| Business Rules | BR-A04 |
| Other Information | Telephony integration can be added later. |
| Assumptions | Call data may come from manual entry or external sync. |

**UC ID and Name: UC-A05 - Log Email**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist |
| Secondary Actor | System |
| Trigger | User chooses to log a sent email. |
| Description | Store sent-email history for traceability and timeline usage. |
| Preconditions | User is authenticated; user has email-log permission; recipient information is valid. |
| Postconditions | Email activity and EmailLog record are saved successfully. |
| Normal Flow | 1. User opens log email form.<br>2. User enters sender, recipient, subject, and body.<br>3. User selects related entity.<br>4. System validates and saves the email log. |
| Alternative Flows | 2a. User may provide CC or open/click tracking data if available. |
| Exceptions | Invalid email address; body too large; related entity not found. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A05 |
| Other Information | Email-provider auto logging can be added later. |
| Assumptions | Manual logging is acceptable before provider integration. |

**UC ID and Name: UC-A06 - Schedule Meeting**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | Attendees, System |
| Trigger | User creates a new meeting schedule. |
| Description | Create a meeting with time, location or online link, and attendee list. |
| Preconditions | User is authenticated; user has create permission; time values are valid. |
| Postconditions | Meeting activity and Meeting record are saved; reminders may be scheduled for attendees. |
| Normal Flow | 1. User enters meeting information.<br>2. User selects attendees.<br>3. User sets start and end time.<br>4. System validates input.<br>5. System saves meeting and schedules reminders. |
| Alternative Flows | 2a. Internal meetings may be created without linking to a customer/deal entity. |
| Exceptions | Invalid time range; invalid attendee; conflicting data. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A06 |
| Other Information | Outlook/Google Calendar sync can be added later. |
| Assumptions | Attendees are valid internal users. |

**UC ID and Name: UC-A07 - Add Comment**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | Mentioned Users, System |
| Trigger | User writes a comment on an entity. |
| Description | Create a new comment linked to Deal, Ticket, Lead, Customer, or Activity. |
| Preconditions | User is authenticated; user has comment permission; target entity exists. |
| Postconditions | Comment is saved; notification may be triggered for mentioned users. |
| Normal Flow | 1. User enters comment content.<br>2. User selects related entity.<br>3. System sanitizes content.<br>4. System saves comment.<br>5. If mentions exist, related notifications are created. |
| Alternative Flows | 2a. User attaches files together with the comment. |
| Exceptions | Empty content; target entity not found; invalid attachment. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A07 |
| Other Information | This is a core collaboration capability of the module. |
| Assumptions | Mention parser supports internal user references. |

**UC ID and Name: UC-A08 - Reply Comment**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | Mentioned Users, System |
| Trigger | User clicks Reply on an existing comment. |
| Description | Create a reply to a parent comment to form a threaded discussion. |
| Preconditions | Parent comment exists; user has comment permission on the related entity. |
| Postconditions | Child comment is saved with `ParentCommentId`; notifications may be sent to relevant users. |
| Normal Flow | 1. User selects Reply.<br>2. User enters reply content.<br>3. System validates parent comment.<br>4. System saves child comment.<br>5. System sends notifications if needed. |
| Alternative Flows | 2a. Reply may include mentions or attachments. |
| Exceptions | Parent comment not found; thread archived; invalid content. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A08 |
| Other Information | UI may limit thread depth if needed. |
| Assumptions | Threaded comment rendering is supported by the client. |

**UC ID and Name: UC-A09 - View My Tasks**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | User accesses the My Tasks screen. |
| Description | Display the user's personal task list according to permissions and selected filters. |
| Preconditions | User is authenticated. |
| Postconditions | Personal task list is displayed. |
| Normal Flow | 1. User opens My Tasks.<br>2. User selects filters such as status, priority, or due date.<br>3. System queries tasks assigned to the current user.<br>4. System displays results. |
| Alternative Flows | 2a. User sorts tasks by deadline or overdue flag. |
| Exceptions | Query failure; user has no assigned tasks. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A09 |
| Other Information | Board view can be added later. |
| Assumptions | Paging and filtering are supported consistently. |

**UC ID and Name: UC-A10 - View Overdue Tasks**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | System |
| Trigger | Manager opens the overdue task list for the team. |
| Description | List overdue tasks for supervision and escalation handling. |
| Preconditions | User has permission to view team tasks. |
| Postconditions | Overdue task list is displayed. |
| Normal Flow | 1. User accesses Overdue Tasks.<br>2. System filters tasks where `Deadline < now` and status is not completed.<br>3. System shows the list by team or department. |
| Alternative Flows | 2a. User filters by assignee or priority. |
| Exceptions | No data; query failure. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A10 |
| Other Information | Supports managerial escalation workflows. |
| Assumptions | Team membership exists in identity/organization data. |

**UC ID and Name: UC-A11 - View Notifications**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | User opens the notification center. |
| Description | View personal notifications, read/unread state, and action links. |
| Preconditions | User is authenticated. |
| Postconditions | Notification list is displayed with pagination. |
| Normal Flow | 1. User opens Notifications.<br>2. System loads notifications for the current user.<br>3. System displays unread badge count.<br>4. User may open a notification to navigate to its target action. |
| Alternative Flows | 2a. User filters by notification type or read/unread status. |
| Exceptions | DB/cache connectivity failure; temporary badge-count mismatch. |
| Priority | Critical |
| Frequency of Use | High |
| Business Rules | BR-A11 |
| Other Information | Infinite scroll or paged view can be supported. |
| Assumptions | Unread count is cached in Redis. |

**UC ID and Name: UC-A12 - Mark as Read**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | User selects mark-as-read for one or more notifications. |
| Description | Update notification read state and synchronize badge count. |
| Preconditions | Notification belongs to the current user. |
| Postconditions | `IsRead = true`; unread count is reduced accordingly; UI is synchronized. |
| Normal Flow | 1. User selects a notification or Mark all as read.<br>2. System verifies ownership of notifications.<br>3. System updates read state.<br>4. System recalculates unread count.<br>5. System pushes badge update to client if needed. |
| Alternative Flows | 1a. User marks notification as read directly from a realtime popup. |
| Exceptions | Notification not found; notification does not belong to current user. |
| Priority | High |
| Frequency of Use | High |
| Business Rules | BR-A12 |
| Other Information | Batch update may be used for efficiency. |
| Assumptions | Notification center and badge count share the same logical source of truth. |

**UC ID and Name: UC-A13 - View Activity Feed**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System Admin, Business Owner, Manager, Specialist, Staff, Support Agent |
| Secondary Actor | System |
| Trigger | User opens the Activity Feed screen. |
| Description | Display a consolidated activity stream for a team or department over time. |
| Preconditions | User is authenticated and has feed-view permission. |
| Postconditions | Activity feed is displayed within the user's authorization scope. |
| Normal Flow | 1. User opens Activity Feed.<br>2. System queries activities within the permitted scope.<br>3. System sorts the results by newest first.<br>4. System displays the feed. |
| Alternative Flows | 2a. User filters by activity type or entity type. |
| Exceptions | No data; query failure. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A13 |
| Other Information | Realtime feed updates may be added later. |
| Assumptions | Feed pagination strategy is available for large datasets. |

**UC ID and Name: UC-A14 - Upload File**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, System Admin |
| Secondary Actor | File Storage Service, System |
| Trigger | User selects upload file from Activity or Comment. |
| Description | Upload an attachment and link it to the target entity. |
| Preconditions | User has upload permission; target entity exists; file passes policy checks. |
| Postconditions | File is stored; attachment metadata is created; target entity references the attachment. |
| Normal Flow | 1. User selects file.<br>2. System validates size and format.<br>3. System uploads file to storage.<br>4. System stores attachment metadata.<br>5. System returns success URL/reference. |
| Alternative Flows | 2a. User uploads multiple files within allowed limits. |
| Exceptions | File too large; invalid format; storage upload failure. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A14 |
| Other Information | Malware scanning can be implemented asynchronously. |
| Assumptions | Storage service such as Azure Blob or MinIO is available. |

**UC ID and Name: UC-A15 - Reassign Task**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | Old Assignee, New Assignee, System |
| Trigger | Manager selects the reassign action on an existing task. |
| Description | Reassign a task from the current assignee to a new assignee while preserving assignment history. |
| Preconditions | Task exists; user has reassign permission; new assignee is valid. |
| Postconditions | `AssignedTo` is updated; change history is stored; notification is sent to the new assignee. |
| Normal Flow | 1. Manager opens task detail.<br>2. Manager selects Reassign.<br>3. Manager selects new assignee.<br>4. System validates input.<br>5. System updates task and stores history.<br>6. System sends notification to new assignee. |
| Alternative Flows | 3a. Manager enters a reassignment reason for audit logging. |
| Exceptions | Task already completed/cancelled; invalid new assignee; insufficient permission. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A15 |
| Other Information | Useful for workload balancing across the team. |
| Assumptions | Assignment history or audit log storage is available. |

**UC ID and Name: UC-A16 - Snooze/Mute Notification**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin |
| Secondary Actor | System |
| Trigger | User chooses to snooze or mute notifications. |
| Description | Temporarily defer or mute notifications by event type or time window. |
| Preconditions | User is authenticated; notification preference feature is enabled. |
| Postconditions | Snooze/mute preference is stored and applied to future notifications. |
| Normal Flow | 1. User opens notification settings or quick-action menu.<br>2. User selects event type to snooze/mute.<br>3. User selects time duration.<br>4. System saves preference.<br>5. Future notifications are processed according to that preference. |
| Alternative Flows | 2a. User chooses permanent mute for a notification category. |
| Exceptions | Invalid configuration; preference save failure. |
| Priority | Medium |
| Frequency of Use | Medium |
| Business Rules | BR-A16 |
| Other Information | Helps reduce notification noise in high-event environments. |
| Assumptions | Notifications are categorized by event type. |

**UC ID and Name: UC-A17 - Manage Notification Preferences**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin |
| Secondary Actor | System |
| Trigger | User accesses Notification Preferences. |
| Description | Configure preferred notification event types and delivery channels. |
| Preconditions | User is authenticated. |
| Postconditions | Preferences are stored and applied to future notification events. |
| Normal Flow | 1. User opens Notification Preferences.<br>2. User enables/disables event categories.<br>3. User selects channels such as in-app or email.<br>4. System saves the configuration. |
| Alternative Flows | 2a. User applies a default preference template by role. |
| Exceptions | Channel unavailable; save failure. |
| Priority | Medium |
| Frequency of Use | Low |
| Business Rules | BR-A17 |
| Other Information | Preferences should be stored by event type and channel. |
| Assumptions | Email delivery may be unavailable initially, but the design should support it. |

**UC ID and Name: UC-A18 - Search Activities/Comments**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Specialist, Manager, Staff, Support Agent, Business Owner, System Admin |
| Secondary Actor | Search Engine, System |
| Trigger | User enters a search keyword or filters. |
| Description | Perform full-text search across activities and comments by keyword, related entity, creator, or time range. |
| Preconditions | User is authenticated; data is indexed or searchable through the underlying database strategy. |
| Postconditions | Search results are displayed within permission scope. |
| Normal Flow | 1. User enters keyword.<br>2. User selects optional filters.<br>3. System queries the search source.<br>4. System returns results by relevance or time. |
| Alternative Flows | 2a. User searches within a specific entity or date range. |
| Exceptions | No results; search-index error; invalid query. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A18 |
| Other Information | PostgreSQL full-text search or Elasticsearch can be used. |
| Assumptions | A suitable index/search strategy exists for performance. |

**UC ID and Name: UC-A19 - Archive/Restore Activity**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | Manager, System Admin |
| Secondary Actor | System |
| Trigger | User chooses archive or restore for an activity/comment. |
| Description | Hide records from operational views while preserving history and restore capability. |
| Preconditions | Activity/comment exists; user has archive/restore permission. |
| Postconditions | Record is archived or restored; audit trail is updated. |
| Normal Flow | 1. User selects the target record.<br>2. User confirms archive/restore action.<br>3. System updates archive state.<br>4. Record is hidden from or returned to default operational views. |
| Alternative Flows | 2a. Bulk archive may be performed by an administrator. |
| Exceptions | Record not found; record already in target state; insufficient permission. |
| Priority | Medium |
| Frequency of Use | Low |
| Business Rules | BR-A19 |
| Other Information | Useful for long-term data cleanup. |
| Assumptions | DB design supports archive status or soft delete. |

**UC ID and Name: UC-A20 - Notification Reconciliation After Reconnect**

| Field | Value |
|---|---|
| Created By | System Team |
| Created Date | 12/03/2026 |
| Primary Actor | System (automatic) |
| Secondary Actor | Logged-in User, SignalR Client |
| Trigger | Client loses SignalR connection and reconnects. |
| Description | Automatically synchronize notifications and unread count after reconnect to prevent UI state drift. |
| Preconditions | User reconnects with a valid authenticated session. |
| Postconditions | Notification state and badge count on the client match the current server state. |
| Normal Flow | 1. Client reconnects to SignalR hub.<br>2. System identifies user and reconnect state.<br>3. System loads current unread count and missing notifications.<br>4. System sends reconciliation data to client.<br>5. UI updates notification list and badge count. |
| Alternative Flows | 3a. If only badge count is inconsistent, the system sends count-only synchronization instead of the full notification list. |
| Exceptions | Expired token; reconnect failure; DB/cache unavailable. |
| Priority | High |
| Frequency of Use | Medium |
| Business Rules | BR-A20 |
| Other Information | This is an important operational use case for stable realtime UX. |
| Assumptions | Client supports auto-reconnect and resync requests. |

##### II.5.2.4 Business Rules Summary

| ID | Use Case | Business Rule | Business Rule Description |
|---|---|---|---|
| BR-A01 | Create Activity | Valid Related Entity Reference | Activity must reference a valid `RelatedEntityType` and `RelatedEntityId`. |
| BR-A02 | Complete Activity | Valid Activity State Transition | Activity may transition to `Completed` only from valid states such as `Planned` or `InProgress`. |
| BR-A03 | Assign Task | Mandatory Assignment Audit and Event Emission | Task assignment must record `AssignedBy`, `AssignedTo`, and `Deadline`, and must emit `TaskAssignedEvent`. |
| BR-A04 | Log Call | One-to-One CallLog Relation | `CallLog` must have a 1-1 relation with an `Activity` of type `Call`. |
| BR-A05 | Log Email | One-to-One EmailLog Relation | `EmailLog` must be linked to an `Activity` of type `Email`. |
| BR-A06 | Schedule Meeting | Valid Meeting Time Window | `StartTime` must be earlier than `EndTime`; reminders are determined by `ReminderBefore` configuration. |
| BR-A07 | Add Comment | Valid Entity Reference and Sanitized Content | Comment must reference a valid `EntityType` and `EntityId`; content must be sanitized before persistence. |
| BR-A08 | Reply Comment | Valid Parent Comment Reference | Reply comment must reference a valid `ParentCommentId`. |
| BR-A09 | View My Tasks | Permission-based Task Visibility | Only tasks visible to the current user may be returned. |
| BR-A10 | View Overdue Tasks | Overdue Status Determination | Overdue tasks must have `IsOverdue = true` or be derivable from deadline and incomplete status logic. |
| BR-A11 | View Notifications | Owner-based Notification Visibility | Only notifications belonging to the current `UserId` may be displayed. |
| BR-A12 | Mark as Read | Recipient-only Read Update | Only the recipient user may mark a notification as read. |
| BR-A13 | View Activity Feed | Role-based Feed Scope | Activity feed visibility must follow role-based permission scope. |
| BR-A14 | Upload File | Attachment Size and Security Validation | Maximum 10MB per file, 5 files per entity, and attachments must pass format/security validation before use. |
| BR-A15 | Reassign Task | Assignment Change Audit | The system must store audit information for old assignee, new assignee, and reassignment timestamp. |
| BR-A16 | Snooze/Mute Notification | Critical Alert Protection | Critical organization-mandated alerts may not be muted. |
| BR-A17 | Manage Notification Preferences | User-scoped Preference Enforcement | Notification preferences apply only to the current user; some system events may still require mandatory in-app delivery. |
| BR-A18 | Search Activities/Comments | Permission-filtered Search Results | Search results must only include records visible to the current actor. |
| BR-A19 | Archive/Restore Activity | No Hard Delete of Audit Data | Archive must not hard-delete audit data; restore must preserve existing relationships. |
| BR-A20 | Notification Reconciliation After Reconnect | Eventual Consistency After Reconnect | After reconnect, unread count must achieve eventual consistency with DB/cache within <= 2 seconds. |

#### II.5.3 Activity Diagram
*(Draw activity flow diagrams for key processes, e.g., real-time notification flow:)*
1. Manager assigns task -> API server saves task -> create notification record in DB -> emit event via SignalR Hub -> Agent client receives badge/toast update -> Agent clicks Mark as Read.

## III. Analysis Models

### III.1 Interaction Diagrams
*(Draw sequence diagrams for key features. Suggested core sequences:)*
1.  **Assign Task & Receive Notification:** User (Manager) -> API (Create Task) -> DB (Save Task & Notification) -> Redis/MessageBroker (Publish Event) -> SignalR Hub -> User (Specialist client browser).
2.  **Create Comment Thread:** User -> API (Post Comment) -> Check Entity Exists -> Save Comment -> Send notification if @mention exists.

### III.2 State Diagram
**State diagram for Activity/Task:**
`Planned` ---> (Start work) ---> `InProgress` ---> (Done) ---> `Completed`
  |                                 |
  +------> (Cancel) --------------->+-----------------------> `Cancelled`

## IV. Design Specification

### IV.1 Integrated Communication Diagrams
The integrated communication flow focuses on Module 4 (Activities) publishing events through a pub/sub message broker (in-memory or Redis). Other modules consume these events to execute their logic, and vice versa Module 4 listens to events from other modules (e.g., `DealWonEvent` from Module 2) to create notifications.

### IV.2 System High-Level Design
Uses Modular Monolith architecture.
Client App <-> (REST API & SignalR WebSockets) <-> Controller/Endpoints Layer <-> Application Layer (CQRS - MediatR) <-> Domain Layer (Entities, Rules) <-> Infrastructure Layer (PostgreSQL, Blob Storage).

### IV.3 Component and Package Diagram
*   `Activities.Presentation`: API controllers (`ActivitiesController`, `NotificationsController`, `CommentsController`) and SignalR hubs (`NotificationHub`).
*   `Activities.Application`: Contains commands (e.g., `CreateTaskCommand`, `MarkNotificationReadCommand`) and queries.
*   `Activities.Domain`: Entities (Activity, Task, Meeting, CallLog, Notification, Comment, Attachment) and domain events.
*   `Activities.Infrastructure`: Entity Framework Core DbContext configured for `activities` schema and file storage service.

### IV.4 Class Diagram
Based on domain entities defined in the overall analysis file:
*   `Activity` (Id, Type, Subject, Status, OwnerId, RelatedEntityType, RelatedEntityId)
*   `Task` (inherits/references Activity, AssignedTo, AssignedBy, Deadline)
*   `Meeting`, `CallLog`, `EmailLog` (similar pattern to Task)
*   `Comment` (Id, EntityId, EntityType, Content, ParentCommentId)
*   `Notification` (Id, UserId, Type, Message, IsRead)
*   `Attachment` (Id, EntityId, EntityType, FileUrl)

### IV.5 Database Design
Schema: `activities`
*   `activities` table: Stores common fields for all activity types.
*   Child tables (`tasks`, `meetings`, `call_logs`, `email_logs`): Store type-specific fields, 1-1 relation to `activities` via `ActivityId`.
*   `comments` table: (Id, EntityType, EntityId, Content, CreatedBy, ParentCommentId).
*   `notifications` table: (Id, UserId, Type, Title, Message, IsRead).
*   `attachments` table: (Id, EntityType, EntityId, FileUrl).
*(You can add detailed DBML or ERD for this schema.)*

## V. Implementation

### V.1 Map architecture to project structure
Create folders following Clean Architecture in project structure:
`src/Modules/Activities/`
  `-> Activities.Domain/`
  `-> Activities.Application/`
  `-> Activities.Infrastructure/`
  `-> Activities.Presentation/`

### V.2 Map Class Diagram and Interaction Diagram to Code
*   Define entities in C# code in the Domain layer.
*   Setup Entity Framework Core mappings (DbSet and Fluent API) for schema in Infrastructure.
*   Implement command/query handlers (e.g., `CreateActivityHandler`) in Application. Handle DomainEvents via `INotificationHandler<T>`.
*   Create RESTful APIs `[ApiController]` mapped to use cases. Register SignalR hub routes in API host.

## VI. Applying Alternative Architecture Patterns

### VI.1 Applying service-oriented architecture
Although the project uses Modular Monolith, Module 4 can act as a service boundary (e.g., `NotificationService`, `ActivityLogService`). Other modules (e.g., Sales) should interact with Activities through abstraction interfaces (`IActivityModuleApi`) or indirect event communication (MediatR), instead of direct database calls, emulating SOA/Microservice integration style.

### VI.2 Applying Service Discovery Pattern in service-oriented architecture
In the current monolith, this pattern is not strictly required because modules run in a single process. However, if Module 4 is later scaled into an independent `Notification Microservice` (due to high real-time load), Service Discovery (e.g., Consul or Eureka) can be introduced so API Gateway or core services can route notification/task requests to the correct service instance.

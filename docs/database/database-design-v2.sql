-- ============================================================================
-- CRM SYSTEM — DATABASE DESIGN v2.0
-- Date: 2026-03-12
-- Engine: PostgreSQL 16+
-- Strategy: Single Database, Schema-per-Module (Modular Monolith)
-- ============================================================================
-- Schema layout:
--   identity   → Authentication, Authorization (RBAC), JWT lifecycle
--   marketing  → Campaigns, Leads, Lead Scoring, Web Forms
--   sales      → Pipelines, Deals, Products, Quotations
--   customer   → Customer 360°, Contacts, Segments, Timeline, Notes
--   activities → Activities (Task/Meeting/Call/Email subtypes), Comments,
--                Notifications, Attachments
--   support    → Tickets, SLA, Upsell, Surveys, Knowledge Base
-- ============================================================================

-- Prerequisites
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";   -- uuid_generate_v4()
CREATE EXTENSION IF NOT EXISTS "pg_trgm";     -- trigram index for fuzzy search
CREATE EXTENSION IF NOT EXISTS "btree_gin";   -- GIN composite index support

CREATE SCHEMA IF NOT EXISTS identity;
CREATE SCHEMA IF NOT EXISTS marketing;
CREATE SCHEMA IF NOT EXISTS sales;
CREATE SCHEMA IF NOT EXISTS customer;
CREATE SCHEMA IF NOT EXISTS activities;
CREATE SCHEMA IF NOT EXISTS support;


-- ============================================================================
-- SCHEMA: identity
-- 6 tables: users, roles, user_roles, permissions, role_permissions,
--           refresh_tokens
-- ============================================================================

CREATE TABLE identity.users (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email         VARCHAR(255) NOT NULL,
    password_hash VARCHAR(500) NOT NULL,
    full_name     VARCHAR(200) NOT NULL,
    phone_number  VARCHAR(50),
    avatar_url    VARCHAR(500),
    is_active     BOOLEAN      NOT NULL DEFAULT TRUE,
    last_login_at TIMESTAMPTZ,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ,

    CONSTRAINT uq_users_email UNIQUE (email)
);

CREATE TABLE identity.roles (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code        VARCHAR(50)  NOT NULL,
    name        VARCHAR(100) NOT NULL,
    description TEXT,

    CONSTRAINT uq_roles_code UNIQUE (code)
);

CREATE TABLE identity.user_roles (
    user_id     UUID NOT NULL REFERENCES identity.users(id) ON DELETE CASCADE,
    role_id     UUID NOT NULL REFERENCES identity.roles(id) ON DELETE CASCADE,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (user_id, role_id)
);

CREATE TABLE identity.permissions (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code        VARCHAR(100) NOT NULL,       -- e.g. 'Lead.Create', 'Deal.ViewAll'
    module      VARCHAR(50)  NOT NULL,       -- e.g. 'marketing', 'sales'
    description TEXT,

    CONSTRAINT uq_permissions_code UNIQUE (code)
);

CREATE TABLE identity.role_permissions (
    role_id       UUID NOT NULL REFERENCES identity.roles(id) ON DELETE CASCADE,
    permission_id UUID NOT NULL REFERENCES identity.permissions(id) ON DELETE CASCADE,

    PRIMARY KEY (role_id, permission_id)
);

CREATE TABLE identity.refresh_tokens (
    id         UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id    UUID         NOT NULL REFERENCES identity.users(id) ON DELETE CASCADE,
    token      VARCHAR(500) NOT NULL,
    expires_at TIMESTAMPTZ  NOT NULL,
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    revoked_at TIMESTAMPTZ,

    CONSTRAINT uq_refresh_tokens_token UNIQUE (token)
);

-- Only index non-revoked tokens — the only ones we ever look up
CREATE INDEX ix_refresh_tokens_user
    ON identity.refresh_tokens(user_id) WHERE revoked_at IS NULL;


-- ============================================================================
-- SCHEMA: marketing
-- 6 tables: campaigns, campaign_channels, web_forms, leads, lead_scores,
--           lead_activities
-- ============================================================================

CREATE TABLE marketing.campaigns (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name            VARCHAR(200) NOT NULL,
    description     TEXT,
    type            VARCHAR(50)  NOT NULL,     -- Email | SMS | Social | Event | Mixed
    status          VARCHAR(50)  NOT NULL DEFAULT 'Draft',
    budget          DECIMAL(18,2),
    actual_cost     DECIMAL(18,2) DEFAULT 0,
    start_date      TIMESTAMPTZ,
    end_date        TIMESTAMPTZ,
    target_audience JSONB,                     -- filter criteria
    tags            TEXT[],
    created_by      UUID NOT NULL REFERENCES identity.users(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ,

    CONSTRAINT ck_campaign_type   CHECK (type   IN ('Email','SMS','Social','Event','Mixed')),
    CONSTRAINT ck_campaign_status CHECK (status IN ('Draft','Active','Paused','Completed'))
);

CREATE TABLE marketing.campaign_channels (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    campaign_id   UUID NOT NULL REFERENCES marketing.campaigns(id) ON DELETE CASCADE,
    channel_type  VARCHAR(50) NOT NULL,        -- Email | SMS | Facebook | Google | LinkedIn
    configuration JSONB,                       -- API keys, template refs, etc.
    budget        DECIMAL(18,2),

    CONSTRAINT ck_channel_type CHECK (channel_type IN ('Email','SMS','Facebook','Google','LinkedIn'))
);

CREATE TABLE marketing.web_forms (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name        VARCHAR(200) NOT NULL,
    fields      JSONB        NOT NULL,         -- form field definitions
    campaign_id UUID REFERENCES marketing.campaigns(id) ON DELETE SET NULL,
    embed_code  TEXT,
    is_active   BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE marketing.leads (
    id                    UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    first_name            VARCHAR(100),
    last_name             VARCHAR(100),
    email                 VARCHAR(255),
    phone                 VARCHAR(50),
    company               VARCHAR(200),
    job_title             VARCHAR(100),
    source                VARCHAR(50) NOT NULL DEFAULT 'Web',
    status                VARCHAR(50) NOT NULL DEFAULT 'New',
    score                 INT         NOT NULL DEFAULT 0,
    assigned_to           UUID REFERENCES identity.users(id),
    campaign_id           UUID REFERENCES marketing.campaigns(id) ON DELETE SET NULL,
    web_form_id           UUID REFERENCES marketing.web_forms(id) ON DELETE SET NULL,
    converted_customer_id UUID,                -- soft ref → customer.customers (no FK, avoids circular)
    converted_at          TIMESTAMPTZ,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ,

    CONSTRAINT ck_lead_source CHECK (source IN ('Web','Referral','Campaign','ColdCall','Social','Event')),
    CONSTRAINT ck_lead_status CHECK (status IN ('New','Contacted','Qualified','Unqualified','Converted')),
    CONSTRAINT ck_lead_score  CHECK (score BETWEEN 0 AND 100)
);

CREATE INDEX ix_leads_status_score ON marketing.leads(status, score);
CREATE INDEX ix_leads_assigned     ON marketing.leads(assigned_to);
CREATE INDEX ix_leads_email        ON marketing.leads(email);
CREATE INDEX ix_leads_campaign     ON marketing.leads(campaign_id);

CREATE TABLE marketing.lead_scores (
    id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lead_id      UUID NOT NULL REFERENCES marketing.leads(id) ON DELETE CASCADE,
    criteria     VARCHAR(200) NOT NULL,        -- e.g. 'Opened Email', 'Visited Pricing'
    points       INT          NOT NULL,        -- can be negative
    evaluated_at TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_lead_scores_lead ON marketing.lead_scores(lead_id);

CREATE TABLE marketing.lead_activities (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lead_id       UUID NOT NULL REFERENCES marketing.leads(id) ON DELETE CASCADE,
    activity_type VARCHAR(50) NOT NULL,        -- EmailOpened | LinkClicked | FormSubmitted | PageVisited | Called
    description   TEXT,
    occurred_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_lead_activities_lead ON marketing.lead_activities(lead_id, occurred_at DESC);


-- ============================================================================
-- SCHEMA: customer
-- 6 tables: customers, contacts, customer_segments, customer_segment_members,
--           customer_timeline, customer_notes
-- ============================================================================

CREATE TABLE customer.customers (
    id                   UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    type                 VARCHAR(20)  NOT NULL DEFAULT 'Individual',
    name                 VARCHAR(300) NOT NULL,
    email                VARCHAR(255),
    phone                VARCHAR(50),
    website              VARCHAR(500),
    industry             VARCHAR(100),
    company_size         VARCHAR(30),
    tax_code             VARCHAR(50),
    -- Billing Address (flattened Value Object)
    billing_street       VARCHAR(500),
    billing_city         VARCHAR(100),
    billing_state        VARCHAR(100),
    billing_country      VARCHAR(100),
    billing_zip          VARCHAR(20),
    -- Shipping Address (flattened Value Object)
    shipping_street      VARCHAR(500),
    shipping_city        VARCHAR(100),
    shipping_state       VARCHAR(100),
    shipping_country     VARCHAR(100),
    shipping_zip         VARCHAR(20),
    -- Lifecycle & Health
    lifecycle_stage      VARCHAR(30) NOT NULL DEFAULT 'Lead',
    health_score         INT         NOT NULL DEFAULT 50,
    status               VARCHAR(20) NOT NULL DEFAULT 'Active',
    total_revenue        DECIMAL(18,2) NOT NULL DEFAULT 0,
    last_interaction_at  TIMESTAMPTZ,
    -- Ownership & source tracking
    account_owner_id     UUID REFERENCES identity.users(id),
    created_from_lead_id UUID,                 -- soft ref → marketing.leads
    tags                 TEXT[],
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ,

    CONSTRAINT ck_customer_type          CHECK (type           IN ('Individual','Company')),
    CONSTRAINT ck_customer_lifecycle     CHECK (lifecycle_stage IN ('Lead','Customer','LoyalCustomer')),
    CONSTRAINT ck_customer_status        CHECK (status          IN ('Active','Inactive','Churned')),
    CONSTRAINT ck_customer_health        CHECK (health_score BETWEEN 0 AND 100),
    CONSTRAINT ck_customer_company_size  CHECK (company_size IS NULL
                                                OR company_size IN ('SMB','MidMarket','Enterprise'))
);

CREATE INDEX ix_customers_email     ON customer.customers(email);
CREATE INDEX ix_customers_lifecycle ON customer.customers(lifecycle_stage, health_score);
CREATE INDEX ix_customers_owner     ON customer.customers(account_owner_id);
CREATE INDEX ix_customers_name_trgm ON customer.customers USING gin (name gin_trgm_ops);

CREATE TABLE customer.contacts (
    id                 UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id        UUID NOT NULL REFERENCES customer.customers(id) ON DELETE CASCADE,
    first_name         VARCHAR(100),
    last_name          VARCHAR(100),
    email              VARCHAR(255),
    phone              VARCHAR(50),
    job_title          VARCHAR(100),
    department         VARCHAR(100),
    is_primary         BOOLEAN NOT NULL DEFAULT FALSE,
    is_billing_contact BOOLEAN NOT NULL DEFAULT FALSE,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_contacts_customer ON customer.contacts(customer_id);

CREATE TABLE customer.customer_segments (
    id             UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name           VARCHAR(200) NOT NULL,
    description    TEXT,
    criteria       JSONB   NOT NULL,           -- auto-segment filter rules
    auto_assign    BOOLEAN NOT NULL DEFAULT FALSE,
    customer_count INT     NOT NULL DEFAULT 0,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE customer.customer_segment_members (
    customer_id UUID NOT NULL REFERENCES customer.customers(id) ON DELETE CASCADE,
    segment_id  UUID NOT NULL REFERENCES customer.customer_segments(id) ON DELETE CASCADE,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (customer_id, segment_id)
);

CREATE TABLE customer.customer_timeline (
    id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id  UUID NOT NULL REFERENCES customer.customers(id) ON DELETE CASCADE,
    event_type   VARCHAR(50)  NOT NULL,        -- DealCreated | TicketOpened | NoteAdded | EmailSent ...
    event_source VARCHAR(50)  NOT NULL,        -- Marketing | Sales | Support | Activities
    title        VARCHAR(300) NOT NULL,
    description  TEXT,
    metadata     JSONB,                        -- { dealId, ticketId, activityId, ... }
    created_by   UUID REFERENCES identity.users(id),
    occurred_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_timeline_customer_date
    ON customer.customer_timeline(customer_id, occurred_at DESC);

CREATE TABLE customer.customer_notes (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID NOT NULL REFERENCES customer.customers(id) ON DELETE CASCADE,
    content     TEXT NOT NULL,
    created_by  UUID NOT NULL REFERENCES identity.users(id),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- ============================================================================
-- SCHEMA: sales
-- 8 tables: pipelines, pipeline_stages, products, deals, deal_products,
--           deal_stage_history, quotations, quotation_items
-- ============================================================================

CREATE TABLE sales.pipelines (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name        VARCHAR(200) NOT NULL,
    description TEXT,
    is_default  BOOLEAN     NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE sales.pipeline_stages (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    pipeline_id   UUID NOT NULL REFERENCES sales.pipelines(id) ON DELETE CASCADE,
    name          VARCHAR(100) NOT NULL,
    display_order INT    NOT NULL,
    probability   INT    NOT NULL DEFAULT 0,
    color         VARCHAR(7),                  -- hex e.g. #FF5733
    is_won_stage  BOOLEAN NOT NULL DEFAULT FALSE,
    is_lost_stage BOOLEAN NOT NULL DEFAULT FALSE,

    CONSTRAINT ck_stage_probability CHECK (probability BETWEEN 0 AND 100)
);

CREATE INDEX ix_stages_pipeline
    ON sales.pipeline_stages(pipeline_id, display_order);

CREATE TABLE sales.products (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name        VARCHAR(200) NOT NULL,
    sku         VARCHAR(50),
    description TEXT,
    base_price  DECIMAL(18,2) NOT NULL,
    category    VARCHAR(100),
    is_active   BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT uq_products_sku UNIQUE (sku)
);

CREATE TABLE sales.deals (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    title               VARCHAR(300) NOT NULL,
    customer_id         UUID NOT NULL REFERENCES customer.customers(id),
    contact_id          UUID REFERENCES customer.contacts(id),
    pipeline_id         UUID NOT NULL REFERENCES sales.pipelines(id),
    current_stage_id    UUID NOT NULL REFERENCES sales.pipeline_stages(id),
    value               DECIMAL(18,2) NOT NULL DEFAULT 0,
    currency            VARCHAR(10) NOT NULL DEFAULT 'VND',
    probability         INT         NOT NULL DEFAULT 0,
    expected_close_date DATE,
    actual_close_date   DATE,
    status              VARCHAR(10) NOT NULL DEFAULT 'Open',
    lost_reason         VARCHAR(500),
    owner_id            UUID NOT NULL REFERENCES identity.users(id),
    source_lead_id      UUID,                  -- soft ref → marketing.leads
    tags                TEXT[],
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ,

    CONSTRAINT ck_deal_status      CHECK (status      IN ('Open','Won','Lost')),
    CONSTRAINT ck_deal_probability CHECK (probability BETWEEN 0 AND 100)
);

CREATE INDEX ix_deals_pipeline_stage ON sales.deals(pipeline_id, current_stage_id);
CREATE INDEX ix_deals_owner_status   ON sales.deals(owner_id, status);
CREATE INDEX ix_deals_customer       ON sales.deals(customer_id);
CREATE INDEX ix_deals_close_date     ON sales.deals(expected_close_date)
    WHERE status = 'Open';

CREATE TABLE sales.deal_products (
    id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    deal_id      UUID NOT NULL REFERENCES sales.deals(id) ON DELETE CASCADE,
    product_id   UUID NOT NULL REFERENCES sales.products(id),
    product_name VARCHAR(200) NOT NULL,        -- snapshot at time of adding
    quantity     INT          NOT NULL DEFAULT 1,
    unit_price   DECIMAL(18,2) NOT NULL,
    discount     DECIMAL(5,2)  NOT NULL DEFAULT 0,
    total_price  DECIMAL(18,2) NOT NULL,       -- qty * unit_price * (1 - discount/100)

    CONSTRAINT ck_deal_product_qty      CHECK (quantity > 0),
    CONSTRAINT ck_deal_product_discount CHECK (discount BETWEEN 0 AND 100)
);

CREATE TABLE sales.deal_stage_history (
    id               UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    deal_id          UUID NOT NULL REFERENCES sales.deals(id) ON DELETE CASCADE,
    from_stage_id    UUID REFERENCES sales.pipeline_stages(id),       -- NULL for initial entry
    to_stage_id      UUID NOT NULL REFERENCES sales.pipeline_stages(id),
    moved_by         UUID NOT NULL REFERENCES identity.users(id),
    duration_seconds BIGINT,                   -- time spent in previous stage
    moved_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_deal_history_deal
    ON sales.deal_stage_history(deal_id, moved_at);

CREATE TABLE sales.quotations (
    id               UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    quotation_number VARCHAR(20) NOT NULL,
    deal_id          UUID NOT NULL REFERENCES sales.deals(id) ON DELETE CASCADE,
    status           VARCHAR(20) NOT NULL DEFAULT 'Draft',
    sub_total        DECIMAL(18,2) NOT NULL DEFAULT 0,
    tax_rate         DECIMAL(5,2)  NOT NULL DEFAULT 0,
    tax_amount       DECIMAL(18,2) NOT NULL DEFAULT 0,
    discount_amount  DECIMAL(18,2) NOT NULL DEFAULT 0,
    total            DECIMAL(18,2) NOT NULL DEFAULT 0,
    valid_until      DATE,
    note             TEXT,
    sent_at          TIMESTAMPTZ,
    created_by       UUID NOT NULL REFERENCES identity.users(id),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT uq_quotation_number UNIQUE (quotation_number),
    CONSTRAINT ck_quotation_status CHECK (status IN ('Draft','Sent','Accepted','Rejected','Expired'))
);

CREATE TABLE sales.quotation_items (
    id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    quotation_id UUID NOT NULL REFERENCES sales.quotations(id) ON DELETE CASCADE,
    product_id   UUID REFERENCES sales.products(id),
    product_name VARCHAR(200) NOT NULL,
    quantity     INT          NOT NULL DEFAULT 1,
    unit_price   DECIMAL(18,2) NOT NULL,
    discount     DECIMAL(5,2)  NOT NULL DEFAULT 0,
    total_price  DECIMAL(18,2) NOT NULL
);


-- ============================================================================
-- SCHEMA: activities
-- 11 tables: activities, tasks, task_assignment_history, meetings,
--            meeting_attendees, call_logs, email_logs, comments,
--            notifications, notification_preferences, attachments
-- ============================================================================

CREATE TABLE activities.activities (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    type                VARCHAR(20)  NOT NULL,     -- Call | Email | Meeting | Task | Note
    subject             VARCHAR(300) NOT NULL,
    description         TEXT,
    status              VARCHAR(20) NOT NULL DEFAULT 'Planned',
    priority            VARCHAR(10) NOT NULL DEFAULT 'Medium',
    due_date            TIMESTAMPTZ,
    completed_at        TIMESTAMPTZ,
    -- Polymorphic link to any entity across modules
    related_entity_type VARCHAR(50),               -- Customer | Deal | Lead | Ticket
    related_entity_id   UUID,
    -- Ownership
    owner_id            UUID NOT NULL REFERENCES identity.users(id),
    is_archived         BOOLEAN NOT NULL DEFAULT FALSE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ,

    CONSTRAINT ck_activity_type     CHECK (type     IN ('Call','Email','Meeting','Task','Note')),
    CONSTRAINT ck_activity_status   CHECK (status   IN ('Planned','InProgress','Completed','Cancelled')),
    CONSTRAINT ck_activity_priority CHECK (priority IN ('Low','Medium','High','Urgent'))
);

CREATE INDEX ix_activities_related  ON activities.activities(related_entity_type, related_entity_id);
CREATE INDEX ix_activities_owner    ON activities.activities(owner_id, status);
CREATE INDEX ix_activities_due_date ON activities.activities(due_date)
    WHERE status IN ('Planned','InProgress');

-- 1:1 subtype for activities WHERE type = 'Task'
CREATE TABLE activities.tasks (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    activity_id UUID NOT NULL REFERENCES activities.activities(id) ON DELETE CASCADE,
    assigned_to UUID NOT NULL REFERENCES identity.users(id),
    assigned_by UUID NOT NULL REFERENCES identity.users(id),
    deadline    TIMESTAMPTZ NOT NULL,
    priority    VARCHAR(10) NOT NULL DEFAULT 'Medium',
    is_overdue  BOOLEAN NOT NULL DEFAULT FALSE,

    CONSTRAINT uq_task_activity UNIQUE (activity_id)
);

CREATE INDEX ix_tasks_assigned_to ON activities.tasks(assigned_to, is_overdue);
CREATE INDEX ix_tasks_deadline    ON activities.tasks(deadline) WHERE is_overdue = FALSE;

-- Audit trail for task reassignments (BR-A01, UC-A15)
CREATE TABLE activities.task_assignment_history (
    id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id      UUID NOT NULL REFERENCES activities.tasks(id) ON DELETE CASCADE,
    old_assignee UUID REFERENCES identity.users(id),
    new_assignee UUID NOT NULL REFERENCES identity.users(id),
    changed_by   UUID NOT NULL REFERENCES identity.users(id),
    reason       VARCHAR(500),
    changed_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 1:1 subtype for activities WHERE type = 'Meeting'
CREATE TABLE activities.meetings (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    activity_id     UUID NOT NULL REFERENCES activities.activities(id) ON DELETE CASCADE,
    location        VARCHAR(500),
    online_link     VARCHAR(500),
    start_time      TIMESTAMPTZ NOT NULL,
    end_time        TIMESTAMPTZ NOT NULL,
    reminder_before INT,                       -- minutes before start_time

    CONSTRAINT uq_meeting_activity UNIQUE (activity_id),
    CONSTRAINT ck_meeting_times    CHECK  (end_time > start_time)
);

CREATE TABLE activities.meeting_attendees (
    meeting_id UUID NOT NULL REFERENCES activities.meetings(id) ON DELETE CASCADE,
    user_id    UUID NOT NULL REFERENCES identity.users(id),
    rsvp       VARCHAR(20) DEFAULT 'Pending',

    PRIMARY KEY (meeting_id, user_id),
    CONSTRAINT ck_rsvp CHECK (rsvp IN ('Pending','Accepted','Declined'))
);

-- 1:1 subtype for activities WHERE type = 'Call'
CREATE TABLE activities.call_logs (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    activity_id   UUID NOT NULL REFERENCES activities.activities(id) ON DELETE CASCADE,
    direction     VARCHAR(10) NOT NULL,        -- Inbound | Outbound
    duration      INT NOT NULL DEFAULT 0,      -- seconds
    outcome       VARCHAR(20),                 -- Answered | NoAnswer | Voicemail | Busy
    recording_url VARCHAR(500),

    CONSTRAINT uq_call_activity   UNIQUE (activity_id),
    CONSTRAINT ck_call_direction  CHECK  (direction IN ('Inbound','Outbound')),
    CONSTRAINT ck_call_outcome    CHECK  (outcome IS NULL
                                          OR outcome IN ('Answered','NoAnswer','Voicemail','Busy'))
);

-- 1:1 subtype for activities WHERE type = 'Email'
CREATE TABLE activities.email_logs (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    activity_id UUID NOT NULL REFERENCES activities.activities(id) ON DELETE CASCADE,
    sender      VARCHAR(255) NOT NULL,
    recipient   VARCHAR(255) NOT NULL,
    cc          VARCHAR(500),
    subject     VARCHAR(300) NOT NULL,
    body        TEXT,
    sent_at     TIMESTAMPTZ,
    opened_at   TIMESTAMPTZ,
    clicked_at  TIMESTAMPTZ,

    CONSTRAINT uq_email_activity UNIQUE (activity_id)
);

-- Threaded comments — polymorphic, self-referential
CREATE TABLE activities.comments (
    id                UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    entity_type       VARCHAR(50) NOT NULL,    -- Customer | Deal | Lead | Ticket | Activity
    entity_id         UUID        NOT NULL,
    content           TEXT        NOT NULL,
    created_by        UUID NOT NULL REFERENCES identity.users(id),
    parent_comment_id UUID REFERENCES activities.comments(id) ON DELETE SET NULL,
    is_archived       BOOLEAN NOT NULL DEFAULT FALSE,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_comments_entity ON activities.comments(entity_type, entity_id);
CREATE INDEX ix_comments_parent ON activities.comments(parent_comment_id)
    WHERE parent_comment_id IS NOT NULL;

-- Real-time notifications delivered via SignalR
CREATE TABLE activities.notifications (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id             UUID NOT NULL REFERENCES identity.users(id),
    type                VARCHAR(30) NOT NULL,    -- TaskAssigned | TicketNew | DealWon | Mention | Reminder | SLABreach
    title               VARCHAR(200) NOT NULL,
    message             TEXT,
    is_read             BOOLEAN NOT NULL DEFAULT FALSE,
    read_at             TIMESTAMPTZ,
    action_url          VARCHAR(500),
    related_entity_type VARCHAR(50),
    related_entity_id   UUID,
    -- Idempotency key: prevents duplicate notifications when replaying domain events
    event_id            UUID,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_notifications_user_unread
    ON activities.notifications(user_id, is_read, created_at DESC);
-- Unique partial index guarantees deduplication on event replays
CREATE UNIQUE INDEX ix_notifications_event_dedup
    ON activities.notifications(event_id) WHERE event_id IS NOT NULL;

-- Per-user notification preferences: snooze, mute, channel selection
CREATE TABLE activities.notification_preferences (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id       UUID NOT NULL REFERENCES identity.users(id),
    event_type    VARCHAR(30) NOT NULL,        -- matches notification.type
    channel       VARCHAR(20) NOT NULL DEFAULT 'InApp',   -- InApp | Email
    is_enabled    BOOLEAN NOT NULL DEFAULT TRUE,
    snoozed_until TIMESTAMPTZ,                 -- NULL = not snoozed

    CONSTRAINT uq_notif_pref UNIQUE (user_id, event_type, channel)
);

-- Polymorphic file attachments
CREATE TABLE activities.attachments (
    id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    entity_type  VARCHAR(50)  NOT NULL,        -- Activity | Comment | Ticket | Customer | Deal
    entity_id    UUID         NOT NULL,
    file_name    VARCHAR(255) NOT NULL,
    file_url     VARCHAR(500) NOT NULL,
    file_size    INT          NOT NULL,        -- bytes
    content_type VARCHAR(100) NOT NULL,        -- MIME
    uploaded_by  UUID NOT NULL REFERENCES identity.users(id),
    uploaded_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_attachments_entity ON activities.attachments(entity_type, entity_id);


-- ============================================================================
-- SCHEMA: support
-- 6 tables: slas, tickets, ticket_messages, upsell_opportunities,
--           customer_surveys, knowledge_base_articles
-- ============================================================================

-- SLA definitions (configured by Admin/Manager before tickets arrive)
CREATE TABLE support.slas (
    id                   UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name                 VARCHAR(200) NOT NULL,
    description          TEXT,
    priority             VARCHAR(20) NOT NULL,  -- matches ticket priority
    first_response_hours INT NOT NULL,
    resolution_hours     INT NOT NULL,
    business_hours_only  BOOLEAN NOT NULL DEFAULT TRUE,
    escalation_rules     JSONB,                -- escalation chain config
    is_active            BOOLEAN NOT NULL DEFAULT TRUE,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE support.tickets (
    id                    UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    ticket_number         VARCHAR(20) NOT NULL,
    customer_id           UUID NOT NULL REFERENCES customer.customers(id),
    contact_id            UUID REFERENCES customer.contacts(id),
    subject               VARCHAR(300) NOT NULL,
    description           TEXT,
    category              VARCHAR(30) NOT NULL DEFAULT 'Question',
    priority              VARCHAR(20) NOT NULL DEFAULT 'Medium',
    status                VARCHAR(20) NOT NULL DEFAULT 'New',
    assigned_to           UUID REFERENCES identity.users(id),
    sla_id                UUID REFERENCES support.slas(id),
    -- SLA checkpoint timestamps
    first_response_at     TIMESTAMPTZ,
    resolved_at           TIMESTAMPTZ,
    closed_at             TIMESTAMPTZ,
    sla_response_deadline TIMESTAMPTZ,
    sla_resolve_deadline  TIMESTAMPTZ,
    -- Satisfaction
    satisfaction_rating   INT,
    satisfaction_comment  VARCHAR(1000),
    tags                  TEXT[],
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ,

    CONSTRAINT uq_ticket_number       UNIQUE (ticket_number),
    CONSTRAINT ck_ticket_category     CHECK (category IN ('Bug','Question','FeatureRequest','Complaint','Other')),
    CONSTRAINT ck_ticket_priority     CHECK (priority IN ('Low','Medium','High','Critical')),
    CONSTRAINT ck_ticket_status       CHECK (status   IN ('New','Open','Pending','Resolved','Closed','Reopened')),
    CONSTRAINT ck_ticket_satisfaction CHECK (satisfaction_rating IS NULL
                                            OR satisfaction_rating BETWEEN 1 AND 5)
);

CREATE INDEX ix_tickets_status_priority ON support.tickets(status, priority);
CREATE INDEX ix_tickets_assigned        ON support.tickets(assigned_to, status);
CREATE INDEX ix_tickets_customer        ON support.tickets(customer_id);
-- SLA breach monitoring: only look at tickets that haven't responded yet
CREATE INDEX ix_tickets_sla_deadlines   ON support.tickets(sla_response_deadline)
    WHERE status IN ('New','Open') AND first_response_at IS NULL;

CREATE TABLE support.ticket_messages (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    ticket_id   UUID NOT NULL REFERENCES support.tickets(id) ON DELETE CASCADE,
    sender_id   UUID REFERENCES identity.users(id),
    sender_type VARCHAR(20) NOT NULL DEFAULT 'Agent',   -- Agent | Customer
    sender_name VARCHAR(100),                  -- display name (useful when sender is external)
    content     TEXT NOT NULL,
    is_internal BOOLEAN NOT NULL DEFAULT FALSE, -- internal note, hidden from customer
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX ix_ticket_messages_ticket
    ON support.ticket_messages(ticket_id, created_at);

CREATE TABLE support.upsell_opportunities (
    id                UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id       UUID NOT NULL REFERENCES customer.customers(id),
    type              VARCHAR(20)  NOT NULL DEFAULT 'Upsell',
    title             VARCHAR(300) NOT NULL,
    description       TEXT,
    product_id        UUID REFERENCES sales.products(id),
    estimated_value   DECIMAL(18,2),
    status            VARCHAR(20) NOT NULL DEFAULT 'Identified',
    identified_by     UUID NOT NULL REFERENCES identity.users(id),
    assigned_to       UUID REFERENCES identity.users(id),
    converted_deal_id UUID,                    -- soft ref → sales.deals (populated on conversion)
    proposed_at       TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT ck_upsell_type   CHECK (type   IN ('Upsell','CrossSell','Renewal')),
    CONSTRAINT ck_upsell_status CHECK (status IN ('Identified','Proposed','Accepted','Rejected','Converted'))
);

CREATE INDEX ix_upsell_customer ON support.upsell_opportunities(customer_id, status);

CREATE TABLE support.customer_surveys (
    id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id  UUID NOT NULL REFERENCES customer.customers(id),
    contact_id   UUID REFERENCES customer.contacts(id),
    type         VARCHAR(10) NOT NULL,         -- NPS | CSAT
    score        INT,
    feedback     TEXT,
    ticket_id    UUID REFERENCES support.tickets(id),
    status       VARCHAR(20) NOT NULL DEFAULT 'Sent',
    sent_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    responded_at TIMESTAMPTZ,
    expired_at   TIMESTAMPTZ,

    CONSTRAINT ck_survey_type   CHECK (type   IN ('NPS','CSAT')),
    CONSTRAINT ck_survey_status CHECK (status IN ('Sent','Responded','Expired')),
    -- NPS: 0-10,  CSAT: 1-5
    CONSTRAINT ck_survey_score  CHECK (
        score IS NULL
        OR (type = 'NPS'  AND score BETWEEN 0 AND 10)
        OR (type = 'CSAT' AND score BETWEEN 1 AND 5)
    )
);

CREATE INDEX ix_surveys_customer ON support.customer_surveys(customer_id);

CREATE TABLE support.knowledge_base_articles (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    title         VARCHAR(300) NOT NULL,
    content       TEXT NOT NULL,
    category      VARCHAR(100),
    tags          TEXT[],
    view_count    INT     NOT NULL DEFAULT 0,
    helpful_count INT     NOT NULL DEFAULT 0,
    is_published  BOOLEAN NOT NULL DEFAULT FALSE,
    author_id     UUID NOT NULL REFERENCES identity.users(id),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ
);

CREATE INDEX ix_kb_articles_category
    ON support.knowledge_base_articles(category) WHERE is_published = TRUE;
CREATE INDEX ix_kb_articles_search
    ON support.knowledge_base_articles USING gin (title gin_trgm_ops)
    WHERE is_published = TRUE;


-- ============================================================================
-- SEED DATA
-- ============================================================================

-- 9 system roles
INSERT INTO identity.roles (id, code, name, description) VALUES
    (uuid_generate_v4(), 'admin',          'System Admin',    'Full system control'),
    (uuid_generate_v4(), 'business_owner', 'Business Owner',  'View-only dashboards and reports'),
    (uuid_generate_v4(), 'manager',        'Manager',         'Team management, assign, approve'),
    (uuid_generate_v4(), 'specialist',     'Specialist',      'Sales/Marketing operational staff'),
    (uuid_generate_v4(), 'staff',          'Staff',           'Back-office internal staff'),
    (uuid_generate_v4(), 'support_agent',  'Support Agent',   'Ticket handling and KB management'),
    (uuid_generate_v4(), 'customer',       'Customer',        'Portal: tickets, surveys, KB'),
    (uuid_generate_v4(), 'lead',           'Lead',            'Self-service portal'),
    (uuid_generate_v4(), 'guest',          'Guest',           'Public access only');

-- Default sales pipeline with 6 stages
DO $$
DECLARE
    v_pipeline_id UUID;
BEGIN
    INSERT INTO sales.pipelines (id, name, is_default)
    VALUES (uuid_generate_v4(), 'Default Pipeline', TRUE)
    RETURNING id INTO v_pipeline_id;

    INSERT INTO sales.pipeline_stages
        (pipeline_id, name, display_order, probability, is_won_stage, is_lost_stage) VALUES
        (v_pipeline_id, 'Qualification',  1, 20,  FALSE, FALSE),
        (v_pipeline_id, 'Needs Analysis', 2, 40,  FALSE, FALSE),
        (v_pipeline_id, 'Proposal',       3, 50,  FALSE, FALSE),
        (v_pipeline_id, 'Negotiation',    4, 75,  FALSE, FALSE),
        (v_pipeline_id, 'Won',            5, 100, TRUE,  FALSE),
        (v_pipeline_id, 'Lost',           6, 0,   FALSE, TRUE );
END $$;

-- Default SLA configurations (4 priority tiers)
INSERT INTO support.slas (name, priority, first_response_hours, resolution_hours) VALUES
    ('Critical SLA', 'Critical', 1,  4),
    ('High SLA',     'High',     4,  8),
    ('Medium SLA',   'Medium',   8,  24),
    ('Low SLA',      'Low',      24, 72);

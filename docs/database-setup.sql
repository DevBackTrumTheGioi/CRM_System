-- 1. Create Schemas
CREATE SCHEMA IF NOT EXISTS identity;
CREATE SCHEMA IF NOT EXISTS marketing;
CREATE SCHEMA IF NOT EXISTS sales;
CREATE SCHEMA IF NOT EXISTS customer;
CREATE SCHEMA IF NOT EXISTS activities;
CREATE SCHEMA IF NOT EXISTS support;

-- Enable UUID extension if not enabled
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ==========================================
-- IDENTITY MODULE
-- ==========================================

CREATE TABLE identity.users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email VARCHAR(255) UNIQUE NOT NULL,
    password_hash VARCHAR(500) NOT NULL,
    full_name VARCHAR(200),
    phone_number VARCHAR(50),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE
);

CREATE TABLE identity.roles (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code VARCHAR(50) UNIQUE NOT NULL, -- e.g., admin, sales_manager
    name VARCHAR(100) NOT NULL,
    description TEXT
);

CREATE TABLE identity.user_roles (
    user_id UUID REFERENCES identity.users(id),
    role_id UUID REFERENCES identity.roles(id),
    assigned_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    PRIMARY KEY (user_id, role_id)
);

CREATE TABLE identity.permissions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code VARCHAR(100) UNIQUE NOT NULL, -- e.g., CRM.Lead.Create
    module VARCHAR(50) NOT NULL,
    description TEXT
);

CREATE TABLE identity.role_permissions (
    role_id UUID REFERENCES identity.roles(id),
    permission_id UUID REFERENCES identity.permissions(id),
    PRIMARY KEY (role_id, permission_id)
);

CREATE TABLE identity.refresh_tokens (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES identity.users(id),
    token VARCHAR(500) NOT NULL,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    revoked_at TIMESTAMP WITH TIME ZONE
);

-- ==========================================
-- MARKETING MODULE
-- ==========================================

CREATE TABLE marketing.campaigns (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(200) NOT NULL,
    description TEXT,
    type VARCHAR(50), -- Email, SMS, Social
    status VARCHAR(50), -- Draft, Active, Completed
    start_date TIMESTAMP WITH TIME ZONE,
    end_date TIMESTAMP WITH TIME ZONE,
    budget DECIMAL(18, 2),
    created_by UUID REFERENCES identity.users(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE marketing.leads (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    email VARCHAR(255),
    phone VARCHAR(50),
    company VARCHAR(200),
    source VARCHAR(50), -- Web, Referral, Campaign
    status VARCHAR(50), -- New, Contacted, Qualified
    score INT DEFAULT 0,
    assigned_to UUID REFERENCES identity.users(id),
    campaign_id UUID REFERENCES marketing.campaigns(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_leads_status_score ON marketing.leads(status, score);
CREATE INDEX idx_leads_assigned_to ON marketing.leads(assigned_to);
CREATE INDEX idx_leads_email ON marketing.leads(email);

CREATE TABLE marketing.lead_activities (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lead_id UUID REFERENCES marketing.leads(id),
    type VARCHAR(50),
    description TEXT,
    occurred_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- ==========================================
-- CUSTOMER CORE MODULE (Dependency for Sales)
-- ==========================================

CREATE TABLE customer.customers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(200) NOT NULL,
    email VARCHAR(255),
    phone VARCHAR(50),
    website VARCHAR(200),
    address TEXT,
    tax_code VARCHAR(50),
    lifecycle_stage VARCHAR(50), -- Lead, Customer, LoyalCustomer
    health_score INT DEFAULT 100,
    total_revenue DECIMAL(18, 2) DEFAULT 0,
    owner_id UUID REFERENCES identity.users(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_customers_email ON customer.customers(email);
CREATE INDEX idx_customers_lifecycle_health ON customer.customers(lifecycle_stage, health_score);

CREATE TABLE customer.contacts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID REFERENCES customer.customers(id),
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    email VARCHAR(255),
    phone VARCHAR(50),
    position VARCHAR(100),
    is_primary BOOLEAN DEFAULT FALSE
);

CREATE TABLE customer.customer_timeline (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id UUID REFERENCES customer.customers(id),
    activity_type VARCHAR(50), -- DealWon, TicketResolved, etc.
    description TEXT,
    related_entity_id UUID, -- Generic link to other tables
    occurred_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_customer_timeline_cid_date ON customer.customer_timeline(customer_id, occurred_at DESC);

-- ==========================================
-- SALES MODULE
-- ==========================================

CREATE TABLE sales.pipelines (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(100) NOT NULL,
    is_default BOOLEAN DEFAULT FALSE
);

CREATE TABLE sales.pipeline_stages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    pipeline_id UUID REFERENCES sales.pipelines(id),
    name VARCHAR(100) NOT NULL,
    "order" INT NOT NULL,
    probability INT DEFAULT 0
);

CREATE TABLE sales.products (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(200) NOT NULL,
    sku VARCHAR(50) UNIQUE,
    price DECIMAL(18, 2) NOT NULL,
    description TEXT,
    is_active BOOLEAN DEFAULT TRUE
);

CREATE TABLE sales.deals (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    title VARCHAR(200) NOT NULL,
    pipeline_id UUID REFERENCES sales.pipelines(id),
    current_stage_id UUID REFERENCES sales.pipeline_stages(id),
    lead_id UUID REFERENCES marketing.leads(id), -- Optional link back to lead
    customer_id UUID REFERENCES customer.customers(id),
    owner_id UUID REFERENCES identity.users(id),
    amount DECIMAL(18, 2),
    currency VARCHAR(10) DEFAULT 'VND',
    status VARCHAR(50), -- Open, Won, Lost
    expected_close_date DATE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_deals_pipeline_stage ON sales.deals(pipeline_id, current_stage_id);
CREATE INDEX idx_deals_owner_status ON sales.deals(owner_id, status);

CREATE TABLE sales.deal_items (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    deal_id UUID REFERENCES sales.deals(id),
    product_id UUID REFERENCES sales.products(id),
    quantity INT DEFAULT 1,
    unit_price DECIMAL(18, 2),
    total_price DECIMAL(18, 2)
);

CREATE TABLE sales.quotations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code VARCHAR(50) UNIQUE,
    deal_id UUID REFERENCES sales.deals(id),
    status VARCHAR(50), -- Draft, Sent, Accepted
    total_amount DECIMAL(18, 2),
    valid_until DATE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- ==========================================
-- ACTIVITIES MODULE
-- ==========================================

CREATE TABLE activities.activities (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    type VARCHAR(50) NOT NULL, -- Generic: Task, Meeting, Call
    subject VARCHAR(200),
    description TEXT,
    location VARCHAR(200),
    start_time TIMESTAMP WITH TIME ZONE,
    end_time TIMESTAMP WITH TIME ZONE,
    due_date TIMESTAMP WITH TIME ZONE,
    status VARCHAR(50), -- Pending, Completed
    priority VARCHAR(20), -- Low, Medium, High
    
    -- Polymorphic relation
    related_entity_type VARCHAR(50), -- Lead, Deal, Customer, Ticket
    related_entity_id UUID,
    
    assigned_to UUID REFERENCES identity.users(id),
    created_by UUID REFERENCES identity.users(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_activities_related ON activities.activities(related_entity_type, related_entity_id);

CREATE TABLE activities.notifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES identity.users(id),
    title VARCHAR(200),
    message TEXT,
    type VARCHAR(50),
    is_read BOOLEAN DEFAULT FALSE,
    related_entity_type VARCHAR(50),
    related_entity_id UUID,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_notifications_user_read ON activities.notifications(user_id, is_read);

-- ==========================================
-- SUPPORT MODULE
-- ==========================================

CREATE TABLE support.tickets (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    code VARCHAR(50) UNIQUE, -- TICKET-001
    subject VARCHAR(200) NOT NULL,
    description TEXT,
    status VARCHAR(50), -- New, Open, Resolved
    priority VARCHAR(20), -- Low, High, Critical
    category VARCHAR(50),
    
    customer_id UUID REFERENCES customer.customers(id),
    assigned_to UUID REFERENCES identity.users(id),
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE,
    resolved_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_tickets_status_priority ON support.tickets(status, priority);
CREATE INDEX idx_tickets_assigned ON support.tickets(assigned_to, status);

CREATE TABLE support.ticket_messages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    ticket_id UUID REFERENCES support.tickets(id),
    sender_id UUID REFERENCES identity.users(id), -- Null if from external customer via email
    sender_name VARCHAR(100), -- For external senders
    message TEXT,
    is_internal BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE support.knowledge_base (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    title VARCHAR(200) NOT NULL,
    content TEXT,
    category VARCHAR(100),
    tags TEXT[],
    created_by UUID REFERENCES identity.users(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);


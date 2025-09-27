-- Tecno-Ecommerce OLTP Database Schema
-- PostgreSQL 14+ with partitioning, JSONB, and advanced indexing
-- Author: Tecno-Ecommerce Team
-- Date: September 2025
-- Version: 1.0

-- ASSUMPTIONS:
-- 1. PostgreSQL 14+ for declarative partitioning and advanced JSONB features
-- 2. UUID extension for unique identifiers across distributed systems
-- 3. Multi-location inventory management required
-- 4. High-volume transactional system with real-time updates
-- 5. Support for both B2C and B2B customers
-- 6. Custom PC build configurations and technical consulting services
-- 7. Colombian peso (COP) as primary currency

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "btree_gin";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- =============================================================================
-- CORE USER MANAGEMENT TABLES
-- =============================================================================

-- Users table: Supports both individual customers and company accounts
CREATE TABLE users (
    user_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email VARCHAR(255) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20),
    date_of_birth DATE,
    user_type VARCHAR(20) NOT NULL CHECK (user_type IN ('individual', 'company')),
    company_name VARCHAR(255),
    tax_id VARCHAR(50), -- NIT for companies in Colombia
    is_active BOOLEAN DEFAULT true,
    email_verified BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    last_login TIMESTAMP WITH TIME ZONE,
    preferences JSONB DEFAULT '{}', -- User preferences, notifications, etc.
    
    -- Constraints
    CONSTRAINT users_company_fields_check 
        CHECK ((user_type = 'company' AND company_name IS NOT NULL AND tax_id IS NOT NULL) 
               OR (user_type = 'individual'))
);

-- Addresses table: Supports multiple addresses per user
CREATE TABLE addresses (
    address_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    address_type VARCHAR(20) NOT NULL CHECK (address_type IN ('billing', 'shipping', 'both')),
    street_address VARCHAR(255) NOT NULL,
    city VARCHAR(100) NOT NULL,
    state_province VARCHAR(100) NOT NULL,
    postal_code VARCHAR(20) NOT NULL,
    country VARCHAR(50) NOT NULL DEFAULT 'Colombia',
    is_default BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- PRODUCT CATALOG TABLES
-- =============================================================================

-- Categories table: Hierarchical product categories
CREATE TABLE categories (
    category_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    parent_category_id UUID REFERENCES categories(category_id),
    name VARCHAR(100) NOT NULL,
    description TEXT,
    slug VARCHAR(100) UNIQUE NOT NULL,
    image_url VARCHAR(500),
    is_active BOOLEAN DEFAULT true,
    sort_order INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Suppliers table: Vendor management
CREATE TABLE suppliers (
    supplier_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    contact_email VARCHAR(255),
    contact_phone VARCHAR(20),
    address TEXT,
    tax_id VARCHAR(50),
    payment_terms INTEGER DEFAULT 30, -- Days
    is_active BOOLEAN DEFAULT true,
    rating DECIMAL(3,2) CHECK (rating >= 0 AND rating <= 5),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Products table: Main product catalog
CREATE TABLE products (
    product_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    sku VARCHAR(100) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    brand VARCHAR(100),
    category_id UUID REFERENCES categories(category_id),
    supplier_id UUID REFERENCES suppliers(supplier_id),
    base_price DECIMAL(12,2) NOT NULL CHECK (base_price >= 0),
    cost_price DECIMAL(12,2) CHECK (cost_price >= 0),
    weight_kg DECIMAL(8,3),
    dimensions JSONB, -- {length, width, height} in cm
    specifications JSONB, -- Technical specs as key-value pairs
    is_active BOOLEAN DEFAULT true,
    is_digital BOOLEAN DEFAULT false,
    requires_assembly BOOLEAN DEFAULT false,
    warranty_months INTEGER DEFAULT 12,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    
    -- Full text search
    search_vector tsvector GENERATED ALWAYS AS (
        to_tsvector('spanish', coalesce(name, '') || ' ' || coalesce(description, '') || ' ' || coalesce(brand, ''))
    ) STORED
);

-- Product variants: Different configurations of the same product
CREATE TABLE product_variants (
    variant_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    product_id UUID NOT NULL REFERENCES products(product_id) ON DELETE CASCADE,
    sku VARCHAR(100) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    attributes JSONB NOT NULL, -- Color, size, memory, etc.
    price_adjustment DECIMAL(12,2) DEFAULT 0,
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Product images
CREATE TABLE product_images (
    image_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    product_id UUID NOT NULL REFERENCES products(product_id) ON DELETE CASCADE,
    variant_id UUID REFERENCES product_variants(variant_id) ON DELETE CASCADE,
    url VARCHAR(500) NOT NULL,
    alt_text VARCHAR(255),
    is_primary BOOLEAN DEFAULT false,
    sort_order INTEGER DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- INVENTORY MANAGEMENT TABLES
-- =============================================================================

-- Warehouses/Locations: Multi-location inventory support
CREATE TABLE warehouses (
    warehouse_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    address TEXT NOT NULL,
    city VARCHAR(100) NOT NULL,
    state_province VARCHAR(100) NOT NULL,
    country VARCHAR(50) NOT NULL DEFAULT 'Colombia',
    is_active BOOLEAN DEFAULT true,
    warehouse_type VARCHAR(50) NOT NULL CHECK (warehouse_type IN ('main', 'regional', 'pickup_point')),
    capacity_cubic_meters DECIMAL(10,2),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Inventory table: Stock levels per product per location
CREATE TABLE inventory (
    inventory_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    product_id UUID NOT NULL REFERENCES products(product_id),
    variant_id UUID REFERENCES product_variants(variant_id),
    warehouse_id UUID NOT NULL REFERENCES warehouses(warehouse_id),
    quantity_available INTEGER NOT NULL DEFAULT 0 CHECK (quantity_available >= 0),
    quantity_reserved INTEGER NOT NULL DEFAULT 0 CHECK (quantity_reserved >= 0),
    quantity_damaged INTEGER NOT NULL DEFAULT 0 CHECK (quantity_damaged >= 0),
    reorder_point INTEGER DEFAULT 10,
    max_stock_level INTEGER DEFAULT 1000,
    last_restocked TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    
    -- Ensure unique combination per location
    UNIQUE(product_id, variant_id, warehouse_id)
);

-- Inventory movements: Audit trail for stock changes
CREATE TABLE inventory_movements (
    movement_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    inventory_id UUID NOT NULL REFERENCES inventory(inventory_id),
    movement_type VARCHAR(50) NOT NULL CHECK (movement_type IN ('in', 'out', 'transfer', 'adjustment', 'damage', 'return')),
    quantity INTEGER NOT NULL,
    reference_id UUID, -- Order ID, transfer ID, etc.
    reference_type VARCHAR(50), -- 'order', 'transfer', 'adjustment'
    notes TEXT,
    performed_by UUID REFERENCES users(user_id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (created_at);

-- Create partitions for inventory movements (monthly partitions)
CREATE TABLE inventory_movements_2025_q1 PARTITION OF inventory_movements
    FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');
CREATE TABLE inventory_movements_2025_q2 PARTITION OF inventory_movements
    FOR VALUES FROM ('2025-04-01') TO ('2025-07-01');
CREATE TABLE inventory_movements_2025_q3 PARTITION OF inventory_movements
    FOR VALUES FROM ('2025-07-01') TO ('2025-10-01');
CREATE TABLE inventory_movements_2025_q4 PARTITION OF inventory_movements
    FOR VALUES FROM ('2025-10-01') TO ('2026-01-01');

-- =============================================================================
-- ORDER MANAGEMENT TABLES
-- =============================================================================

-- Orders table: Main order entity (partitioned by date for performance)
CREATE TABLE orders (
    order_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_number VARCHAR(50) UNIQUE NOT NULL,
    user_id UUID NOT NULL REFERENCES users(user_id),
    order_status VARCHAR(50) NOT NULL DEFAULT 'pending' 
        CHECK (order_status IN ('pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled', 'returned')),
    order_type VARCHAR(50) NOT NULL DEFAULT 'standard'
        CHECK (order_type IN ('standard', 'custom_build', 'consultation')),
    subtotal DECIMAL(12,2) NOT NULL CHECK (subtotal >= 0),
    tax_amount DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
    shipping_cost DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (shipping_cost >= 0),
    discount_amount DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    total_amount DECIMAL(12,2) NOT NULL CHECK (total_amount >= 0),
    currency VARCHAR(3) DEFAULT 'COP',
    
    -- Addresses (denormalized for historical accuracy)
    billing_address JSONB NOT NULL,
    shipping_address JSONB NOT NULL,
    
    -- Metadata
    notes TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    confirmed_at TIMESTAMP WITH TIME ZONE,
    shipped_at TIMESTAMP WITH TIME ZONE,
    delivered_at TIMESTAMP WITH TIME ZONE
) PARTITION BY RANGE (created_at);

-- Create partitions for orders (monthly partitions for high volume)
CREATE TABLE orders_2025_01 PARTITION OF orders
    FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');
CREATE TABLE orders_2025_02 PARTITION OF orders
    FOR VALUES FROM ('2025-02-01') TO ('2025-03-01');
CREATE TABLE orders_2025_03 PARTITION OF orders
    FOR VALUES FROM ('2025-03-01') TO ('2025-04-01');
CREATE TABLE orders_2025_04 PARTITION OF orders
    FOR VALUES FROM ('2025-04-01') TO ('2025-05-01');
CREATE TABLE orders_2025_05 PARTITION OF orders
    FOR VALUES FROM ('2025-05-01') TO ('2025-06-01');
CREATE TABLE orders_2025_06 PARTITION OF orders
    FOR VALUES FROM ('2025-06-01') TO ('2025-07-01');
CREATE TABLE orders_2025_07 PARTITION OF orders
    FOR VALUES FROM ('2025-07-01') TO ('2025-08-01');
CREATE TABLE orders_2025_08 PARTITION OF orders
    FOR VALUES FROM ('2025-08-01') TO ('2025-09-01');
CREATE TABLE orders_2025_09 PARTITION OF orders
    FOR VALUES FROM ('2025-09-01') TO ('2025-10-01');
CREATE TABLE orders_2025_10 PARTITION OF orders
    FOR VALUES FROM ('2025-10-01') TO ('2025-11-01');
CREATE TABLE orders_2025_11 PARTITION OF orders
    FOR VALUES FROM ('2025-11-01') TO ('2025-12-01');
CREATE TABLE orders_2025_12 PARTITION OF orders
    FOR VALUES FROM ('2025-12-01') TO ('2026-01-01');

-- Order items: Products in each order
CREATE TABLE order_items (
    order_item_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES products(product_id),
    variant_id UUID REFERENCES product_variants(variant_id),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price DECIMAL(12,2) NOT NULL CHECK (unit_price >= 0),
    total_price DECIMAL(12,2) NOT NULL CHECK (total_price >= 0),
    configuration JSONB, -- For custom builds
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- CUSTOM PC BUILDS TABLES
-- =============================================================================

-- PC Build configurations: Pre-designed and custom builds
CREATE TABLE pc_builds (
    build_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    description TEXT,
    build_type VARCHAR(50) NOT NULL CHECK (build_type IN ('gaming', 'workstation', 'office', 'server', 'custom')),
    target_price_range VARCHAR(50), -- e.g., '1000000-2000000' COP
    performance_level VARCHAR(50) CHECK (performance_level IN ('basic', 'mid', 'high', 'extreme')),
    is_template BOOLEAN DEFAULT false, -- Template builds vs custom user builds
    created_by UUID REFERENCES users(user_id),
    is_public BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- PC Build components: Components in each build
CREATE TABLE pc_build_components (
    build_component_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    build_id UUID NOT NULL REFERENCES pc_builds(build_id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES products(product_id),
    variant_id UUID REFERENCES product_variants(variant_id),
    component_type VARCHAR(50) NOT NULL, -- CPU, GPU, RAM, etc.
    quantity INTEGER NOT NULL DEFAULT 1 CHECK (quantity > 0),
    is_required BOOLEAN DEFAULT true,
    compatibility_notes TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- =============================================================================
-- CONSULTATION AND SERVICES TABLES
-- =============================================================================

-- Consultation requests: Technical consulting services
CREATE TABLE consultations (
    consultation_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(user_id),
    consultation_type VARCHAR(50) NOT NULL 
        CHECK (consultation_type IN ('pc_build', 'network_setup', 'software_install', 'troubleshooting', 'custom')),
    title VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    priority VARCHAR(20) DEFAULT 'medium' CHECK (priority IN ('low', 'medium', 'high', 'urgent')),
    status VARCHAR(50) DEFAULT 'requested' 
        CHECK (status IN ('requested', 'assigned', 'in_progress', 'completed', 'cancelled')),
    estimated_hours DECIMAL(5,2),
    hourly_rate DECIMAL(10,2),
    total_estimate DECIMAL(12,2),
    actual_hours DECIMAL(5,2),
    final_cost DECIMAL(12,2),
    assigned_technician UUID REFERENCES users(user_id),
    scheduled_date TIMESTAMP WITH TIME ZONE,
    completed_date TIMESTAMP WITH TIME ZONE,
    customer_notes TEXT,
    technician_notes TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- SLA contracts: Service level agreements for B2B customers
CREATE TABLE sla_contracts (
    sla_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(user_id),
    contract_name VARCHAR(255) NOT NULL,
    service_level VARCHAR(50) NOT NULL CHECK (service_level IN ('basic', 'standard', 'premium', 'enterprise')),
    response_time_hours INTEGER NOT NULL,
    resolution_time_hours INTEGER NOT NULL,
    coverage_hours VARCHAR(50) DEFAULT '9x5', -- 9am-5pm, 5 days
    monthly_fee DECIMAL(12,2) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    is_active BOOLEAN DEFAULT true,
    auto_renew BOOLEAN DEFAULT false,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Support tickets: Customer support system
CREATE TABLE support_tickets (
    ticket_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    ticket_number VARCHAR(50) UNIQUE NOT NULL,
    user_id UUID NOT NULL REFERENCES users(user_id),
    assigned_technician UUID REFERENCES users(user_id),
    sla_id UUID REFERENCES sla_contracts(sla_id),
    category VARCHAR(50) NOT NULL,
    priority VARCHAR(20) DEFAULT 'medium' CHECK (priority IN ('low', 'medium', 'high', 'critical')),
    status VARCHAR(50) DEFAULT 'open' 
        CHECK (status IN ('open', 'in_progress', 'waiting_customer', 'resolved', 'closed')),
    subject VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    resolution TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    resolved_at TIMESTAMP WITH TIME ZONE,
    closed_at TIMESTAMP WITH TIME ZONE,
    
    -- SLA tracking
    sla_response_due TIMESTAMP WITH TIME ZONE,
    sla_resolution_due TIMESTAMP WITH TIME ZONE,
    first_response_at TIMESTAMP WITH TIME ZONE
);

-- =============================================================================
-- PAYMENT AND SHIPPING TABLES
-- =============================================================================

-- Payments: Payment tracking
CREATE TABLE payments (
    payment_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID NOT NULL REFERENCES orders(order_id),
    payment_method VARCHAR(50) NOT NULL 
        CHECK (payment_method IN ('credit_card', 'debit_card', 'bank_transfer', 'cash', 'financing')),
    payment_status VARCHAR(50) DEFAULT 'pending' 
        CHECK (payment_status IN ('pending', 'processing', 'completed', 'failed', 'refunded', 'cancelled')),
    amount DECIMAL(12,2) NOT NULL CHECK (amount > 0),
    currency VARCHAR(3) DEFAULT 'COP',
    transaction_id VARCHAR(255), -- External payment processor ID
    payment_gateway VARCHAR(50),
    gateway_response JSONB,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    processed_at TIMESTAMP WITH TIME ZONE,
    failed_at TIMESTAMP WITH TIME ZONE,
    failure_reason TEXT
);

-- Shipments: Shipping and delivery tracking
CREATE TABLE shipments (
    shipment_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID NOT NULL REFERENCES orders(order_id),
    warehouse_id UUID NOT NULL REFERENCES warehouses(warehouse_id),
    carrier VARCHAR(100) NOT NULL,
    tracking_number VARCHAR(255),
    shipping_method VARCHAR(50) NOT NULL,
    estimated_delivery DATE,
    actual_delivery TIMESTAMP WITH TIME ZONE,
    shipping_cost DECIMAL(10,2) NOT NULL DEFAULT 0,
    weight_kg DECIMAL(8,3),
    dimensions JSONB,
    status VARCHAR(50) DEFAULT 'preparing' 
        CHECK (status IN ('preparing', 'shipped', 'in_transit', 'out_for_delivery', 'delivered', 'failed', 'returned')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Returns: Product returns and refunds
CREATE TABLE returns (
    return_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id UUID NOT NULL REFERENCES orders(order_id),
    user_id UUID NOT NULL REFERENCES users(user_id),
    return_reason VARCHAR(50) NOT NULL,
    return_status VARCHAR(50) DEFAULT 'requested' 
        CHECK (return_status IN ('requested', 'approved', 'rejected', 'received', 'processed', 'refunded')),
    items JSONB NOT NULL, -- Array of returned items with quantities
    refund_amount DECIMAL(12,2),
    restocking_fee DECIMAL(12,2) DEFAULT 0,
    return_shipping_cost DECIMAL(12,2) DEFAULT 0,
    customer_notes TEXT,
    admin_notes TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    processed_at TIMESTAMP WITH TIME ZONE
);

-- =============================================================================
-- RECOMMENDATION SYSTEM TABLES
-- =============================================================================

-- Product recommendations: Batch-computed recommendations
CREATE TABLE product_recommendations (
    recommendation_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(user_id),
    product_id UUID NOT NULL REFERENCES products(product_id),
    recommendation_type VARCHAR(50) NOT NULL 
        CHECK (recommendation_type IN ('collaborative', 'content_based', 'trending', 'frequently_bought')),
    score DECIMAL(5,4) NOT NULL CHECK (score >= 0 AND score <= 1),
    reason TEXT,
    computed_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMP WITH TIME ZONE,
    
    UNIQUE(user_id, product_id, recommendation_type)
);

-- User interactions: Clickstream and behavior data for recommendations
CREATE TABLE user_interactions (
    interaction_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(user_id),
    session_id VARCHAR(255),
    interaction_type VARCHAR(50) NOT NULL 
        CHECK (interaction_type IN ('view', 'click', 'cart_add', 'cart_remove', 'purchase', 'search', 'review')),
    product_id UUID REFERENCES products(product_id),
    page_url VARCHAR(500),
    search_query VARCHAR(255),
    device_type VARCHAR(50),
    user_agent TEXT,
    ip_address INET,
    metadata JSONB,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (created_at);

-- Create partitions for user interactions (weekly partitions for high volume)
CREATE TABLE user_interactions_2025_w37 PARTITION OF user_interactions
    FOR VALUES FROM ('2025-09-08') TO ('2025-09-15');
CREATE TABLE user_interactions_2025_w38 PARTITION OF user_interactions
    FOR VALUES FROM ('2025-09-15') TO ('2025-09-22');
CREATE TABLE user_interactions_2025_w39 PARTITION OF user_interactions
    FOR VALUES FROM ('2025-09-22') TO ('2025-09-29');
CREATE TABLE user_interactions_2025_w40 PARTITION OF user_interactions
    FOR VALUES FROM ('2025-09-29') TO ('2025-10-06');

-- =============================================================================
-- AUDIT AND LOGGING TABLES
-- =============================================================================

-- Audit log: Track all critical operations
CREATE TABLE audit_log (
    audit_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    table_name VARCHAR(100) NOT NULL,
    record_id UUID NOT NULL,
    operation VARCHAR(20) NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    old_values JSONB,
    new_values JSONB,
    changed_by UUID REFERENCES users(user_id),
    changed_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    ip_address INET,
    user_agent TEXT
) PARTITION BY RANGE (changed_at);

-- Create partitions for audit log (monthly partitions)
CREATE TABLE audit_log_2025_q3 PARTITION OF audit_log
    FOR VALUES FROM ('2025-07-01') TO ('2025-10-01');
CREATE TABLE audit_log_2025_q4 PARTITION OF audit_log
    FOR VALUES FROM ('2025-10-01') TO ('2026-01-01');

-- System events: Application events and metrics
CREATE TABLE system_events (
    event_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    event_type VARCHAR(100) NOT NULL,
    event_category VARCHAR(50) NOT NULL,
    severity VARCHAR(20) DEFAULT 'info' CHECK (severity IN ('debug', 'info', 'warning', 'error', 'critical')),
    message TEXT NOT NULL,
    metadata JSONB,
    source_system VARCHAR(100),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (created_at);

-- Create partitions for system events (daily partitions for very high volume)
CREATE TABLE system_events_2025_09_15 PARTITION OF system_events
    FOR VALUES FROM ('2025-09-15') TO ('2025-09-16');
CREATE TABLE system_events_2025_09_16 PARTITION OF system_events
    FOR VALUES FROM ('2025-09-16') TO ('2025-09-17');
CREATE TABLE system_events_2025_09_17 PARTITION OF system_events
    FOR VALUES FROM ('2025-09-17') TO ('2025-09-18');
CREATE TABLE system_events_2025_09_18 PARTITION OF system_events
    FOR VALUES FROM ('2025-09-18') TO ('2025-09-19');
CREATE TABLE system_events_2025_09_19 PARTITION OF system_events
    FOR VALUES FROM ('2025-09-19') TO ('2025-09-20');
CREATE TABLE system_events_2025_09_20 PARTITION OF system_events
    FOR VALUES FROM ('2025-09-20') TO ('2025-09-21');

-- =============================================================================
-- INDEXES FOR PERFORMANCE OPTIMIZATION
-- =============================================================================

-- Users table indexes
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_type_active ON users(user_type, is_active);
CREATE INDEX idx_users_created_at ON users USING BRIN(created_at);

-- Addresses table indexes
CREATE INDEX idx_addresses_user_id ON addresses(user_id);
CREATE INDEX idx_addresses_user_type ON addresses(user_id, address_type);

-- Categories table indexes
CREATE INDEX idx_categories_parent ON categories(parent_category_id);
CREATE INDEX idx_categories_slug ON categories(slug);
CREATE INDEX idx_categories_active ON categories(is_active);

-- Products table indexes
CREATE INDEX idx_products_sku ON products(sku);
CREATE INDEX idx_products_category ON products(category_id);
CREATE INDEX idx_products_supplier ON products(supplier_id);
CREATE INDEX idx_products_active ON products(is_active);
CREATE INDEX idx_products_price ON products(base_price);
CREATE INDEX idx_products_search ON products USING GIN(search_vector);
CREATE INDEX idx_products_specs ON products USING GIN(specifications);
CREATE INDEX idx_products_created_at ON products USING BRIN(created_at);

-- Product variants indexes
CREATE INDEX idx_variants_product ON product_variants(product_id);
CREATE INDEX idx_variants_sku ON product_variants(sku);
CREATE INDEX idx_variants_attributes ON product_variants USING GIN(attributes);

-- Inventory table indexes
CREATE INDEX idx_inventory_product_warehouse ON inventory(product_id, warehouse_id);
CREATE INDEX idx_inventory_warehouse ON inventory(warehouse_id);
CREATE INDEX idx_inventory_low_stock ON inventory(warehouse_id, quantity_available) 
    WHERE quantity_available <= reorder_point;

-- Inventory movements indexes (on partitioned table)
CREATE INDEX idx_inventory_movements_inventory ON inventory_movements(inventory_id, created_at);
CREATE INDEX idx_inventory_movements_reference ON inventory_movements(reference_id, reference_type);
CREATE INDEX idx_inventory_movements_type_date ON inventory_movements(movement_type, created_at);

-- Orders table indexes (applied to each partition)
CREATE INDEX idx_orders_user ON orders(user_id, created_at);
CREATE INDEX idx_orders_status ON orders(order_status, created_at);
CREATE INDEX idx_orders_number ON orders(order_number);
CREATE INDEX idx_orders_type ON orders(order_type, created_at);

-- Order items indexes
CREATE INDEX idx_order_items_order ON order_items(order_id);
CREATE INDEX idx_order_items_product ON order_items(product_id);

-- PC builds indexes
CREATE INDEX idx_pc_builds_type ON pc_builds(build_type, is_public);
CREATE INDEX idx_pc_builds_creator ON pc_builds(created_by);
CREATE INDEX idx_pc_build_components_build ON pc_build_components(build_id);
CREATE INDEX idx_pc_build_components_product ON pc_build_components(product_id);

-- Consultations indexes
CREATE INDEX idx_consultations_user ON consultations(user_id);
CREATE INDEX idx_consultations_technician ON consultations(assigned_technician);
CREATE INDEX idx_consultations_status_type ON consultations(status, consultation_type);
CREATE INDEX idx_consultations_scheduled ON consultations(scheduled_date) WHERE scheduled_date IS NOT NULL;

-- Support tickets indexes
CREATE INDEX idx_tickets_user ON support_tickets(user_id);
CREATE INDEX idx_tickets_technician ON support_tickets(assigned_technician);
CREATE INDEX idx_tickets_status_priority ON support_tickets(status, priority);
CREATE INDEX idx_tickets_sla_due ON support_tickets(sla_resolution_due) WHERE sla_resolution_due IS NOT NULL;
CREATE INDEX idx_tickets_number ON support_tickets(ticket_number);

-- Payments indexes
CREATE INDEX idx_payments_order ON payments(order_id);
CREATE INDEX idx_payments_status ON payments(payment_status, created_at);
CREATE INDEX idx_payments_transaction ON payments(transaction_id) WHERE transaction_id IS NOT NULL;

-- Shipments indexes
CREATE INDEX idx_shipments_order ON shipments(order_id);
CREATE INDEX idx_shipments_tracking ON shipments(tracking_number) WHERE tracking_number IS NOT NULL;
CREATE INDEX idx_shipments_status ON shipments(status, created_at);

-- Recommendations indexes
CREATE INDEX idx_recommendations_user_type ON product_recommendations(user_id, recommendation_type);
CREATE INDEX idx_recommendations_product ON product_recommendations(product_id);
CREATE INDEX idx_recommendations_score ON product_recommendations(user_id, score DESC);
CREATE INDEX idx_recommendations_expires ON product_recommendations(expires_at) WHERE expires_at IS NOT NULL;

-- User interactions indexes (on partitioned table)
CREATE INDEX idx_interactions_user_time ON user_interactions(user_id, created_at);
CREATE INDEX idx_interactions_product ON user_interactions(product_id, interaction_type);
CREATE INDEX idx_interactions_session ON user_interactions(session_id, created_at);

-- Audit log indexes (on partitioned table)
CREATE INDEX idx_audit_table_record ON audit_log(table_name, record_id);
CREATE INDEX idx_audit_user_time ON audit_log(changed_by, changed_at);

-- System events indexes (on partitioned table)
CREATE INDEX idx_events_type_time ON system_events(event_type, created_at);
CREATE INDEX idx_events_category_severity ON system_events(event_category, severity);

-- =============================================================================
-- TRIGGERS AND FUNCTIONS
-- =============================================================================

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Apply updated_at triggers to relevant tables
CREATE TRIGGER update_users_updated_at BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_addresses_updated_at BEFORE UPDATE ON addresses
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_categories_updated_at BEFORE UPDATE ON categories
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_suppliers_updated_at BEFORE UPDATE ON suppliers
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_products_updated_at BEFORE UPDATE ON products
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_product_variants_updated_at BEFORE UPDATE ON product_variants
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_warehouses_updated_at BEFORE UPDATE ON warehouses
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_inventory_updated_at BEFORE UPDATE ON inventory
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_orders_updated_at BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_pc_builds_updated_at BEFORE UPDATE ON pc_builds
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_consultations_updated_at BEFORE UPDATE ON consultations
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_sla_contracts_updated_at BEFORE UPDATE ON sla_contracts
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_support_tickets_updated_at BEFORE UPDATE ON support_tickets
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_shipments_updated_at BEFORE UPDATE ON shipments
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_returns_updated_at BEFORE UPDATE ON returns
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Function to automatically create audit log entries
CREATE OR REPLACE FUNCTION create_audit_log()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        INSERT INTO audit_log (table_name, record_id, operation, old_values, changed_by, ip_address)
        VALUES (TG_TABLE_NAME, OLD.id, TG_OP, row_to_json(OLD), current_setting('app.current_user_id', true)::UUID, inet_client_addr());
        RETURN OLD;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_log (table_name, record_id, operation, old_values, new_values, changed_by, ip_address)
        VALUES (TG_TABLE_NAME, NEW.id, TG_OP, row_to_json(OLD), row_to_json(NEW), current_setting('app.current_user_id', true)::UUID, inet_client_addr());
        RETURN NEW;
    ELSIF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, record_id, operation, new_values, changed_by, ip_address)
        VALUES (TG_TABLE_NAME, NEW.id, TG_OP, row_to_json(NEW), current_setting('app.current_user_id', true)::UUID, inet_client_addr());
        RETURN NEW;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- =============================================================================
-- VIEWS FOR COMMON QUERIES
-- =============================================================================

-- Product inventory view with stock levels across all warehouses
CREATE VIEW v_product_inventory AS
SELECT 
    p.product_id,
    p.sku,
    p.name,
    p.brand,
    c.name AS category_name,
    SUM(i.quantity_available) AS total_available,
    SUM(i.quantity_reserved) AS total_reserved,
    COUNT(DISTINCT w.warehouse_id) AS warehouses_count,
    MIN(CASE WHEN i.quantity_available > 0 THEN w.name END) AS first_available_warehouse
FROM products p
LEFT JOIN categories c ON p.category_id = c.category_id
LEFT JOIN inventory i ON p.product_id = i.product_id
LEFT JOIN warehouses w ON i.warehouse_id = w.warehouse_id
WHERE p.is_active = true
GROUP BY p.product_id, p.sku, p.name, p.brand, c.name;

-- Order summary view with customer and payment information
CREATE VIEW v_order_summary AS
SELECT 
    o.order_id,
    o.order_number,
    o.order_status,
    o.order_type,
    o.total_amount,
    o.created_at,
    u.first_name || ' ' || u.last_name AS customer_name,
    u.email AS customer_email,
    u.user_type,
    COUNT(oi.order_item_id) AS items_count,
    p.payment_status,
    s.status AS shipment_status
FROM orders o
JOIN users u ON o.user_id = u.user_id
LEFT JOIN order_items oi ON o.order_id = oi.order_id
LEFT JOIN payments p ON o.order_id = p.order_id
LEFT JOIN shipments s ON o.order_id = s.order_id
GROUP BY o.order_id, o.order_number, o.order_status, o.order_type, o.total_amount, 
         o.created_at, u.first_name, u.last_name, u.email, u.user_type, p.payment_status, s.status;

-- Support ticket SLA tracking view
CREATE VIEW v_ticket_sla_status AS
SELECT 
    t.ticket_id,
    t.ticket_number,
    t.status,
    t.priority,
    t.created_at,
    t.sla_response_due,
    t.sla_resolution_due,
    t.first_response_at,
    t.resolved_at,
    CASE 
        WHEN t.first_response_at IS NULL AND t.sla_response_due < CURRENT_TIMESTAMP THEN 'response_overdue'
        WHEN t.resolved_at IS NULL AND t.sla_resolution_due < CURRENT_TIMESTAMP THEN 'resolution_overdue'
        WHEN t.resolved_at IS NOT NULL THEN 'resolved'
        ELSE 'on_track'
    END AS sla_status,
    EXTRACT(epoch FROM (COALESCE(t.first_response_at, CURRENT_TIMESTAMP) - t.created_at))/3600 AS response_time_hours,
    EXTRACT(epoch FROM (COALESCE(t.resolved_at, CURRENT_TIMESTAMP) - t.created_at))/3600 AS resolution_time_hours
FROM support_tickets t
LEFT JOIN sla_contracts s ON t.sla_id = s.sla_id;

-- =============================================================================
-- PERFORMANCE OPTIMIZATION NOTES
-- =============================================================================

/*
PARTITIONING STRATEGY:
1. Orders: Monthly partitions based on created_at (high volume)
2. User interactions: Weekly partitions (very high volume clickstream data)
3. Inventory movements: Quarterly partitions (moderate volume)
4. Audit log: Quarterly partitions (moderate volume)
5. System events: Daily partitions (very high volume logs)

INDEXING STRATEGY:
1. B-tree indexes for exact lookups and range queries
2. GIN indexes for JSONB columns and full-text search
3. BRIN indexes for time-series data (created_at columns)
4. Partial indexes for filtered queries (e.g., active records only)
5. Composite indexes for common query patterns

QUERY OPTIMIZATION:
1. Use connection pooling (PgBouncer)
2. Read replicas for analytics and reporting
3. Materialized views for complex aggregations
4. Query result caching (Redis)
5. Proper use of EXPLAIN ANALYZE for query tuning

SCALING CONSIDERATIONS:
1. Horizontal partitioning (sharding) by user_id or geographical region
2. Read replicas in different regions
3. Hot-standby for high availability
4. Regular VACUUM and ANALYZE for maintenance
5. Monitor slow query log and pg_stat_statements
*/

-- Grant permissions (example for application role)
-- CREATE ROLE tecno_ecommerce_app WITH LOGIN PASSWORD 'your_secure_password';
-- GRANT CONNECT ON DATABASE tecno_ecommerce TO tecno_ecommerce_app;
-- GRANT USAGE ON SCHEMA public TO tecno_ecommerce_app;
-- GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO tecno_ecommerce_app;
-- GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO tecno_ecommerce_app;
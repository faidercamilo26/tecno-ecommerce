-- Tecno-Ecommerce Data Warehouse Schema
-- Star Schema Design for Business Intelligence and Analytics
-- PostgreSQL implementation with materialized views and aggregation tables
-- Author: Tecno-Ecommerce Team
-- Date: September 2025
-- Version: 1.0

-- ASSUMPTIONS:
-- 1. Separate analytical database or schema for OLAP workloads
-- 2. ETL processes populate these tables from OLTP system
-- 3. Time-based partitioning for large fact tables
-- 4. Pre-aggregated tables for common business metrics
-- 5. Columnar storage consideration for fact tables (e.g., using cstore_fdw)

-- =============================================================================
-- DIMENSION TABLES
-- =============================================================================

-- Time dimension: Comprehensive date/time attributes
CREATE TABLE dim_time (
    time_key INTEGER PRIMARY KEY, -- YYYYMMDD format
    date_actual DATE NOT NULL,
    day_of_week INTEGER NOT NULL,
    day_name VARCHAR(10) NOT NULL,
    day_of_month INTEGER NOT NULL,
    day_of_year INTEGER NOT NULL,
    week_of_year INTEGER NOT NULL,
    month_number INTEGER NOT NULL,
    month_name VARCHAR(10) NOT NULL,
    quarter_number INTEGER NOT NULL,
    quarter_name VARCHAR(2) NOT NULL,
    year_number INTEGER NOT NULL,
    is_weekend BOOLEAN NOT NULL,
    is_holiday BOOLEAN DEFAULT FALSE,
    holiday_name VARCHAR(100),
    fiscal_year INTEGER,
    fiscal_quarter INTEGER,
    fiscal_month INTEGER,
    season VARCHAR(10), -- Spring, Summer, Fall, Winter
    is_business_day BOOLEAN NOT NULL
);

-- Customer dimension: Customer attributes for analysis
CREATE TABLE dim_customer (
    customer_key SERIAL PRIMARY KEY,
    customer_id UUID NOT NULL, -- Source system ID
    customer_type VARCHAR(20) NOT NULL, -- individual, company
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    full_name VARCHAR(201),
    company_name VARCHAR(255),
    email VARCHAR(255),
    phone VARCHAR(20),
    age_group VARCHAR(20), -- 18-25, 26-35, 36-45, 46-55, 55+
    gender VARCHAR(10),
    city VARCHAR(100),
    state_province VARCHAR(100),
    country VARCHAR(50),
    postal_code VARCHAR(20),
    registration_date DATE,
    first_purchase_date DATE,
    customer_lifetime_value DECIMAL(12,2),
    total_orders INTEGER DEFAULT 0,
    total_spent DECIMAL(12,2) DEFAULT 0,
    customer_segment VARCHAR(50), -- VIP, Regular, New, Inactive
    acquisition_channel VARCHAR(50),
    is_active BOOLEAN DEFAULT TRUE,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    -- SCD Type 2 fields
    effective_date DATE NOT NULL DEFAULT CURRENT_DATE,
    expiry_date DATE DEFAULT '9999-12-31',
    is_current BOOLEAN DEFAULT TRUE,
    version INTEGER DEFAULT 1
);

-- Product dimension: Product attributes for analysis
CREATE TABLE dim_product (
    product_key SERIAL PRIMARY KEY,
    product_id UUID NOT NULL, -- Source system ID
    variant_id UUID, -- NULL for base product
    sku VARCHAR(100) NOT NULL,
    product_name VARCHAR(255) NOT NULL,
    variant_name VARCHAR(255),
    brand VARCHAR(100),
    category_level_1 VARCHAR(100),
    category_level_2 VARCHAR(100),
    category_level_3 VARCHAR(100),
    category_hierarchy VARCHAR(300),
    supplier_name VARCHAR(255),
    base_price DECIMAL(12,2),
    cost_price DECIMAL(12,2),
    margin_percentage DECIMAL(5,2),
    weight_kg DECIMAL(8,3),
    length_cm DECIMAL(8,2),
    width_cm DECIMAL(8,2),
    height_cm DECIMAL(8,2),
    volume_cm3 DECIMAL(12,2),
    is_digital BOOLEAN DEFAULT FALSE,
    requires_assembly BOOLEAN DEFAULT FALSE,
    warranty_months INTEGER,
    product_age_days INTEGER, -- Days since product creation
    product_lifecycle_stage VARCHAR(20), -- New, Growth, Mature, Decline
    is_active BOOLEAN DEFAULT TRUE,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    -- Technical specifications (denormalized for analysis)
    cpu_brand VARCHAR(50),
    cpu_model VARCHAR(100),
    gpu_brand VARCHAR(50),
    gpu_model VARCHAR(100),
    ram_size_gb INTEGER,
    storage_type VARCHAR(20), -- SSD, HDD, NVMe
    storage_capacity_gb INTEGER,
    
    -- SCD Type 2 fields
    effective_date DATE NOT NULL DEFAULT CURRENT_DATE,
    expiry_date DATE DEFAULT '9999-12-31',
    is_current BOOLEAN DEFAULT TRUE,
    version INTEGER DEFAULT 1
);

-- Store/Location dimension: Warehouse and location analysis
CREATE TABLE dim_location (
    location_key SERIAL PRIMARY KEY,
    location_id UUID NOT NULL, -- Source system warehouse_id
    location_name VARCHAR(255) NOT NULL,
    location_type VARCHAR(50), -- main, regional, pickup_point
    address TEXT,
    city VARCHAR(100),
    state_province VARCHAR(100),
    country VARCHAR(50),
    region VARCHAR(50), -- North, South, East, West, Central
    time_zone VARCHAR(50),
    capacity_cubic_meters DECIMAL(10,2),
    operational_since DATE,
    is_active BOOLEAN DEFAULT TRUE,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Technician dimension: Service staff analysis
CREATE TABLE dim_technician (
    technician_key SERIAL PRIMARY KEY,
    technician_id UUID NOT NULL, -- Source system user_id
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    full_name VARCHAR(201),
    email VARCHAR(255),
    phone VARCHAR(20),
    specializations TEXT[], -- Array of specialization areas
    certification_level VARCHAR(50),
    hire_date DATE,
    years_experience INTEGER,
    hourly_rate DECIMAL(10,2),
    performance_rating DECIMAL(3,2),
    location_key INTEGER REFERENCES dim_location(location_key),
    is_active BOOLEAN DEFAULT TRUE,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    -- SCD Type 2 fields
    effective_date DATE NOT NULL DEFAULT CURRENT_DATE,
    expiry_date DATE DEFAULT '9999-12-31',
    is_current BOOLEAN DEFAULT TRUE,
    version INTEGER DEFAULT 1
);

-- Service Type dimension: Categories of services offered
CREATE TABLE dim_service_type (
    service_type_key SERIAL PRIMARY KEY,
    service_type_id VARCHAR(50) NOT NULL, -- consultation_type from source
    service_name VARCHAR(100) NOT NULL,
    service_category VARCHAR(50),
    description TEXT,
    base_hourly_rate DECIMAL(10,2),
    typical_duration_hours DECIMAL(5,2),
    skill_level_required VARCHAR(20), -- Basic, Intermediate, Advanced, Expert
    is_active BOOLEAN DEFAULT TRUE
);

-- Payment Method dimension: Payment analysis
CREATE TABLE dim_payment_method (
    payment_method_key SERIAL PRIMARY KEY,
    payment_method_id VARCHAR(50) NOT NULL,
    payment_method_name VARCHAR(100) NOT NULL,
    payment_category VARCHAR(50), -- Card, Transfer, Cash, Financing
    processing_fee_percentage DECIMAL(5,4),
    is_instant BOOLEAN DEFAULT TRUE,
    requires_verification BOOLEAN DEFAULT FALSE,
    is_active BOOLEAN DEFAULT TRUE
);

-- =============================================================================
-- FACT TABLES
-- =============================================================================

-- Fact Sales: Core sales transactions
CREATE TABLE fact_sales (
    sales_key BIGSERIAL PRIMARY KEY,
    
    -- Dimension foreign keys
    time_key INTEGER NOT NULL REFERENCES dim_time(time_key),
    customer_key INTEGER NOT NULL REFERENCES dim_customer(customer_key),
    product_key INTEGER NOT NULL REFERENCES dim_product(product_key),
    location_key INTEGER NOT NULL REFERENCES dim_location(location_key),
    payment_method_key INTEGER REFERENCES dim_payment_method(payment_method_key),
    
    -- Degenerate dimensions (direct from source)
    order_id UUID NOT NULL,
    order_number VARCHAR(50) NOT NULL,
    order_item_id UUID NOT NULL,
    
    -- Measures
    quantity INTEGER NOT NULL,
    unit_price DECIMAL(12,2) NOT NULL,
    extended_price DECIMAL(12,2) NOT NULL, -- quantity * unit_price
    unit_cost DECIMAL(12,2),
    extended_cost DECIMAL(12,2), -- quantity * unit_cost
    gross_margin DECIMAL(12,2), -- extended_price - extended_cost
    discount_amount DECIMAL(12,2) DEFAULT 0,
    tax_amount DECIMAL(12,2) DEFAULT 0,
    shipping_cost DECIMAL(12,2) DEFAULT 0,
    
    -- Additional measures
    is_returned BOOLEAN DEFAULT FALSE,
    return_date DATE,
    return_amount DECIMAL(12,2),
    
    -- Metadata
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (time_key);

-- Create partitions for fact_sales (quarterly)
CREATE TABLE fact_sales_2025_q1 PARTITION OF fact_sales
    FOR VALUES FROM (20250101) TO (20250401);
CREATE TABLE fact_sales_2025_q2 PARTITION OF fact_sales
    FOR VALUES FROM (20250401) TO (20250701);
CREATE TABLE fact_sales_2025_q3 PARTITION OF fact_sales
    FOR VALUES FROM (20250701) TO (20251001);
CREATE TABLE fact_sales_2025_q4 PARTITION OF fact_sales
    FOR VALUES FROM (20251001) TO (20260101);

-- Fact Inventory: Daily inventory snapshots
CREATE TABLE fact_inventory (
    inventory_key BIGSERIAL PRIMARY KEY,
    
    -- Dimension foreign keys
    time_key INTEGER NOT NULL REFERENCES dim_time(time_key),
    product_key INTEGER NOT NULL REFERENCES dim_product(product_key),
    location_key INTEGER NOT NULL REFERENCES dim_location(location_key),
    
    -- Measures
    quantity_available INTEGER NOT NULL DEFAULT 0,
    quantity_reserved INTEGER NOT NULL DEFAULT 0,
    quantity_damaged INTEGER NOT NULL DEFAULT 0,
    quantity_total INTEGER NOT NULL DEFAULT 0, -- available + reserved + damaged
    reorder_point INTEGER DEFAULT 0,
    max_stock_level INTEGER DEFAULT 0,
    
    -- Calculated measures
    days_of_supply DECIMAL(8,2), -- Based on average daily sales
    stock_turnover_ratio DECIMAL(8,4),
    carrying_cost DECIMAL(12,2),
    
    -- Stock status flags
    is_out_of_stock BOOLEAN DEFAULT FALSE,
    is_low_stock BOOLEAN DEFAULT FALSE, -- Below reorder point
    is_overstock BOOLEAN DEFAULT FALSE, -- Above max level
    
    -- Metadata
    snapshot_date DATE NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    UNIQUE(time_key, product_key, location_key)
) PARTITION BY RANGE (time_key);

-- Create partitions for fact_inventory (monthly)
CREATE TABLE fact_inventory_2025_01 PARTITION OF fact_inventory
    FOR VALUES FROM (20250101) TO (20250201);
CREATE TABLE fact_inventory_2025_02 PARTITION OF fact_inventory
    FOR VALUES FROM (20250201) TO (20250301);
CREATE TABLE fact_inventory_2025_03 PARTITION OF fact_inventory
    FOR VALUES FROM (20250301) TO (20250401);

-- Fact Services: Technical consultation and support services
CREATE TABLE fact_services (
    service_key BIGSERIAL PRIMARY KEY,
    
    -- Dimension foreign keys
    time_key INTEGER NOT NULL REFERENCES dim_time(time_key),
    customer_key INTEGER NOT NULL REFERENCES dim_customer(customer_key),
    technician_key INTEGER NOT NULL REFERENCES dim_technician(technician_key),
    service_type_key INTEGER NOT NULL REFERENCES dim_service_type(service_type_key),
    location_key INTEGER REFERENCES dim_location(location_key),
    
    -- Degenerate dimensions
    consultation_id UUID NOT NULL,
    ticket_id UUID,
    sla_contract_id UUID,
    
    -- Measures
    estimated_hours DECIMAL(5,2),
    actual_hours DECIMAL(5,2),
    hourly_rate DECIMAL(10,2),
    total_revenue DECIMAL(12,2),
    
    -- SLA measures
    response_time_hours DECIMAL(8,2),
    resolution_time_hours DECIMAL(8,2),
    sla_response_target_hours INTEGER,
    sla_resolution_target_hours INTEGER,
    
    -- Performance indicators
    is_sla_response_met BOOLEAN,
    is_sla_resolution_met BOOLEAN,
    customer_satisfaction_score DECIMAL(3,2), -- 1-5 scale
    
    -- Status measures
    is_completed BOOLEAN DEFAULT FALSE,
    is_cancelled BOOLEAN DEFAULT FALSE,
    completion_date DATE,
    
    -- Metadata
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (time_key);

-- Create partitions for fact_services
CREATE TABLE fact_services_2025_q3 PARTITION OF fact_services
    FOR VALUES FROM (20250701) TO (20251001);
CREATE TABLE fact_services_2025_q4 PARTITION OF fact_services
    FOR VALUES FROM (20251001) TO (20260101);

-- Fact User Interactions: Website and app usage analytics
CREATE TABLE fact_user_interactions (
    interaction_key BIGSERIAL PRIMARY KEY,
    
    -- Dimension foreign keys
    time_key INTEGER NOT NULL REFERENCES dim_time(time_key),
    customer_key INTEGER REFERENCES dim_customer(customer_key), -- NULL for anonymous users
    product_key INTEGER REFERENCES dim_product(product_key),
    
    -- Degenerate dimensions
    session_id VARCHAR(255),
    interaction_id UUID NOT NULL,
    
    -- Interaction details
    interaction_type VARCHAR(50) NOT NULL, -- view, click, cart_add, etc.
    page_url VARCHAR(500),
    search_query VARCHAR(255),
    device_type VARCHAR(50),
    device_category VARCHAR(20), -- Mobile, Desktop, Tablet
    browser VARCHAR(50),
    operating_system VARCHAR(50),
    
    -- Geographic data
    country VARCHAR(50),
    state_province VARCHAR(100),
    city VARCHAR(100),
    
    -- Measures
    session_duration_seconds INTEGER,
    page_views_in_session INTEGER,
    bounce_rate DECIMAL(5,4), -- For session-ending interactions
    
    -- Conversion indicators
    led_to_cart_add BOOLEAN DEFAULT FALSE,
    led_to_purchase BOOLEAN DEFAULT FALSE,
    purchase_value DECIMAL(12,2),
    
    -- Metadata
    interaction_timestamp TIMESTAMP NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) PARTITION BY RANGE (time_key);

-- Create partitions for fact_user_interactions (weekly for high volume)
CREATE TABLE fact_user_interactions_2025_w37 PARTITION OF fact_user_interactions
    FOR VALUES FROM (20250908) TO (20250915);
CREATE TABLE fact_user_interactions_2025_w38 PARTITION OF fact_user_interactions
    FOR VALUES FROM (20250915) TO (20250922);
CREATE TABLE fact_user_interactions_2025_w39 PARTITION OF fact_user_interactions
    FOR VALUES FROM (20250922) TO (20250929);

-- =============================================================================
-- AGGREGATE TABLES (OLAP CUBES)
-- =============================================================================

-- Daily sales summary by product and location
CREATE TABLE agg_daily_sales (
    summary_date DATE NOT NULL,
    product_key INTEGER NOT NULL REFERENCES dim_product(product_key),
    location_key INTEGER NOT NULL REFERENCES dim_location(location_key),
    
    -- Aggregated measures
    total_quantity INTEGER NOT NULL DEFAULT 0,
    total_revenue DECIMAL(14,2) NOT NULL DEFAULT 0,
    total_cost DECIMAL(14,2) NOT NULL DEFAULT 0,
    total_margin DECIMAL(14,2) NOT NULL DEFAULT 0,
    total_orders INTEGER NOT NULL DEFAULT 0,
    unique_customers INTEGER NOT NULL DEFAULT 0,
    
    -- Calculated measures
    average_order_value DECIMAL(12,2),
    average_selling_price DECIMAL(12,2),
    margin_percentage DECIMAL(5,2),
    
    -- Metadata
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (summary_date, product_key, location_key)
) PARTITION BY RANGE (summary_date);

-- Monthly customer summary
CREATE TABLE agg_monthly_customers (
    summary_month DATE NOT NULL, -- First day of month
    customer_key INTEGER NOT NULL REFERENCES dim_customer(customer_key),
    
    -- Activity measures
    total_orders INTEGER NOT NULL DEFAULT 0,
    total_spent DECIMAL(12,2) NOT NULL DEFAULT 0,
    total_items INTEGER NOT NULL DEFAULT 0,
    unique_products INTEGER NOT NULL DEFAULT 0,
    
    -- Behavioral measures
    days_since_last_order INTEGER,
    average_order_value DECIMAL(12,2),
    order_frequency DECIMAL(8,4), -- Orders per month
    
    -- Service measures
    support_tickets INTEGER DEFAULT 0,
    consultation_hours DECIMAL(8,2) DEFAULT 0,
    satisfaction_score DECIMAL(3,2),
    
    -- Customer status
    is_new_customer BOOLEAN DEFAULT FALSE,
    is_returning_customer BOOLEAN DEFAULT FALSE,
    is_churned BOOLEAN DEFAULT FALSE,
    churn_risk_score DECIMAL(5,4), -- 0-1 scale
    
    -- Metadata
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (summary_month, customer_key)
) PARTITION BY RANGE (summary_month);

-- Weekly product performance summary
CREATE TABLE agg_weekly_products (
    summary_week DATE NOT NULL, -- Monday of the week
    product_key INTEGER NOT NULL REFERENCES dim_product(product_key),
    
    -- Sales measures
    units_sold INTEGER NOT NULL DEFAULT 0,
    revenue DECIMAL(12,2) NOT NULL DEFAULT 0,
    margin DECIMAL(12,2) NOT NULL DEFAULT 0,
    orders_count INTEGER NOT NULL DEFAULT 0,
    
    -- Inventory measures
    avg_stock_level DECIMAL(10,2),
    stockout_days INTEGER DEFAULT 0,
    inventory_turns DECIMAL(8,4),
    
    -- Customer interaction measures
    page_views INTEGER DEFAULT 0,
    unique_viewers INTEGER DEFAULT 0,
    cart_additions INTEGER DEFAULT 0,
    conversion_rate DECIMAL(5,4), -- sales / page_views
    
    -- Performance indicators
    rank_by_revenue INTEGER,
    rank_by_units INTEGER,
    rank_by_margin INTEGER,
    is_trending_up BOOLEAN DEFAULT FALSE,
    growth_rate_revenue DECIMAL(8,4), -- Week over week
    
    -- Metadata
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    PRIMARY KEY (summary_week, product_key)
) PARTITION BY RANGE (summary_week);

-- =============================================================================
-- MATERIALIZED VIEWS FOR COMMON BUSINESS QUERIES
-- =============================================================================

-- Top selling products by revenue (last 30 days)
CREATE MATERIALIZED VIEW mv_top_products_revenue AS
SELECT 
    dp.product_key,
    dp.sku,
    dp.product_name,
    dp.brand,
    dp.category_level_1,
    SUM(fs.extended_price) AS total_revenue,
    SUM(fs.quantity) AS total_quantity,
    COUNT(DISTINCT fs.order_id) AS total_orders,
    AVG(fs.unit_price) AS avg_price,
    SUM(fs.gross_margin) AS total_margin,
    (SUM(fs.gross_margin) / NULLIF(SUM(fs.extended_price), 0) * 100) AS margin_percentage
FROM fact_sales fs
JOIN dim_product dp ON fs.product_key = dp.product_key
JOIN dim_time dt ON fs.time_key = dt.time_key
WHERE dt.date_actual >= CURRENT_DATE - INTERVAL '30 days'
    AND dp.is_current = TRUE
GROUP BY dp.product_key, dp.sku, dp.product_name, dp.brand, dp.category_level_1
ORDER BY total_revenue DESC;

-- Customer lifetime value analysis
CREATE MATERIALIZED VIEW mv_customer_ltv AS
SELECT 
    dc.customer_key,
    dc.customer_id,
    dc.full_name,
    dc.customer_type,
    dc.customer_segment,
    dc.registration_date,
    COUNT(DISTINCT fs.order_id) AS total_orders,
    SUM(fs.extended_price) AS total_spent,
    AVG(fs.extended_price) AS avg_order_value,
    MAX(dt.date_actual) AS last_order_date,
    MIN(dt.date_actual) AS first_order_date,
    EXTRACT(days FROM MAX(dt.date_actual) - MIN(dt.date_actual)) AS customer_lifespan_days,
    (SUM(fs.extended_price) / NULLIF(EXTRACT(days FROM MAX(dt.date_actual) - MIN(dt.date_actual)), 0)) AS daily_value,
    CASE 
        WHEN MAX(dt.date_actual) >= CURRENT_DATE - INTERVAL '90 days' THEN 'Active'
        WHEN MAX(dt.date_actual) >= CURRENT_DATE - INTERVAL '180 days' THEN 'At Risk'
        ELSE 'Churned'
    END AS customer_status
FROM fact_sales fs
JOIN dim_customer dc ON fs.customer_key = dc.customer_key
JOIN dim_time dt ON fs.time_key = dt.time_key
WHERE dc.is_current = TRUE
GROUP BY dc.customer_key, dc.customer_id, dc.full_name, dc.customer_type, 
         dc.customer_segment, dc.registration_date;

-- Monthly sales trend by category
CREATE MATERIALIZED VIEW mv_monthly_category_trends AS
SELECT 
    dt.year_number,
    dt.month_number,
    dt.month_name,
    dp.category_level_1,
    COUNT(DISTINCT fs.order_id) AS orders_count,
    SUM(fs.quantity) AS units_sold,
    SUM(fs.extended_price) AS revenue,
    SUM(fs.gross_margin) AS margin,
    AVG(fs.unit_price) AS avg_price,
    COUNT(DISTINCT fs.customer_key) AS unique_customers,
    LAG(SUM(fs.extended_price)) OVER (
        PARTITION BY dp.category_level_1 
        ORDER BY dt.year_number, dt.month_number
    ) AS prev_month_revenue,
    ((SUM(fs.extended_price) - LAG(SUM(fs.extended_price)) OVER (
        PARTITION BY dp.category_level_1 
        ORDER BY dt.year_number, dt.month_number
    )) / NULLIF(LAG(SUM(fs.extended_price)) OVER (
        PARTITION BY dp.category_level_1 
        ORDER BY dt.year_number, dt.month_number
    ), 0) * 100) AS growth_percentage
FROM fact_sales fs
JOIN dim_product dp ON fs.product_key = dp.product_key
JOIN dim_time dt ON fs.time_key = dt.time_key
WHERE dp.is_current = TRUE
GROUP BY dt.year_number, dt.month_number, dt.month_name, dp.category_level_1
ORDER BY dt.year_number, dt.month_number, dp.category_level_1;

-- Service performance metrics
CREATE MATERIALIZED VIEW mv_service_performance AS
SELECT 
    dt.year_number,
    dt.month_number,
    dst.service_name,
    dt_tech.full_name AS technician_name,
    COUNT(*) AS services_completed,
    AVG(fs.actual_hours) AS avg_actual_hours,
    AVG(fs.response_time_hours) AS avg_response_time,
    AVG(fs.resolution_time_hours) AS avg_resolution_time,
    SUM(CASE WHEN fs.is_sla_response_met THEN 1 ELSE 0 END)::DECIMAL / COUNT(*) * 100 AS sla_response_compliance,
    SUM(CASE WHEN fs.is_sla_resolution_met THEN 1 ELSE 0 END)::DECIMAL / COUNT(*) * 100 AS sla_resolution_compliance,
    AVG(fs.customer_satisfaction_score) AS avg_satisfaction,
    SUM(fs.total_revenue) AS total_revenue
FROM fact_services fs
JOIN dim_time dt ON fs.time_key = dt.time_key
JOIN dim_service_type dst ON fs.service_type_key = dst.service_type_key
JOIN dim_technician dt_tech ON fs.technician_key = dt_tech.technician_key
WHERE fs.is_completed = TRUE
    AND dt_tech.is_current = TRUE
GROUP BY dt.year_number, dt.month_number, dst.service_name, dt_tech.full_name
ORDER BY dt.year_number, dt.month_number, total_revenue DESC;

-- =============================================================================
-- INDEXES FOR DATA WAREHOUSE PERFORMANCE
-- =============================================================================

-- Dimension table indexes
CREATE INDEX idx_dim_time_date ON dim_time(date_actual);
CREATE INDEX idx_dim_time_year_month ON dim_time(year_number, month_number);
CREATE INDEX idx_dim_time_quarter ON dim_time(year_number, quarter_number);

CREATE INDEX idx_dim_customer_id ON dim_customer(customer_id);
CREATE INDEX idx_dim_customer_type ON dim_customer(customer_type);
CREATE INDEX idx_dim_customer_segment ON dim_customer(customer_segment);
CREATE INDEX idx_dim_customer_current ON dim_customer(is_current) WHERE is_current = TRUE;

CREATE INDEX idx_dim_product_id ON dim_product(product_id);
CREATE INDEX idx_dim_product_sku ON dim_product(sku);
CREATE INDEX idx_dim_product_category ON dim_product(category_level_1, category_level_2);
CREATE INDEX idx_dim_product_brand ON dim_product(brand);
CREATE INDEX idx_dim_product_current ON dim_product(is_current) WHERE is_current = TRUE;

-- Fact table indexes (applied to partitions)
CREATE INDEX idx_fact_sales_time ON fact_sales(time_key);
CREATE INDEX idx_fact_sales_customer ON fact_sales(customer_key);
CREATE INDEX idx_fact_sales_product ON fact_sales(product_key);
CREATE INDEX idx_fact_sales_order ON fact_sales(order_id);

CREATE INDEX idx_fact_inventory_time_product ON fact_inventory(time_key, product_key);
CREATE INDEX idx_fact_inventory_location ON fact_inventory(location_key);

CREATE INDEX idx_fact_services_time ON fact_services(time_key);
CREATE INDEX idx_fact_services_technician ON fact_services(technician_key);

-- Aggregate table indexes
CREATE INDEX idx_agg_daily_sales_date ON agg_daily_sales(summary_date);
CREATE INDEX idx_agg_daily_sales_product ON agg_daily_sales(product_key);

CREATE INDEX idx_agg_monthly_customers_month ON agg_monthly_customers(summary_month);
CREATE INDEX idx_agg_monthly_customers_customer ON agg_monthly_customers(customer_key);

-- =============================================================================
-- REFRESH PROCEDURES FOR MATERIALIZED VIEWS
-- =============================================================================

-- Procedure to refresh all materialized views
CREATE OR REPLACE FUNCTION refresh_all_materialized_views()
RETURNS VOID AS $$
BEGIN
    REFRESH MATERIALIZED VIEW mv_top_products_revenue;
    REFRESH MATERIALIZED VIEW mv_customer_ltv;
    REFRESH MATERIALIZED VIEW mv_monthly_category_trends;
    REFRESH MATERIALIZED VIEW mv_service_performance;
    
    -- Log the refresh
    INSERT INTO system_events (event_type, event_category, message, source_system)
    VALUES ('materialized_view_refresh', 'maintenance', 'All materialized views refreshed successfully', 'data_warehouse');
END;
$$ LANGUAGE plpgsql;

-- Schedule materialized view refreshes (example using pg_cron extension)
-- SELECT cron.schedule('refresh-mv-hourly', '0 * * * *', 'SELECT refresh_all_materialized_views();');

-- =============================================================================
-- DATA WAREHOUSE MAINTENANCE PROCEDURES
-- =============================================================================

-- Procedure to create new time dimension entries
CREATE OR REPLACE FUNCTION populate_dim_time(start_date DATE, end_date DATE)
RETURNS VOID AS $$
DECLARE
    current_date DATE := start_date;
BEGIN
    WHILE current_date <= end_date LOOP
        INSERT INTO dim_time (
            time_key, date_actual, day_of_week, day_name, day_of_month, day_of_year,
            week_of_year, month_number, month_name, quarter_number, quarter_name,
            year_number, is_weekend, fiscal_year, fiscal_quarter, fiscal_month,
            season, is_business_day
        ) VALUES (
            TO_CHAR(current_date, 'YYYYMMDD')::INTEGER,
            current_date,
            EXTRACT(DOW FROM current_date),
            TO_CHAR(current_date, 'Day'),
            EXTRACT(DAY FROM current_date),
            EXTRACT(DOY FROM current_date),
            EXTRACT(WEEK FROM current_date),
            EXTRACT(MONTH FROM current_date),
            TO_CHAR(current_date, 'Month'),
            EXTRACT(QUARTER FROM current_date),
            'Q' || EXTRACT(QUARTER FROM current_date),
            EXTRACT(YEAR FROM current_date),
            EXTRACT(DOW FROM current_date) IN (0, 6),
            CASE 
                WHEN EXTRACT(MONTH FROM current_date) >= 4 THEN EXTRACT(YEAR FROM current_date)
                ELSE EXTRACT(YEAR FROM current_date) - 1
            END,
            CASE 
                WHEN EXTRACT(MONTH FROM current_date) IN (4,5,6) THEN 1
                WHEN EXTRACT(MONTH FROM current_date) IN (7,8,9) THEN 2
                WHEN EXTRACT(MONTH FROM current_date) IN (10,11,12) THEN 3
                ELSE 4
            END,
            CASE 
                WHEN EXTRACT(MONTH FROM current_date) >= 4 THEN EXTRACT(MONTH FROM current_date) - 3
                ELSE EXTRACT(MONTH FROM current_date) + 9
            END,
            CASE 
                WHEN EXTRACT(MONTH FROM current_date) IN (3,4,5) THEN 'Spring'
                WHEN EXTRACT(MONTH FROM current_date) IN (6,7,8) THEN 'Summer'
                WHEN EXTRACT(MONTH FROM current_date) IN (9,10,11) THEN 'Fall'
                ELSE 'Winter'
            END,
            EXTRACT(DOW FROM current_date) NOT IN (0, 6)
        ) ON CONFLICT (time_key) DO NOTHING;
        
        current_date := current_date + INTERVAL '1 day';
    END LOOP;
END;
$$ LANGUAGE plpgsql;

-- Initialize time dimension for 2025-2026
SELECT populate_dim_time('2025-01-01'::DATE, '2026-12-31'::DATE);

-- =============================================================================
-- SAMPLE BI QUERIES
-- =============================================================================

/*
-- Monthly revenue trend by category
SELECT 
    year_number,
    month_name,
    category_level_1,
    revenue,
    growth_percentage
FROM mv_monthly_category_trends
WHERE year_number = 2025
ORDER BY year_number, month_number, revenue DESC;

-- Top 10 customers by lifetime value
SELECT 
    full_name,
    customer_type,
    total_orders,
    total_spent,
    avg_order_value,
    customer_status
FROM mv_customer_ltv
WHERE customer_status = 'Active'
ORDER BY total_spent DESC
LIMIT 10;

-- Service SLA compliance by technician
SELECT 
    technician_name,
    services_completed,
    sla_response_compliance,
    sla_resolution_compliance,
    avg_satisfaction,
    total_revenue
FROM mv_service_performance
WHERE year_number = 2025 AND month_number = 9
ORDER BY sla_resolution_compliance DESC;

-- Product performance comparison
SELECT 
    product_name,
    brand,
    total_revenue,
    total_quantity,
    margin_percentage,
    total_orders
FROM mv_top_products_revenue
WHERE category_level_1 = 'Gaming'
ORDER BY total_revenue DESC
LIMIT 20;
*/
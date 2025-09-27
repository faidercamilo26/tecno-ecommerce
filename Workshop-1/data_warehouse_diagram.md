# Tecno-Ecommerce Data Warehouse Schema Diagram

## Star Schema Design for Business Intelligence

```mermaid
erDiagram
    %% DIMENSION TABLES
    dim_time {
        INTEGER time_key PK "YYYYMMDD format"
        DATE date_actual
        INTEGER day_of_week
        VARCHAR day_name
        INTEGER day_of_month
        INTEGER day_of_year
        INTEGER week_of_year
        INTEGER month_number
        VARCHAR month_name
        INTEGER quarter_number
        VARCHAR quarter_name
        INTEGER year_number
        BOOLEAN is_weekend
        BOOLEAN is_holiday
        VARCHAR holiday_name
        INTEGER fiscal_year
        INTEGER fiscal_quarter
        INTEGER fiscal_month
        VARCHAR season
        BOOLEAN is_business_day
    }

    dim_customer {
        SERIAL customer_key PK
        UUID customer_id "Source system ID"
        VARCHAR customer_type "individual, company"
        VARCHAR first_name
        VARCHAR last_name
        VARCHAR full_name
        VARCHAR company_name
        VARCHAR email
        VARCHAR phone
        VARCHAR age_group "18-25, 26-35, 36-45, 46-55, 55+"
        VARCHAR gender
        VARCHAR city
        VARCHAR state_province
        VARCHAR country
        VARCHAR postal_code
        DATE registration_date
        DATE first_purchase_date
        DECIMAL customer_lifetime_value
        INTEGER total_orders
        DECIMAL total_spent
        VARCHAR customer_segment "VIP, Regular, New, Inactive"
        VARCHAR acquisition_channel
        BOOLEAN is_active
        TIMESTAMP last_updated
        DATE effective_date "SCD Type 2"
        DATE expiry_date "SCD Type 2"
        BOOLEAN is_current "SCD Type 2"
        INTEGER version "SCD Type 2"
    }

    dim_product {
        SERIAL product_key PK
        UUID product_id "Source system ID"
        UUID variant_id "NULL for base product"
        VARCHAR sku
        VARCHAR product_name
        VARCHAR variant_name
        VARCHAR brand
        VARCHAR category_level_1
        VARCHAR category_level_2
        VARCHAR category_level_3
        VARCHAR category_hierarchy
        VARCHAR supplier_name
        DECIMAL base_price
        DECIMAL cost_price
        DECIMAL margin_percentage
        DECIMAL weight_kg
        DECIMAL length_cm
        DECIMAL width_cm
        DECIMAL height_cm
        DECIMAL volume_cm3
        BOOLEAN is_digital
        BOOLEAN requires_assembly
        INTEGER warranty_months
        INTEGER product_age_days
        VARCHAR product_lifecycle_stage "New, Growth, Mature, Decline"
        BOOLEAN is_active
        TIMESTAMP last_updated
        VARCHAR cpu_brand "Technical specs"
        VARCHAR cpu_model
        VARCHAR gpu_brand
        VARCHAR gpu_model
        INTEGER ram_size_gb
        VARCHAR storage_type "SSD, HDD, NVMe"
        INTEGER storage_capacity_gb
        DATE effective_date "SCD Type 2"
        DATE expiry_date "SCD Type 2"
        BOOLEAN is_current "SCD Type 2"
        INTEGER version "SCD Type 2"
    }

    dim_location {
        SERIAL location_key PK
        UUID location_id "Source warehouse_id"
        VARCHAR location_name
        VARCHAR location_type "main, regional, pickup_point"
        TEXT address
        VARCHAR city
        VARCHAR state_province
        VARCHAR country
        VARCHAR region "North, South, East, West, Central"
        VARCHAR time_zone
        DECIMAL capacity_cubic_meters
        DATE operational_since
        BOOLEAN is_active
        TIMESTAMP last_updated
    }

    dim_technician {
        SERIAL technician_key PK
        UUID technician_id "Source user_id"
        VARCHAR first_name
        VARCHAR last_name
        VARCHAR full_name
        VARCHAR email
        VARCHAR phone
        TEXT specializations[] "Array of specializations"
        VARCHAR certification_level
        DATE hire_date
        INTEGER years_experience
        DECIMAL hourly_rate
        DECIMAL performance_rating
        INTEGER location_key FK
        BOOLEAN is_active
        TIMESTAMP last_updated
        DATE effective_date "SCD Type 2"
        DATE expiry_date "SCD Type 2"
        BOOLEAN is_current "SCD Type 2"
        INTEGER version "SCD Type 2"
    }

    dim_service_type {
        SERIAL service_type_key PK
        VARCHAR service_type_id "consultation_type from source"
        VARCHAR service_name
        VARCHAR service_category
        TEXT description
        DECIMAL base_hourly_rate
        DECIMAL typical_duration_hours
        VARCHAR skill_level_required "Basic, Intermediate, Advanced, Expert"
        BOOLEAN is_active
    }

    dim_payment_method {
        SERIAL payment_method_key PK
        VARCHAR payment_method_id
        VARCHAR payment_method_name
        VARCHAR payment_category "Card, Transfer, Cash, Financing"
        DECIMAL processing_fee_percentage
        BOOLEAN is_instant
        BOOLEAN requires_verification
        BOOLEAN is_active
    }

    %% FACT TABLES
    fact_sales {
        BIGSERIAL sales_key PK
        INTEGER time_key FK
        INTEGER customer_key FK
        INTEGER product_key FK
        INTEGER location_key FK
        INTEGER payment_method_key FK
        UUID order_id "Degenerate dimension"
        VARCHAR order_number "Degenerate dimension"
        UUID order_item_id "Degenerate dimension"
        INTEGER quantity "Measure"
        DECIMAL unit_price "Measure"
        DECIMAL extended_price "Measure: quantity * unit_price"
        DECIMAL unit_cost "Measure"
        DECIMAL extended_cost "Measure: quantity * unit_cost"
        DECIMAL gross_margin "Measure: extended_price - extended_cost"
        DECIMAL discount_amount "Measure"
        DECIMAL tax_amount "Measure"
        DECIMAL shipping_cost "Measure"
        BOOLEAN is_returned "Measure"
        DATE return_date "Measure"
        DECIMAL return_amount "Measure"
        TIMESTAMP created_at
        TIMESTAMP last_updated
    }

    fact_inventory {
        BIGSERIAL inventory_key PK
        INTEGER time_key FK
        INTEGER product_key FK
        INTEGER location_key FK
        INTEGER quantity_available "Measure"
        INTEGER quantity_reserved "Measure"
        INTEGER quantity_damaged "Measure"
        INTEGER quantity_total "Measure: available + reserved + damaged"
        INTEGER reorder_point "Measure"
        INTEGER max_stock_level "Measure"
        DECIMAL days_of_supply "Calculated measure"
        DECIMAL stock_turnover_ratio "Calculated measure"
        DECIMAL carrying_cost "Calculated measure"
        BOOLEAN is_out_of_stock "Status flag"
        BOOLEAN is_low_stock "Status flag: below reorder point"
        BOOLEAN is_overstock "Status flag: above max level"
        DATE snapshot_date
        TIMESTAMP created_at
    }

    fact_services {
        BIGSERIAL service_key PK
        INTEGER time_key FK
        INTEGER customer_key FK
        INTEGER technician_key FK
        INTEGER service_type_key FK
        INTEGER location_key FK
        UUID consultation_id "Degenerate dimension"
        UUID ticket_id "Degenerate dimension"
        UUID sla_contract_id "Degenerate dimension"
        DECIMAL estimated_hours "Measure"
        DECIMAL actual_hours "Measure"
        DECIMAL hourly_rate "Measure"
        DECIMAL total_revenue "Measure"
        DECIMAL response_time_hours "SLA measure"
        DECIMAL resolution_time_hours "SLA measure"
        INTEGER sla_response_target_hours "SLA measure"
        INTEGER sla_resolution_target_hours "SLA measure"
        BOOLEAN is_sla_response_met "Performance indicator"
        BOOLEAN is_sla_resolution_met "Performance indicator"
        DECIMAL customer_satisfaction_score "Performance indicator: 1-5 scale"
        BOOLEAN is_completed "Status measure"
        BOOLEAN is_cancelled "Status measure"
        DATE completion_date "Status measure"
        TIMESTAMP created_at
        TIMESTAMP last_updated
    }

    fact_user_interactions {
        BIGSERIAL interaction_key PK
        INTEGER time_key FK
        INTEGER customer_key FK "NULL for anonymous users"
        INTEGER product_key FK
        VARCHAR session_id "Degenerate dimension"
        UUID interaction_id "Degenerate dimension"
        VARCHAR interaction_type "view, click, cart_add, etc."
        VARCHAR page_url
        VARCHAR search_query
        VARCHAR device_type
        VARCHAR device_category "Mobile, Desktop, Tablet"
        VARCHAR browser
        VARCHAR operating_system
        VARCHAR country "Geographic data"
        VARCHAR state_province "Geographic data"
        VARCHAR city "Geographic data"
        INTEGER session_duration_seconds "Measure"
        INTEGER page_views_in_session "Measure"
        DECIMAL bounce_rate "Measure: for session-ending interactions"
        BOOLEAN led_to_cart_add "Conversion indicator"
        BOOLEAN led_to_purchase "Conversion indicator"
        DECIMAL purchase_value "Conversion measure"
        TIMESTAMP interaction_timestamp
        TIMESTAMP created_at
    }

    %% AGGREGATE TABLES (OLAP CUBES)
    agg_daily_sales {
        DATE summary_date PK
        INTEGER product_key PK
        INTEGER location_key PK
        INTEGER total_quantity "Aggregated measure"
        DECIMAL total_revenue "Aggregated measure"
        DECIMAL total_cost "Aggregated measure"
        DECIMAL total_margin "Aggregated measure"
        INTEGER total_orders "Aggregated measure"
        INTEGER unique_customers "Aggregated measure"
        DECIMAL average_order_value "Calculated measure"
        DECIMAL average_selling_price "Calculated measure"
        DECIMAL margin_percentage "Calculated measure"
        TIMESTAMP created_at
        TIMESTAMP last_updated
    }

    agg_monthly_customers {
        DATE summary_month PK "First day of month"
        INTEGER customer_key PK
        INTEGER total_orders "Activity measure"
        DECIMAL total_spent "Activity measure"
        INTEGER total_items "Activity measure"
        INTEGER unique_products "Activity measure"
        INTEGER days_since_last_order "Behavioral measure"
        DECIMAL average_order_value "Behavioral measure"
        DECIMAL order_frequency "Behavioral measure: orders per month"
        INTEGER support_tickets "Service measure"
        DECIMAL consultation_hours "Service measure"
        DECIMAL satisfaction_score "Service measure"
        BOOLEAN is_new_customer "Customer status"
        BOOLEAN is_returning_customer "Customer status"
        BOOLEAN is_churned "Customer status"
        DECIMAL churn_risk_score "Customer status: 0-1 scale"
        TIMESTAMP created_at
        TIMESTAMP last_updated
    }

    agg_weekly_products {
        DATE summary_week PK "Monday of the week"
        INTEGER product_key PK
        INTEGER units_sold "Sales measure"
        DECIMAL revenue "Sales measure"
        DECIMAL margin "Sales measure"
        INTEGER orders_count "Sales measure"
        DECIMAL avg_stock_level "Inventory measure"
        INTEGER stockout_days "Inventory measure"
        DECIMAL inventory_turns "Inventory measure"
        INTEGER page_views "Customer interaction measure"
        INTEGER unique_viewers "Customer interaction measure"
        INTEGER cart_additions "Customer interaction measure"
        DECIMAL conversion_rate "Customer interaction measure: sales/page_views"
        INTEGER rank_by_revenue "Performance indicator"
        INTEGER rank_by_units "Performance indicator"
        INTEGER rank_by_margin "Performance indicator"
        BOOLEAN is_trending_up "Performance indicator"
        DECIMAL growth_rate_revenue "Performance indicator: week over week"
        TIMESTAMP created_at
        TIMESTAMP last_updated
    }

    %% MATERIALIZED VIEWS
    mv_top_products_revenue {
        INTEGER product_key
        VARCHAR sku
        VARCHAR product_name
        VARCHAR brand
        VARCHAR category_level_1
        DECIMAL total_revenue
        INTEGER total_quantity
        INTEGER total_orders
        DECIMAL avg_price
        DECIMAL total_margin
        DECIMAL margin_percentage
    }

    mv_customer_ltv {
        INTEGER customer_key
        UUID customer_id
        VARCHAR full_name
        VARCHAR customer_type
        VARCHAR customer_segment
        DATE registration_date
        INTEGER total_orders
        DECIMAL total_spent
        DECIMAL avg_order_value
        DATE last_order_date
        DATE first_order_date
        INTEGER customer_lifespan_days
        DECIMAL daily_value
        VARCHAR customer_status
    }

    mv_monthly_category_trends {
        INTEGER year_number
        INTEGER month_number
        VARCHAR month_name
        VARCHAR category_level_1
        INTEGER orders_count
        INTEGER units_sold
        DECIMAL revenue
        DECIMAL margin
        DECIMAL avg_price
        INTEGER unique_customers
        DECIMAL prev_month_revenue
        DECIMAL growth_percentage
    }

    mv_service_performance {
        INTEGER year_number
        INTEGER month_number
        VARCHAR service_name
        VARCHAR technician_name
        INTEGER services_completed
        DECIMAL avg_actual_hours
        DECIMAL avg_response_time
        DECIMAL avg_resolution_time
        DECIMAL sla_response_compliance
        DECIMAL sla_resolution_compliance
        DECIMAL avg_satisfaction
        DECIMAL total_revenue
    }

    %% RELATIONSHIPS - Star Schema Pattern
    
    %% Fact Sales Relationships
    fact_sales }|--|| dim_time : "time_key"
    fact_sales }|--|| dim_customer : "customer_key"
    fact_sales }|--|| dim_product : "product_key"
    fact_sales }|--|| dim_location : "location_key"
    fact_sales }|--|| dim_payment_method : "payment_method_key"

    %% Fact Inventory Relationships
    fact_inventory }|--|| dim_time : "time_key"
    fact_inventory }|--|| dim_product : "product_key"
    fact_inventory }|--|| dim_location : "location_key"

    %% Fact Services Relationships
    fact_services }|--|| dim_time : "time_key"
    fact_services }|--|| dim_customer : "customer_key"
    fact_services }|--|| dim_technician : "technician_key"
    fact_services }|--|| dim_service_type : "service_type_key"
    fact_services }|--|| dim_location : "location_key"

    %% Fact User Interactions Relationships
    fact_user_interactions }|--|| dim_time : "time_key"
    fact_user_interactions }|--|| dim_customer : "customer_key"
    fact_user_interactions }|--|| dim_product : "product_key"

    %% Technician Location Relationship
    dim_technician }|--|| dim_location : "location_key"

    %% Aggregate Table Relationships
    agg_daily_sales }|--|| dim_product : "product_key"
    agg_daily_sales }|--|| dim_location : "location_key"
    
    agg_monthly_customers }|--|| dim_customer : "customer_key"
    
    agg_weekly_products }|--|| dim_product : "product_key"
```

## Data Warehouse Architecture Features

### 1. **Star Schema Design**
- **Fact Tables** at the center containing measures and foreign keys
- **Dimension Tables** surrounding facts with descriptive attributes
- **Optimized for OLAP queries** and business intelligence reporting

### 2. **Dimension Tables**
- **dim_time**: Comprehensive time attributes for temporal analysis
- **dim_customer**: Customer demographics and behavior (SCD Type 2)
- **dim_product**: Product catalog with technical specifications (SCD Type 2)
- **dim_location**: Warehouse and geographical information
- **dim_technician**: Service staff information (SCD Type 2)
- **dim_service_type**: Service categories and attributes
- **dim_payment_method**: Payment processing information

### 3. **Fact Tables**
- **fact_sales**: Core business transactions and revenue metrics
- **fact_inventory**: Daily inventory snapshots and stock management
- **fact_services**: Technical consultations and support metrics
- **fact_user_interactions**: Website/app usage analytics

### 4. **Aggregate Tables (OLAP Cubes)**
- **Pre-computed summaries** for common business queries
- **Daily, weekly, monthly aggregations** for different analysis needs
- **Performance optimization** for reporting dashboards

### 5. **Materialized Views**
- **Top products by revenue**: Real-time product performance
- **Customer lifetime value**: Customer segmentation and analysis
- **Category trends**: Market performance tracking
- **Service performance**: SLA compliance and technician metrics

### 6. **Advanced Features**
- **Slowly Changing Dimensions (SCD Type 2)**: Historical data preservation
- **Partitioned Tables**: Performance optimization for large datasets
- **Time-based Partitioning**: Quarterly, monthly, and weekly partitions
- **Columnar Storage Ready**: Optimized for analytical workloads

### 7. **Business Intelligence Capabilities**
- **Sales Analytics**: Revenue, margin, and performance tracking
- **Customer Analytics**: Segmentation, LTV, and churn analysis
- **Product Analytics**: Performance, trends, and inventory optimization
- **Service Analytics**: SLA compliance and technician performance
- **Operational Analytics**: Inventory, shipping, and support metrics
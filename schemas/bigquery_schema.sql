-- ============================================================================
-- BigQuery Schema for E-Commerce Analytics
-- Column-Store Optimized Design with Partitioning and Clustering
-- ============================================================================

-- Note: Run these commands in BigQuery Console or via bq CLI
-- First create the dataset: bq mk --dataset --location=US ecommerce_analytics

-- ============================================================================
-- Categories Table
-- ============================================================================
CREATE OR REPLACE TABLE `ecommerce_analytics.categories` (
    category_id INT64,
    category_name STRING,
    parent_category_id INT64,
    created_at TIMESTAMP
)
OPTIONS(
    description="Product category hierarchy"
);

-- ============================================================================
-- Products Table
-- Clustered by category_id and brand for common filters
-- ============================================================================
CREATE OR REPLACE TABLE `ecommerce_analytics.products` (
    product_id INT64,
    product_name STRING,
    category_id INT64,
    brand STRING,
    unit_price NUMERIC(10,2),
    cost_price NUMERIC(10,2),
    stock_quantity INT64,
    weight_kg NUMERIC(8,2),
    is_active BOOL,
    created_at TIMESTAMP,
    updated_at TIMESTAMP
)
CLUSTER BY category_id, brand
OPTIONS(
    description="Product catalog with pricing and inventory"
);

-- ============================================================================
-- Customers Table
-- Clustered by customer_segment and country for segmentation queries
-- ============================================================================
CREATE OR REPLACE TABLE `ecommerce_analytics.customers` (
    customer_id INT64,
    email STRING,
    first_name STRING,
    last_name STRING,
    customer_segment STRING, -- 'Premium', 'Regular', 'Occasional'
    country STRING,
    state STRING,
    city STRING,
    postal_code STRING,
    registration_date DATE,
    last_login_date TIMESTAMP,
    total_lifetime_value NUMERIC(12,2),
    is_active BOOL,
    created_at TIMESTAMP
)
CLUSTER BY customer_segment, country
OPTIONS(
    description="Customer master data with segmentation"
);

-- ============================================================================
-- Orders Table
-- Partitioned by DAY on order_date (automatic partition pruning)
-- Clustered by customer_id and order_status for common filters
-- ============================================================================
CREATE OR REPLACE TABLE `ecommerce_analytics.orders` (
    order_id INT64,
    customer_id INT64,
    order_date TIMESTAMP,
    order_status STRING, -- 'pending', 'completed', 'cancelled', 'refunded'
    payment_method STRING, -- 'credit_card', 'paypal', 'bank_transfer'
    shipping_country STRING,
    shipping_state STRING,
    shipping_city STRING,
    shipping_cost NUMERIC(10,2),
    tax_amount NUMERIC(10,2),
    discount_amount NUMERIC(10,2),
    total_amount NUMERIC(12,2),
    created_at TIMESTAMP,
    updated_at TIMESTAMP
)
PARTITION BY DATE(order_date)
CLUSTER BY customer_id, order_status
OPTIONS(
    description="Order headers partitioned by day",
    partition_expiration_days=1095, -- 3 years retention
    require_partition_filter=false -- Set to true in production to enforce partition filters
);

-- ============================================================================
-- Order Items Table
-- Partitioned by DAY on order_date
-- Clustered by product_id for product analytics
-- ============================================================================
CREATE OR REPLACE TABLE `ecommerce_analytics.order_items` (
    order_item_id INT64,
    order_id INT64,
    order_date TIMESTAMP, -- Denormalized for partitioning
    product_id INT64,
    quantity INT64,
    unit_price NUMERIC(10,2),
    discount_percent NUMERIC(5,2),
    line_total NUMERIC(12,2),
    created_at TIMESTAMP
)
PARTITION BY DATE(order_date)
CLUSTER BY product_id
OPTIONS(
    description="Order line items partitioned by day",
    partition_expiration_days=1095
);

-- ============================================================================
-- Materialized View: Daily Sales Summary
-- Pre-aggregated for faster dashboard queries
-- ============================================================================
CREATE MATERIALIZED VIEW `ecommerce_analytics.daily_sales_summary`
PARTITION BY sale_date
CLUSTER BY order_status
AS
SELECT
    DATE(order_date) AS sale_date,
    order_status,
    COUNT(DISTINCT order_id) AS order_count,
    COUNT(DISTINCT customer_id) AS customer_count,
    SUM(total_amount) AS total_revenue,
    SUM(discount_amount) AS total_discounts,
    SUM(tax_amount) AS total_tax,
    AVG(total_amount) AS avg_order_value
FROM `ecommerce_analytics.orders`
GROUP BY sale_date, order_status;

-- ============================================================================
-- Materialized View: Product Performance
-- Pre-aggregated product metrics
-- ============================================================================
CREATE MATERIALIZED VIEW `ecommerce_analytics.product_performance`
CLUSTER BY category_id
AS
SELECT
    p.product_id,
    p.product_name,
    p.category_id,
    c.category_name,
    p.brand,
    COUNT(DISTINCT oi.order_id) AS order_count,
    SUM(oi.quantity) AS total_quantity_sold,
    SUM(oi.line_total) AS total_revenue,
    AVG(oi.unit_price) AS avg_selling_price,
    p.cost_price,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS gross_profit
FROM `ecommerce_analytics.products` p
LEFT JOIN `ecommerce_analytics.order_items` oi ON p.product_id = oi.product_id
LEFT JOIN `ecommerce_analytics.categories` c ON p.category_id = c.category_id
GROUP BY p.product_id, p.product_name, p.category_id, c.category_name, p.brand, p.cost_price;

-- ============================================================================
-- Search Index for Product Search (Optional, for specific use cases)
-- ============================================================================
-- CREATE SEARCH INDEX product_search_idx
-- ON `ecommerce_analytics.products`(ALL COLUMNS)
-- OPTIONS(analyzer='ENGLISH');

-- ============================================================================
-- Table Descriptions and Best Practices
-- ============================================================================

/*
BIGQUERY OPTIMIZATION NOTES:

1. PARTITIONING STRATEGY:
   - Partitioned by DATE(order_date) for automatic partition pruning
   - Reduces scanned data when filtering by date ranges
   - Can reduce costs by 90%+ for date-filtered queries

2. CLUSTERING STRATEGY:
   - orders: Clustered by customer_id, order_status (common filters)
   - order_items: Clustered by product_id (product analytics)
   - products: Clustered by category_id, brand
   - customers: Clustered by customer_segment, country

3. COST OPTIMIZATION:
   - Always include partition filter when querying orders/order_items
   - Avoid SELECT * - specify only needed columns
   - Use clustering columns in WHERE clauses
   - Consider setting require_partition_filter=true in production

4. PERFORMANCE TIPS:
   - Use materialized views for frequently accessed aggregations
   - Denormalize data when appropriate (e.g., order_date in order_items)
   - Use APPROX_COUNT_DISTINCT for large cardinality estimates
   - Leverage BigQuery's automatic query optimization

5. PARTITION MANAGEMENT:
   - Automatic daily partitions created on insert
   - Set partition_expiration_days for data lifecycle management
   - Monitor partition count (max 10,000 partitions per table)
   - Use _PARTITIONTIME pseudo-column for metadata queries

6. CLUSTERING BENEFITS:
   - Automatically sorts data within partitions
   - Improves filter and aggregation performance
   - Can reduce costs by 50%+ on clustered column filters
   - Free to use (no additional storage cost)

7. SCHEMA EVOLUTION:
   - BigQuery supports adding columns without table rebuilds
   - Use STRUCT for nested/repeated fields when appropriate
   - Consider ARRAY types for one-to-many relationships

SAMPLE QUERY PATTERNS:

-- Efficient: Uses partition filter and clustering
SELECT *
FROM `ecommerce_analytics.orders`
WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-12-31'
  AND customer_id = 12345
  AND order_status = 'completed';

-- Inefficient: No partition filter, scans entire table
SELECT *
FROM `ecommerce_analytics.orders`
WHERE customer_id = 12345;

-- Cost-effective: Selects only needed columns
SELECT order_id, customer_id, total_amount
FROM `ecommerce_analytics.orders`
WHERE DATE(order_date) >= CURRENT_DATE() - 30;

-- Expensive: Selects all columns including large fields
SELECT *
FROM `ecommerce_analytics.orders`
WHERE DATE(order_date) >= CURRENT_DATE() - 30;
*/

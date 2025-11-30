-- ============================================================================
-- Query 3: Large Aggregations - Product Category Sales Analysis
-- PostgreSQL Version
-- ============================================================================
-- Purpose: Multi-dimensional aggregations across large fact tables
-- Tests: GROUP BY performance, hash aggregation, parallel aggregation
-- ============================================================================

-- UNOPTIMIZED VERSION
-- ============================================================================
EXPLAIN ANALYZE
SELECT
    EXTRACT(YEAR FROM o.order_date) AS year,
    EXTRACT(QUARTER FROM o.order_date) AS quarter,
    EXTRACT(MONTH FROM o.order_date) AS month,
    cat.category_name,
    p.brand,
    o.shipping_country,
    o.payment_method,
    c.customer_segment,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_id) AS unique_customers,
    COUNT(oi.order_item_id) AS total_items_sold,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS gross_revenue,
    SUM(oi.quantity * p.cost_price) AS total_cost,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS gross_profit,
    AVG(oi.line_total) AS avg_item_value,
    MAX(oi.line_total) AS max_item_value,
    STDDEV(oi.line_total) AS stddev_item_value,
    SUM(o.discount_amount) AS total_discounts,
    SUM(o.tax_amount) AS total_tax,
    SUM(o.shipping_cost) AS total_shipping
FROM orders o
INNER JOIN order_items oi ON o.order_id = oi.order_id AND o.order_date = oi.order_date
INNER JOIN products p ON oi.product_id = p.product_id
INNER JOIN categories cat ON p.category_id = cat.category_id
INNER JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_status = 'completed'
GROUP BY
    EXTRACT(YEAR FROM o.order_date),
    EXTRACT(QUARTER FROM o.order_date),
    EXTRACT(MONTH FROM o.order_date),
    cat.category_name,
    p.brand,
    o.shipping_country,
    o.payment_method,
    c.customer_segment;

-- OPTIMIZED VERSION
-- ============================================================================
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    EXTRACT(YEAR FROM o.order_date) AS year,
    EXTRACT(QUARTER FROM o.order_date) AS quarter,
    EXTRACT(MONTH FROM o.order_date) AS month,
    cat.category_name,
    p.brand,
    o.shipping_country,
    o.payment_method,
    c.customer_segment,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_id) AS unique_customers,
    COUNT(*) AS total_items_sold,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS gross_revenue,
    SUM(oi.quantity * p.cost_price) AS total_cost,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS gross_profit,
    AVG(oi.line_total) AS avg_item_value,
    MAX(oi.line_total) AS max_item_value,
    STDDEV_SAMP(oi.line_total) AS stddev_item_value,
    SUM(o.discount_amount) AS total_discounts,
    SUM(o.tax_amount) AS total_tax,
    SUM(o.shipping_cost) AS total_shipping
FROM orders o
INNER JOIN order_items oi
    ON o.order_id = oi.order_id
    AND o.order_date = oi.order_date
INNER JOIN products p ON oi.product_id = p.product_id
INNER JOIN categories cat ON p.category_id = cat.category_id
INNER JOIN customers c ON o.customer_id = c.customer_id
WHERE o.order_status = 'completed'
GROUP BY
    EXTRACT(YEAR FROM o.order_date),
    EXTRACT(QUARTER FROM o.order_date),
    EXTRACT(MONTH FROM o.order_date),
    cat.category_name,
    p.brand,
    o.shipping_country,
    o.payment_method,
    c.customer_segment;

-- ALTERNATIVE: Using GROUPING SETS for OLAP-style rollups
-- ============================================================================
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    DATE_TRUNC('month', o.order_date) AS month,
    cat.category_name,
    p.brand,
    o.shipping_country,
    COUNT(DISTINCT o.order_id) AS order_count,
    SUM(oi.line_total) AS gross_revenue,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS gross_profit
FROM orders o
INNER JOIN order_items oi
    ON o.order_id = oi.order_id
    AND o.order_date = oi.order_date
INNER JOIN products p ON oi.product_id = p.product_id
INNER JOIN categories cat ON p.category_id = cat.category_id
WHERE o.order_status = 'completed'
    AND o.order_date >= '2024-01-01'::timestamp
    AND o.order_date < '2025-01-01'::timestamp
GROUP BY GROUPING SETS (
    (month, category_name, brand, shipping_country),  -- Full detail
    (month, category_name, brand),                    -- By brand
    (month, category_name),                           -- By category
    (month),                                          -- By month only
    ()                                                -- Grand total
)
ORDER BY month, category_name, brand, shipping_country;

-- MATERIALIZED VIEW for common aggregations
-- ============================================================================
CREATE MATERIALIZED VIEW IF NOT EXISTS mv_monthly_product_sales AS
SELECT
    DATE_TRUNC('month', o.order_date)::date AS month,
    p.product_id,
    p.product_name,
    cat.category_id,
    cat.category_name,
    p.brand,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_id) AS unique_customers,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS gross_revenue,
    SUM(oi.quantity * p.cost_price) AS total_cost,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS gross_profit,
    AVG(oi.unit_price) AS avg_selling_price,
    p.cost_price
FROM orders o
INNER JOIN order_items oi
    ON o.order_id = oi.order_id
    AND o.order_date = oi.order_date
INNER JOIN products p ON oi.product_id = p.product_id
INNER JOIN categories cat ON p.category_id = cat.category_id
WHERE o.order_status = 'completed'
GROUP BY
    DATE_TRUNC('month', o.order_date),
    p.product_id,
    p.product_name,
    cat.category_id,
    cat.category_name,
    p.brand,
    p.cost_price
WITH DATA;

CREATE UNIQUE INDEX ON mv_monthly_product_sales(month, product_id);
CREATE INDEX ON mv_monthly_product_sales(category_id, month);
CREATE INDEX ON mv_monthly_product_sales(brand, month);

-- Refresh materialized view
-- REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_product_sales;

-- ============================================================================
-- OPTIMIZATION TECHNIQUES:
-- ============================================================================
-- 1. Use COUNT(*) instead of COUNT(column) when no NULL values
-- 2. Enable parallel aggregation
SET max_parallel_workers_per_gather = 4;
SET parallel_setup_cost = 100;

-- 3. Increase hash table memory
SET work_mem = '512MB';

-- 4. Create covering indexes
CREATE INDEX idx_order_items_agg
ON order_items(order_id, product_id)
INCLUDE (quantity, line_total);

-- 5. Consider partial aggregation (PostgreSQL 16+)
SET enable_partitionwise_aggregate = on;

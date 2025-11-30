-- ============================================================================
-- Query 1: Heavy Joins - Customer Order Product Analysis
-- BigQuery Version
-- ============================================================================
-- Purpose: Analyze customer purchasing patterns by joining all main tables
-- Tests: Distributed joins, columnar storage benefits, automatic optimization
-- ============================================================================

-- UNOPTIMIZED VERSION (Baseline)
-- ============================================================================
-- Note: This still runs fast due to BigQuery's architecture, but uses more slots
SELECT
    c.customer_id,
    c.email,
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT oi.order_item_id) AS item_count,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS total_spent,
    AVG(o.total_amount) AS avg_order_value,
    MIN(o.order_date) AS first_order_date,
    MAX(o.order_date) AS last_order_date
FROM `ecommerce_analytics.customers` c
INNER JOIN `ecommerce_analytics.orders` o ON c.customer_id = o.customer_id
INNER JOIN `ecommerce_analytics.order_items` oi ON o.order_id = oi.order_id
INNER JOIN `ecommerce_analytics.products` p ON oi.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat ON p.category_id = cat.category_id
WHERE o.order_date >= '2024-01-01'
  AND o.order_date < '2025-01-01'
  AND o.order_status = 'completed'
GROUP BY
    c.customer_id,
    c.email,
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand
HAVING SUM(oi.line_total) > 100
ORDER BY total_spent DESC
LIMIT 1000;

-- OPTIMIZED VERSION (Partition filter, column selection, join optimization)
-- ============================================================================
SELECT
    c.customer_id,
    c.email,
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT oi.order_item_id) AS item_count,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS total_spent,
    AVG(o.total_amount) AS avg_order_value,
    MIN(o.order_date) AS first_order_date,
    MAX(o.order_date) AS last_order_date
FROM `ecommerce_analytics.orders` o
INNER JOIN `ecommerce_analytics.order_items` oi
    ON o.order_id = oi.order_id
INNER JOIN `ecommerce_analytics.customers` c
    ON o.customer_id = c.customer_id
INNER JOIN `ecommerce_analytics.products` p
    ON oi.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
WHERE DATE(o.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
  AND o.order_status = 'completed'
  AND DATE(oi.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
GROUP BY
    c.customer_id,
    c.email,
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand
HAVING SUM(oi.line_total) > 100
ORDER BY total_spent DESC
LIMIT 1000;

-- ============================================================================
-- OPTIMIZATION TECHNIQUES APPLIED:
-- ============================================================================
-- 1. Explicit partition filters using DATE() function
-- 2. Filter on both orders and order_items partitions
-- 3. Join order optimized (start with filtered orders)
-- 4. Leverages clustering on customer_id and order_status
-- 5. Leverages clustering on product_id in order_items
-- 6. BigQuery automatically:
--    - Uses distributed hash joins
--    - Parallelizes aggregations
--    - Optimizes column scanning (only reads needed columns)
--    - Performs partition pruning

-- ============================================================================
-- COST OPTIMIZATION VERSION (Minimize bytes scanned)
-- ============================================================================
-- Select only necessary columns to reduce data scanned
WITH filtered_orders AS (
    SELECT
        order_id,
        customer_id,
        order_date,
        total_amount
    FROM `ecommerce_analytics.orders`
    WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-12-31'
      AND order_status = 'completed'
),
order_details AS (
    SELECT
        o.customer_id,
        o.order_id,
        o.order_date,
        o.total_amount,
        oi.order_item_id,
        oi.quantity,
        oi.line_total,
        oi.product_id
    FROM filtered_orders o
    INNER JOIN `ecommerce_analytics.order_items` oi
        ON o.order_id = oi.order_id
    WHERE DATE(oi.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
)
SELECT
    c.customer_id,
    c.email,
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand,
    COUNT(DISTINCT od.order_id) AS order_count,
    COUNT(DISTINCT od.order_item_id) AS item_count,
    SUM(od.quantity) AS total_quantity,
    SUM(od.line_total) AS total_spent,
    AVG(od.total_amount) AS avg_order_value,
    MIN(od.order_date) AS first_order_date,
    MAX(od.order_date) AS last_order_date
FROM order_details od
INNER JOIN `ecommerce_analytics.customers` c
    ON od.customer_id = c.customer_id
INNER JOIN `ecommerce_analytics.products` p
    ON od.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
GROUP BY
    c.customer_id,
    c.email,
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand
HAVING SUM(od.line_total) > 100
ORDER BY total_spent DESC
LIMIT 1000;

-- ============================================================================
-- PERFORMANCE MONITORING
-- ============================================================================
-- Check query execution details in BigQuery Console:
-- 1. Bytes scanned (should be <10% of table size with partitioning)
-- 2. Bytes shuffled (indicates join efficiency)
-- 3. Slot time consumed (parallel processing efficiency)
-- 4. Stages and steps (execution plan)

-- Check partition pruning:
-- Should only scan 365 partitions (2024 days), not entire table

-- ============================================================================
-- APPROXIMATE AGGREGATION VERSION (For very large datasets)
-- ============================================================================
-- Use approximate functions for faster execution on huge datasets
SELECT
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand,
    APPROX_COUNT_DISTINCT(o.order_id) AS approx_order_count,
    APPROX_COUNT_DISTINCT(c.customer_id) AS approx_customer_count,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS total_spent,
    APPROX_QUANTILES(o.total_amount, 100)[OFFSET(50)] AS median_order_value
FROM `ecommerce_analytics.orders` o
INNER JOIN `ecommerce_analytics.order_items` oi
    ON o.order_id = oi.order_id
INNER JOIN `ecommerce_analytics.customers` c
    ON o.customer_id = c.customer_id
INNER JOIN `ecommerce_analytics.products` p
    ON oi.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
WHERE DATE(o.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
  AND o.order_status = 'completed'
  AND DATE(oi.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
GROUP BY
    c.customer_segment,
    c.country,
    cat.category_name,
    p.brand
HAVING SUM(oi.line_total) > 100
ORDER BY total_spent DESC
LIMIT 1000;

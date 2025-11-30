-- ============================================================================
-- Query 1: Heavy Joins - Customer Order Product Analysis
-- PostgreSQL Version
-- ============================================================================
-- Purpose: Analyze customer purchasing patterns by joining all main tables
-- Tests: Multi-table joins, aggregation performance, row-store limitations
-- ============================================================================

-- UNOPTIMIZED VERSION (Baseline)
-- ============================================================================
EXPLAIN ANALYZE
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
FROM customers c
INNER JOIN orders o ON c.customer_id = o.customer_id
INNER JOIN order_items oi ON o.order_id = oi.order_id AND o.order_date = oi.order_date
INNER JOIN products p ON oi.product_id = p.product_id
INNER JOIN categories cat ON p.category_id = cat.category_id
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

-- OPTIMIZED VERSION (With proper indexes and hints)
-- ============================================================================
-- First ensure indexes exist (see postgresql_indexes.sql)
-- Then run the optimized query:

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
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
FROM orders o
INNER JOIN order_items oi ON o.order_id = oi.order_id AND o.order_date = oi.order_date
INNER JOIN customers c ON o.customer_id = c.customer_id
INNER JOIN products p ON oi.product_id = p.product_id
INNER JOIN categories cat ON p.category_id = cat.category_id
WHERE o.order_date >= '2024-01-01'::timestamp
  AND o.order_date < '2025-01-01'::timestamp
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

-- ============================================================================
-- OPTIMIZATION TECHNIQUES APPLIED:
-- ============================================================================
-- 1. Join order changed: Start with filtered orders (smallest result set)
-- 2. Explicit timestamp casting for partition pruning
-- 3. Using composite indexes on (order_date, order_status, customer_id)
-- 4. Index on order_items(order_id, product_id) with INCLUDE clause
-- 5. Updated statistics: ANALYZE orders, order_items, customers, products
-- 6. Increased work_mem for hash joins if needed
-- 7. Partition pruning automatically limits scan to 2024 partitions only

-- ============================================================================
-- PERFORMANCE TIPS:
-- ============================================================================
-- 1. Check query plan with EXPLAIN (ANALYZE, BUFFERS)
-- 2. Look for sequential scans - should use indexes
-- 3. Verify partition pruning is working (check which partitions scanned)
-- 4. Monitor buffer hits vs reads
-- 5. Consider materialized view for frequently run queries
-- 6. Use pg_stat_statements to track slow queries

-- ============================================================================
-- ALTERNATIVE: Using CTE for better readability (similar performance)
-- ============================================================================
WITH completed_orders_2024 AS (
    SELECT order_id, customer_id, order_date, total_amount
    FROM orders
    WHERE order_date >= '2024-01-01'::timestamp
      AND order_date < '2025-01-01'::timestamp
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
    FROM completed_orders_2024 o
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
        AND o.order_date = oi.order_date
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
INNER JOIN customers c ON od.customer_id = c.customer_id
INNER JOIN products p ON od.product_id = p.product_id
INNER JOIN categories cat ON p.category_id = cat.category_id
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

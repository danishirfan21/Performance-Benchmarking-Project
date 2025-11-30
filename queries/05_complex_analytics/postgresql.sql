-- ============================================================================
-- Query 5: Complex Analytics - Product Affinity & Basket Analysis
-- PostgreSQL Version
-- ============================================================================
-- Purpose: Find products frequently bought together
-- Tests: Self-joins, complex grouping, set operations
-- ============================================================================

WITH product_pairs AS (
    SELECT
        oi1.product_id AS product_a_id,
        oi2.product_id AS product_b_id,
        COUNT(DISTINCT oi1.order_id) AS times_bought_together
    FROM order_items oi1
    INNER JOIN order_items oi2
        ON oi1.order_id = oi2.order_id
        AND oi1.order_date = oi2.order_date
        AND oi1.product_id < oi2.product_id  -- Avoid duplicates
    WHERE oi1.order_date >= '2024-01-01'::timestamp
        AND oi1.order_date < '2025-01-01'::timestamp
    GROUP BY oi1.product_id, oi2.product_id
    HAVING COUNT(DISTINCT oi1.order_id) >= 10
)
SELECT
    p1.product_name AS product_a,
    p2.product_name AS product_b,
    pp.times_bought_together,
    -- Calculate support (% of orders containing both)
    pp.times_bought_together::FLOAT /
        (SELECT COUNT(DISTINCT order_id)
         FROM orders
         WHERE order_date >= '2024-01-01'::timestamp
           AND order_date < '2025-01-01'::timestamp) * 100 AS support_pct
FROM product_pairs pp
INNER JOIN products p1 ON pp.product_a_id = p1.product_id
INNER JOIN products p2 ON pp.product_b_id = p2.product_id
ORDER BY times_bought_together DESC
LIMIT 100;

-- BASKET SIZE ANALYSIS
-- ============================================================================
WITH basket_sizes AS (
    SELECT
        o.order_id,
        COUNT(oi.product_id) AS items_in_basket,
        SUM(oi.line_total) AS basket_value
    FROM orders o
    INNER JOIN order_items oi
        ON o.order_id = oi.order_id
        AND o.order_date = oi.order_date
    WHERE o.order_date >= '2024-01-01'::timestamp
        AND o.order_date < '2025-01-01'::timestamp
        AND o.order_status = 'completed'
    GROUP BY o.order_id
)
SELECT
    items_in_basket,
    COUNT(*) AS order_count,
    AVG(basket_value) AS avg_basket_value,
    SUM(basket_value) AS total_revenue,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY basket_value) AS median_basket_value
FROM basket_sizes
GROUP BY items_in_basket
ORDER BY items_in_basket;

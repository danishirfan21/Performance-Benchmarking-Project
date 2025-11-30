-- ============================================================================
-- Query 5: Complex Analytics - Product Affinity & Basket Analysis
-- BigQuery Version
-- ============================================================================

WITH product_pairs AS (
    SELECT
        oi1.product_id AS product_a_id,
        oi2.product_id AS product_b_id,
        COUNT(DISTINCT oi1.order_id) AS times_bought_together
    FROM `ecommerce_analytics.order_items` oi1
    INNER JOIN `ecommerce_analytics.order_items` oi2
        ON oi1.order_id = oi2.order_id
        AND oi1.product_id < oi2.product_id
    WHERE DATE(oi1.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
        AND DATE(oi2.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
    GROUP BY oi1.product_id, oi2.product_id
    HAVING COUNT(DISTINCT oi1.order_id) >= 10
)
SELECT
    p1.product_name AS product_a,
    p2.product_name AS product_b,
    pp.times_bought_together,
    SAFE_DIVIDE(
        pp.times_bought_together,
        (SELECT COUNT(DISTINCT order_id)
         FROM `ecommerce_analytics.orders`
         WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-12-31')
    ) * 100 AS support_pct
FROM product_pairs pp
INNER JOIN `ecommerce_analytics.products` p1 ON pp.product_a_id = p1.product_id
INNER JOIN `ecommerce_analytics.products` p2 ON pp.product_b_id = p2.product_id
ORDER BY times_bought_together DESC
LIMIT 100;

-- BASKET SIZE ANALYSIS
-- ============================================================================
WITH basket_sizes AS (
    SELECT
        o.order_id,
        COUNT(oi.product_id) AS items_in_basket,
        SUM(oi.line_total) AS basket_value
    FROM `ecommerce_analytics.orders` o
    INNER JOIN `ecommerce_analytics.order_items` oi
        ON o.order_id = oi.order_id
    WHERE DATE(o.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
        AND DATE(oi.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
        AND o.order_status = 'completed'
    GROUP BY o.order_id
)
SELECT
    items_in_basket,
    COUNT(*) AS order_count,
    AVG(basket_value) AS avg_basket_value,
    SUM(basket_value) AS total_revenue,
    APPROX_QUANTILES(basket_value, 100)[OFFSET(50)] AS median_basket_value
FROM basket_sizes
GROUP BY items_in_basket
ORDER BY items_in_basket;

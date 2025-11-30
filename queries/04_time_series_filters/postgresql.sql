-- ============================================================================
-- Query 4: Time-Series Filters - Daily Revenue Trends
-- PostgreSQL Version
-- ============================================================================
-- Purpose: Filter and aggregate time-series data with date range queries
-- Tests: Partition pruning, date indexing, temporal aggregations
-- ============================================================================

-- OPTIMIZED VERSION (leverages partitioning)
-- ============================================================================
EXPLAIN (ANALYZE, BUFFERS)
WITH daily_metrics AS (
    SELECT
        DATE(o.order_date) AS order_day,
        COUNT(DISTINCT o.order_id) AS daily_orders,
        COUNT(DISTINCT o.customer_id) AS daily_customers,
        SUM(o.total_amount) AS daily_revenue,
        SUM(o.discount_amount) AS daily_discounts,
        AVG(o.total_amount) AS avg_order_value
    FROM orders o
    WHERE o.order_date >= '2024-01-01'::timestamp
        AND o.order_date < '2025-01-01'::timestamp
        AND o.order_status = 'completed'
    GROUP BY DATE(o.order_date)
)
SELECT
    order_day,
    daily_orders,
    daily_customers,
    daily_revenue,
    daily_discounts,
    avg_order_value,
    -- 7-day moving average
    AVG(daily_revenue) OVER (
        ORDER BY order_day
        ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
    ) AS revenue_7day_ma,
    -- 30-day moving average
    AVG(daily_revenue) OVER (
        ORDER BY order_day
        ROWS BETWEEN 29 PRECEDING AND CURRENT ROW
    ) AS revenue_30day_ma,
    -- Month-to-date cumulative
    SUM(daily_revenue) OVER (
        PARTITION BY DATE_TRUNC('month', order_day)
        ORDER BY order_day
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS mtd_revenue,
    -- Year-over-year comparison
    LAG(daily_revenue, 365) OVER (ORDER BY order_day) AS revenue_same_day_last_year
FROM daily_metrics
ORDER BY order_day;

-- HOURLY ANALYSIS for high-frequency data
-- ============================================================================
SELECT
    DATE_TRUNC('hour', o.order_date) AS hour,
    COUNT(*) AS order_count,
    SUM(o.total_amount) AS revenue
FROM orders o
WHERE o.order_date >= '2024-12-01'::timestamp
    AND o.order_date < '2025-01-01'::timestamp
    AND o.order_status = 'completed'
GROUP BY DATE_TRUNC('hour', o.order_date)
ORDER BY hour;

-- CREATE INDEX for time-series queries
CREATE INDEX idx_orders_date_status ON orders(order_date, order_status);

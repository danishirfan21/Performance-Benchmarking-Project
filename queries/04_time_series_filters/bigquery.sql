-- ============================================================================
-- Query 4: Time-Series Filters - Daily Revenue Trends
-- BigQuery Version
-- ============================================================================
-- Purpose: Filter and aggregate time-series data with date range queries
-- Tests: Partition pruning efficiency, temporal aggregations
-- ============================================================================

-- OPTIMIZED VERSION (with explicit partition filter)
-- ============================================================================
WITH daily_metrics AS (
    SELECT
        DATE(o.order_date) AS order_day,
        COUNT(DISTINCT o.order_id) AS daily_orders,
        COUNT(DISTINCT o.customer_id) AS daily_customers,
        SUM(o.total_amount) AS daily_revenue,
        SUM(o.discount_amount) AS daily_discounts,
        AVG(o.total_amount) AS avg_order_value
    FROM `ecommerce_analytics.orders` o
    WHERE DATE(o.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
        AND o.order_status = 'completed'
    GROUP BY order_day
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
        PARTITION BY DATE_TRUNC(order_day, MONTH)
        ORDER BY order_day
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS mtd_revenue,
    -- Year-over-year comparison
    LAG(daily_revenue, 365) OVER (ORDER BY order_day) AS revenue_same_day_last_year,
    -- Growth rate
    SAFE_DIVIDE(
        daily_revenue - LAG(daily_revenue, 365) OVER (ORDER BY order_day),
        LAG(daily_revenue, 365) OVER (ORDER BY order_day)
    ) * 100 AS yoy_growth_pct
FROM daily_metrics
ORDER BY order_day;

-- HOURLY ANALYSIS
-- ============================================================================
SELECT
    TIMESTAMP_TRUNC(o.order_date, HOUR) AS hour,
    COUNT(*) AS order_count,
    SUM(o.total_amount) AS revenue
FROM `ecommerce_analytics.orders` o
WHERE DATE(o.order_date) BETWEEN '2024-12-01' AND '2024-12-31'
    AND o.order_status = 'completed'
GROUP BY hour
ORDER BY hour;

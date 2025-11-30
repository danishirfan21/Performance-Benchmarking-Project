-- ============================================================================
-- Query 2: Window Functions - Customer RFM Analysis & Ranking
-- PostgreSQL Version
-- ============================================================================
-- Purpose: Calculate RFM (Recency, Frequency, Monetary) scores and rankings
-- Tests: Window function performance, partitioning, frame clauses
-- ============================================================================

-- UNOPTIMIZED VERSION (Baseline)
-- ============================================================================
EXPLAIN ANALYZE
SELECT
    customer_id,
    email,
    customer_segment,
    country,
    order_count,
    total_spent,
    avg_order_value,
    days_since_last_order,
    -- Frequency ranking within segment
    PERCENT_RANK() OVER (
        PARTITION BY customer_segment
        ORDER BY order_count DESC
    ) AS frequency_percentile,
    -- Monetary ranking within segment
    PERCENT_RANK() OVER (
        PARTITION BY customer_segment
        ORDER BY total_spent DESC
    ) AS monetary_percentile,
    -- Recency ranking within segment
    PERCENT_RANK() OVER (
        PARTITION BY customer_segment
        ORDER BY days_since_last_order
    ) AS recency_percentile,
    -- Overall customer rank
    ROW_NUMBER() OVER (
        ORDER BY total_spent DESC
    ) AS overall_rank,
    -- Rank within country
    DENSE_RANK() OVER (
        PARTITION BY country
        ORDER BY total_spent DESC
    ) AS country_rank,
    -- Moving average of order value
    AVG(avg_order_value) OVER (
        PARTITION BY customer_segment
        ORDER BY customer_id
        ROWS BETWEEN 100 PRECEDING AND CURRENT ROW
    ) AS segment_moving_avg,
    -- Cumulative percentage of revenue
    SUM(total_spent) OVER (
        ORDER BY total_spent DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) / SUM(total_spent) OVER () * 100 AS cumulative_revenue_pct
FROM (
    SELECT
        c.customer_id,
        c.email,
        c.customer_segment,
        c.country,
        COUNT(o.order_id) AS order_count,
        SUM(o.total_amount) AS total_spent,
        AVG(o.total_amount) AS avg_order_value,
        CURRENT_DATE - MAX(o.order_date)::date AS days_since_last_order
    FROM customers c
    LEFT JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
    GROUP BY c.customer_id, c.email, c.customer_segment, c.country
) customer_metrics
ORDER BY overall_rank
LIMIT 10000;

-- OPTIMIZED VERSION (With indexes and better frame clauses)
-- ============================================================================
-- First create necessary indexes (see postgresql_indexes.sql)

EXPLAIN (ANALYZE, BUFFERS)
WITH customer_metrics AS (
    SELECT
        c.customer_id,
        c.email,
        c.customer_segment,
        c.country,
        COUNT(o.order_id) AS order_count,
        SUM(o.total_amount) AS total_spent,
        AVG(o.total_amount) AS avg_order_value,
        EXTRACT(DAY FROM CURRENT_DATE - MAX(o.order_date)) AS days_since_last_order
    FROM customers c
    INNER JOIN orders o
        ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
    GROUP BY c.customer_id, c.email, c.customer_segment, c.country
    HAVING COUNT(o.order_id) > 0
),
rfm_scores AS (
    SELECT
        customer_id,
        email,
        customer_segment,
        country,
        order_count,
        total_spent,
        avg_order_value,
        days_since_last_order,
        -- Calculate percentiles
        PERCENT_RANK() OVER (
            PARTITION BY customer_segment
            ORDER BY order_count DESC
        ) AS frequency_percentile,
        PERCENT_RANK() OVER (
            PARTITION BY customer_segment
            ORDER BY total_spent DESC
        ) AS monetary_percentile,
        PERCENT_RANK() OVER (
            PARTITION BY customer_segment
            ORDER BY days_since_last_order
        ) AS recency_percentile
    FROM customer_metrics
)
SELECT
    customer_id,
    email,
    customer_segment,
    country,
    order_count,
    total_spent,
    avg_order_value,
    days_since_last_order,
    frequency_percentile,
    monetary_percentile,
    recency_percentile,
    -- Combined RFM score (higher is better)
    (1 - recency_percentile) * 0.3 +
    frequency_percentile * 0.35 +
    monetary_percentile * 0.35 AS rfm_score,
    -- Rankings
    ROW_NUMBER() OVER (ORDER BY total_spent DESC) AS overall_rank,
    DENSE_RANK() OVER (
        PARTITION BY country
        ORDER BY total_spent DESC
    ) AS country_rank,
    -- Segment comparison
    AVG(total_spent) OVER (PARTITION BY customer_segment) AS segment_avg_spent,
    total_spent / NULLIF(AVG(total_spent) OVER (PARTITION BY customer_segment), 0) AS vs_segment_avg
FROM rfm_scores
ORDER BY rfm_score DESC
LIMIT 10000;

-- ============================================================================
-- OPTIMIZATION TECHNIQUES APPLIED:
-- ============================================================================
-- 1. Use CTE to materialize customer_metrics once
-- 2. Separate window functions into logical groups
-- 3. Use INNER JOIN instead of LEFT JOIN (we filter NULL anyway)
-- 4. EXTRACT(DAY) instead of date arithmetic for clarity
-- 5. HAVING clause to eliminate zero-order customers early
-- 6. Reuse window partitions where possible
-- 7. Index on (order_status, customer_id) for efficient filtering

-- ============================================================================
-- ADVANCED: Customer Cohort Analysis with LAG/LEAD
-- ============================================================================
WITH monthly_customer_orders AS (
    SELECT
        c.customer_id,
        c.customer_segment,
        c.registration_date,
        DATE_TRUNC('month', o.order_date) AS order_month,
        COUNT(o.order_id) AS monthly_orders,
        SUM(o.total_amount) AS monthly_spent
    FROM customers c
    INNER JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
    GROUP BY c.customer_id, c.customer_segment, c.registration_date, DATE_TRUNC('month', o.order_date)
)
SELECT
    customer_id,
    customer_segment,
    order_month,
    monthly_orders,
    monthly_spent,
    -- Previous month comparison
    LAG(monthly_spent, 1) OVER (
        PARTITION BY customer_id
        ORDER BY order_month
    ) AS prev_month_spent,
    monthly_spent - LAG(monthly_spent, 1) OVER (
        PARTITION BY customer_id
        ORDER BY order_month
    ) AS month_over_month_change,
    -- Next month preview
    LEAD(monthly_spent, 1) OVER (
        PARTITION BY customer_id
        ORDER BY order_month
    ) AS next_month_spent,
    -- Running total
    SUM(monthly_spent) OVER (
        PARTITION BY customer_id
        ORDER BY order_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_spent,
    -- 3-month moving average
    AVG(monthly_spent) OVER (
        PARTITION BY customer_id
        ORDER BY order_month
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ) AS three_month_avg,
    -- Months since registration
    EXTRACT(MONTH FROM AGE(order_month, DATE_TRUNC('month', registration_date))) AS months_since_registration
FROM monthly_customer_orders
ORDER BY customer_id, order_month;

-- ============================================================================
-- PERFORMANCE TIPS:
-- ============================================================================
-- 1. Window functions create internal sorts - monitor work_mem usage
-- 2. Similar PARTITION BY clauses can share sort operations
-- 3. Use EXPLAIN to verify if sorts are in-memory or on-disk
-- 4. Consider materialized view for frequently accessed RFM scores
-- 5. Frame clauses (ROWS BETWEEN) can be expensive on large partitions
-- 6. DENSE_RANK is slower than ROW_NUMBER (more bookkeeping)

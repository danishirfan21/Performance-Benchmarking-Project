-- ============================================================================
-- Query 2: Window Functions - Customer RFM Analysis & Ranking
-- BigQuery Version
-- ============================================================================
-- Purpose: Calculate RFM (Recency, Frequency, Monetary) scores and rankings
-- Tests: Distributed window function performance, partitioning efficiency
-- ============================================================================

-- OPTIMIZED VERSION (BigQuery automatically optimizes window functions)
-- ============================================================================
WITH customer_metrics AS (
    SELECT
        c.customer_id,
        c.email,
        c.customer_segment,
        c.country,
        COUNT(o.order_id) AS order_count,
        SUM(o.total_amount) AS total_spent,
        AVG(o.total_amount) AS avg_order_value,
        DATE_DIFF(CURRENT_DATE(), MAX(DATE(o.order_date)), DAY) AS days_since_last_order
    FROM `ecommerce_analytics.customers` c
    INNER JOIN `ecommerce_analytics.orders` o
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
        -- Calculate percentiles for RFM scoring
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
    -- Combined RFM score (weighted: Recency 30%, Frequency 35%, Monetary 35%)
    (1 - recency_percentile) * 0.3 +
    frequency_percentile * 0.35 +
    monetary_percentile * 0.35 AS rfm_score,
    -- Rankings
    ROW_NUMBER() OVER (ORDER BY total_spent DESC) AS overall_rank,
    DENSE_RANK() OVER (
        PARTITION BY country
        ORDER BY total_spent DESC
    ) AS country_rank,
    -- Segment benchmarking
    AVG(total_spent) OVER (PARTITION BY customer_segment) AS segment_avg_spent,
    SAFE_DIVIDE(total_spent, AVG(total_spent) OVER (PARTITION BY customer_segment)) AS vs_segment_avg,
    -- Cumulative revenue percentage (Pareto analysis)
    SUM(total_spent) OVER (
        ORDER BY total_spent DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) / SUM(total_spent) OVER () * 100 AS cumulative_revenue_pct
FROM rfm_scores
ORDER BY rfm_score DESC
LIMIT 10000;

-- ============================================================================
-- OPTIMIZATION TECHNIQUES APPLIED:
-- ============================================================================
-- 1. CTE structure for clarity and potential materialization
-- 2. SAFE_DIVIDE to handle division by zero
-- 3. DATE_DIFF for date calculations (more readable)
-- 4. BigQuery automatically:
--    - Distributes window operations across workers
--    - Optimizes partition sorts
--    - Parallelizes frame calculations
-- 5. Clustering on customer_segment in customers table helps PARTITION BY

-- ============================================================================
-- ADVANCED: Customer Cohort Analysis with LAG/LEAD
-- ============================================================================
WITH monthly_customer_orders AS (
    SELECT
        c.customer_id,
        c.customer_segment,
        c.registration_date,
        DATE_TRUNC(DATE(o.order_date), MONTH) AS order_month,
        COUNT(o.order_id) AS monthly_orders,
        SUM(o.total_amount) AS monthly_spent
    FROM `ecommerce_analytics.customers` c
    INNER JOIN `ecommerce_analytics.orders` o
        ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
        AND DATE(o.order_date) >= '2022-01-01'  -- Partition filter
    GROUP BY c.customer_id, c.customer_segment, c.registration_date, order_month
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
    SAFE_DIVIDE(
        monthly_spent - LAG(monthly_spent, 1) OVER (
            PARTITION BY customer_id
            ORDER BY order_month
        ),
        LAG(monthly_spent, 1) OVER (
            PARTITION BY customer_id
            ORDER BY order_month
        )
    ) * 100 AS month_over_month_pct_change,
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
    -- 6-month moving average
    AVG(monthly_spent) OVER (
        PARTITION BY customer_id
        ORDER BY order_month
        ROWS BETWEEN 5 PRECEDING AND CURRENT ROW
    ) AS six_month_avg,
    -- Month number in customer lifecycle
    ROW_NUMBER() OVER (
        PARTITION BY customer_id
        ORDER BY order_month
    ) AS customer_month_number,
    -- Months since registration
    DATE_DIFF(order_month, DATE_TRUNC(registration_date, MONTH), MONTH) AS months_since_registration
FROM monthly_customer_orders
ORDER BY customer_id, order_month;

-- ============================================================================
-- PERCENTILE-BASED SEGMENTATION (Using NTILE)
-- ============================================================================
WITH customer_value AS (
    SELECT
        c.customer_id,
        c.email,
        c.customer_segment,
        COUNT(o.order_id) AS order_count,
        SUM(o.total_amount) AS lifetime_value,
        MAX(DATE(o.order_date)) AS last_order_date
    FROM `ecommerce_analytics.customers` c
    INNER JOIN `ecommerce_analytics.orders` o
        ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
    GROUP BY c.customer_id, c.email, c.customer_segment
)
SELECT
    customer_id,
    email,
    customer_segment,
    order_count,
    lifetime_value,
    last_order_date,
    -- Divide customers into quintiles (5 groups)
    NTILE(5) OVER (ORDER BY lifetime_value DESC) AS value_quintile,
    -- Divide customers into deciles (10 groups)
    NTILE(10) OVER (ORDER BY lifetime_value DESC) AS value_decile,
    -- Percentile bucket labels
    CASE
        WHEN PERCENT_RANK() OVER (ORDER BY lifetime_value DESC) <= 0.01 THEN 'Top 1%'
        WHEN PERCENT_RANK() OVER (ORDER BY lifetime_value DESC) <= 0.05 THEN 'Top 5%'
        WHEN PERCENT_RANK() OVER (ORDER BY lifetime_value DESC) <= 0.10 THEN 'Top 10%'
        WHEN PERCENT_RANK() OVER (ORDER BY lifetime_value DESC) <= 0.25 THEN 'Top 25%'
        ELSE 'Bottom 75%'
    END AS value_tier,
    -- Moving percentile
    CUME_DIST() OVER (ORDER BY lifetime_value) AS cumulative_distribution
FROM customer_value
ORDER BY lifetime_value DESC;

-- ============================================================================
-- YEAR-OVER-YEAR COMPARISON (Advanced window functions)
-- ============================================================================
WITH monthly_metrics AS (
    SELECT
        DATE_TRUNC(DATE(order_date), MONTH) AS month,
        EXTRACT(YEAR FROM order_date) AS year,
        EXTRACT(MONTH FROM order_date) AS month_num,
        COUNT(DISTINCT order_id) AS order_count,
        COUNT(DISTINCT customer_id) AS customer_count,
        SUM(total_amount) AS revenue
    FROM `ecommerce_analytics.orders`
    WHERE order_status = 'completed'
        AND DATE(order_date) >= '2022-01-01'
    GROUP BY month, year, month_num
)
SELECT
    month,
    year,
    month_num,
    order_count,
    customer_count,
    revenue,
    -- Year-over-year comparison
    LAG(revenue, 12) OVER (ORDER BY month) AS revenue_same_month_last_year,
    revenue - LAG(revenue, 12) OVER (ORDER BY month) AS yoy_revenue_change,
    SAFE_DIVIDE(
        revenue - LAG(revenue, 12) OVER (ORDER BY month),
        LAG(revenue, 12) OVER (ORDER BY month)
    ) * 100 AS yoy_revenue_growth_pct,
    -- Rolling 12-month total
    SUM(revenue) OVER (
        ORDER BY month
        ROWS BETWEEN 11 PRECEDING AND CURRENT ROW
    ) AS trailing_12_month_revenue,
    -- Rolling 12-month average
    AVG(revenue) OVER (
        ORDER BY month
        ROWS BETWEEN 11 PRECEDING AND CURRENT ROW
    ) AS trailing_12_month_avg_revenue
FROM monthly_metrics
ORDER BY month;

-- ============================================================================
-- PERFORMANCE OPTIMIZATION TIPS:
-- ============================================================================
-- 1. BigQuery automatically distributes window operations
-- 2. PARTITION BY on high-cardinality columns (customer_id) is efficient
-- 3. Frame clauses (ROWS BETWEEN) are optimized for distributed execution
-- 4. Use NTILE for bucketing instead of manual CASE WHEN
-- 5. SAFE_DIVIDE handles NULL/zero without NULLIF
-- 6. CTEs can be materialized or inlined based on cost
-- 7. Clustering helps PARTITION BY operations

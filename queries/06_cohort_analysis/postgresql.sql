-- ============================================================================
-- Query 6: Cohort Analysis - Customer Retention by Registration Month
-- PostgreSQL Version
-- ============================================================================
-- Purpose: Analyze customer retention by registration cohort
-- Tests: Complex date logic, multiple aggregations, cohort calculations
-- ============================================================================

WITH customer_cohorts AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', registration_date)::date AS cohort_month
    FROM customers
),
customer_orders AS (
    SELECT
        c.customer_id,
        cc.cohort_month,
        DATE_TRUNC('month', o.order_date)::date AS order_month,
        SUM(o.total_amount) AS monthly_spend
    FROM customers c
    INNER JOIN customer_cohorts cc ON c.customer_id = cc.customer_id
    INNER JOIN orders o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
        AND o.order_date >= '2023-01-01'::timestamp
    GROUP BY c.customer_id, cc.cohort_month, DATE_TRUNC('month', o.order_date)
),
cohort_data AS (
    SELECT
        cohort_month,
        order_month,
        EXTRACT(MONTH FROM AGE(order_month, cohort_month))::INTEGER AS months_since_registration,
        COUNT(DISTINCT customer_id) AS active_customers,
        SUM(monthly_spend) AS cohort_revenue
    FROM customer_orders
    GROUP BY cohort_month, order_month
)
SELECT
    cohort_month,
    months_since_registration,
    active_customers,
    cohort_revenue,
    -- Retention rate (% of cohort still active)
    active_customers::FLOAT /
        FIRST_VALUE(active_customers) OVER (
            PARTITION BY cohort_month
            ORDER BY months_since_registration
        ) * 100 AS retention_rate,
    -- Cumulative revenue per cohort
    SUM(cohort_revenue) OVER (
        PARTITION BY cohort_month
        ORDER BY months_since_registration
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_revenue
FROM cohort_data
WHERE months_since_registration <= 12  -- First 12 months
ORDER BY cohort_month, months_since_registration;

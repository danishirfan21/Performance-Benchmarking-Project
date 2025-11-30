-- ============================================================================
-- Query 6: Cohort Analysis - Customer Retention by Registration Month
-- BigQuery Version
-- ============================================================================

WITH customer_cohorts AS (
    SELECT
        customer_id,
        DATE_TRUNC(registration_date, MONTH) AS cohort_month
    FROM `ecommerce_analytics.customers`
),
customer_orders AS (
    SELECT
        c.customer_id,
        cc.cohort_month,
        DATE_TRUNC(DATE(o.order_date), MONTH) AS order_month,
        SUM(o.total_amount) AS monthly_spend
    FROM `ecommerce_analytics.customers` c
    INNER JOIN customer_cohorts cc ON c.customer_id = cc.customer_id
    INNER JOIN `ecommerce_analytics.orders` o ON c.customer_id = o.customer_id
    WHERE o.order_status = 'completed'
        AND DATE(o.order_date) >= '2023-01-01'
    GROUP BY c.customer_id, cc.cohort_month, order_month
),
cohort_data AS (
    SELECT
        cohort_month,
        order_month,
        DATE_DIFF(order_month, cohort_month, MONTH) AS months_since_registration,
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
    -- Retention rate
    SAFE_DIVIDE(
        active_customers,
        FIRST_VALUE(active_customers) OVER (
            PARTITION BY cohort_month
            ORDER BY months_since_registration
        )
    ) * 100 AS retention_rate,
    -- Cumulative revenue per cohort
    SUM(cohort_revenue) OVER (
        PARTITION BY cohort_month
        ORDER BY months_since_registration
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_revenue
FROM cohort_data
WHERE months_since_registration <= 12
ORDER BY cohort_month, months_since_registration;

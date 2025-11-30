-- ============================================================================
-- Query 3: Large Aggregations - Product Category Sales Analysis
-- BigQuery Version
-- ============================================================================
-- Purpose: Multi-dimensional aggregations across large fact tables
-- Tests: Distributed aggregation, columnar scan efficiency
-- ============================================================================

-- OPTIMIZED VERSION (with partition filters)
-- ============================================================================
SELECT
    EXTRACT(YEAR FROM o.order_date) AS year,
    EXTRACT(QUARTER FROM o.order_date) AS quarter,
    EXTRACT(MONTH FROM o.order_date) AS month,
    cat.category_name,
    p.brand,
    o.shipping_country,
    o.payment_method,
    c.customer_segment,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_id) AS unique_customers,
    COUNT(*) AS total_items_sold,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS gross_revenue,
    SUM(oi.quantity * p.cost_price) AS total_cost,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS gross_profit,
    AVG(oi.line_total) AS avg_item_value,
    MAX(oi.line_total) AS max_item_value,
    STDDEV(oi.line_total) AS stddev_item_value,
    SUM(o.discount_amount) AS total_discounts,
    SUM(o.tax_amount) AS total_tax,
    SUM(o.shipping_cost) AS total_shipping
FROM `ecommerce_analytics.orders` o
INNER JOIN `ecommerce_analytics.order_items` oi
    ON o.order_id = oi.order_id
INNER JOIN `ecommerce_analytics.products` p
    ON oi.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
INNER JOIN `ecommerce_analytics.customers` c
    ON o.customer_id = c.customer_id
WHERE o.order_status = 'completed'
    AND DATE(o.order_date) >= '2022-01-01'  -- Partition filter
    AND DATE(oi.order_date) >= '2022-01-01'  -- Partition filter
GROUP BY
    year,
    quarter,
    month,
    cat.category_name,
    p.brand,
    o.shipping_country,
    o.payment_method,
    c.customer_segment;

-- COST-OPTIMIZED VERSION (select only needed columns first)
-- ============================================================================
WITH order_data AS (
    SELECT
        o.order_id,
        o.customer_id,
        o.order_date,
        o.shipping_country,
        o.payment_method,
        o.discount_amount,
        o.tax_amount,
        o.shipping_cost,
        oi.quantity,
        oi.line_total,
        oi.product_id
    FROM `ecommerce_analytics.orders` o
    INNER JOIN `ecommerce_analytics.order_items` oi
        ON o.order_id = oi.order_id
    WHERE o.order_status = 'completed'
        AND DATE(o.order_date) >= '2022-01-01'
        AND DATE(oi.order_date) >= '2022-01-01'
)
SELECT
    EXTRACT(YEAR FROM od.order_date) AS year,
    EXTRACT(QUARTER FROM od.order_date) AS quarter,
    EXTRACT(MONTH FROM od.order_date) AS month,
    cat.category_name,
    p.brand,
    od.shipping_country,
    od.payment_method,
    c.customer_segment,
    COUNT(DISTINCT od.order_id) AS order_count,
    COUNT(DISTINCT od.customer_id) AS unique_customers,
    COUNT(*) AS total_items_sold,
    SUM(od.quantity) AS total_quantity,
    SUM(od.line_total) AS gross_revenue,
    SUM(od.quantity * p.cost_price) AS total_cost,
    SUM(od.line_total - (od.quantity * p.cost_price)) AS gross_profit,
    AVG(od.line_total) AS avg_item_value,
    MAX(od.line_total) AS max_item_value,
    STDDEV(od.line_total) AS stddev_item_value,
    SUM(od.discount_amount) AS total_discounts,
    SUM(od.tax_amount) AS total_tax,
    SUM(od.shipping_cost) AS total_shipping
FROM order_data od
INNER JOIN `ecommerce_analytics.products` p
    ON od.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
INNER JOIN `ecommerce_analytics.customers` c
    ON od.customer_id = c.customer_id
GROUP BY year, quarter, month, cat.category_name, p.brand,
         od.shipping_country, od.payment_method, c.customer_segment;

-- USING ROLLUP for hierarchical aggregations
-- ============================================================================
SELECT
    EXTRACT(YEAR FROM o.order_date) AS year,
    EXTRACT(MONTH FROM o.order_date) AS month,
    cat.category_name,
    p.brand,
    SUM(oi.line_total) AS revenue,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS profit,
    COUNT(DISTINCT o.order_id) AS order_count
FROM `ecommerce_analytics.orders` o
INNER JOIN `ecommerce_analytics.order_items` oi
    ON o.order_id = oi.order_id
INNER JOIN `ecommerce_analytics.products` p
    ON oi.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
WHERE DATE(o.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
    AND DATE(oi.order_date) BETWEEN '2024-01-01' AND '2024-12-31'
    AND o.order_status = 'completed'
GROUP BY ROLLUP(year, month, category_name, brand)
ORDER BY year, month, category_name, brand;

-- APPROXIMATE AGGREGATIONS for faster exploration
-- ============================================================================
SELECT
    DATE_TRUNC(DATE(o.order_date), MONTH) AS month,
    cat.category_name,
    p.brand,
    APPROX_COUNT_DISTINCT(o.order_id) AS approx_order_count,
    APPROX_COUNT_DISTINCT(o.customer_id) AS approx_customer_count,
    SUM(oi.line_total) AS exact_revenue,
    APPROX_QUANTILES(oi.line_total, 100)[OFFSET(50)] AS median_item_value,
    APPROX_QUANTILES(oi.line_total, 100)[OFFSET(95)] AS p95_item_value
FROM `ecommerce_analytics.orders` o
INNER JOIN `ecommerce_analytics.order_items` oi
    ON o.order_id = oi.order_id
INNER JOIN `ecommerce_analytics.products` p
    ON oi.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
WHERE DATE(o.order_date) >= '2024-01-01'
    AND DATE(oi.order_date) >= '2024-01-01'
    AND o.order_status = 'completed'
GROUP BY month, cat.category_name, p.brand
ORDER BY month, cat.category_name, p.brand;

-- MATERIALIZED VIEW alternative (use scheduled queries or BI Engine)
-- Note: BigQuery doesn't support traditional materialized views like PostgreSQL
-- Instead, use scheduled queries to populate summary tables
-- ============================================================================

-- Create summary table (run as scheduled query daily/hourly)
CREATE OR REPLACE TABLE `ecommerce_analytics.monthly_product_sales_summary`
PARTITION BY month
CLUSTER BY category_id, brand
AS
SELECT
    DATE_TRUNC(DATE(o.order_date), MONTH) AS month,
    p.product_id,
    p.product_name,
    cat.category_id,
    cat.category_name,
    p.brand,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_id) AS unique_customers,
    SUM(oi.quantity) AS total_quantity,
    SUM(oi.line_total) AS gross_revenue,
    SUM(oi.quantity * p.cost_price) AS total_cost,
    SUM(oi.line_total - (oi.quantity * p.cost_price)) AS gross_profit,
    AVG(oi.unit_price) AS avg_selling_price
FROM `ecommerce_analytics.orders` o
INNER JOIN `ecommerce_analytics.order_items` oi
    ON o.order_id = oi.order_id
INNER JOIN `ecommerce_analytics.products` p
    ON oi.product_id = p.product_id
INNER JOIN `ecommerce_analytics.categories` cat
    ON p.category_id = cat.category_id
WHERE o.order_status = 'completed'
    AND DATE(o.order_date) >= '2022-01-01'
    AND DATE(oi.order_date) >= '2022-01-01'
GROUP BY month, p.product_id, p.product_name, cat.category_id,
         cat.category_name, p.brand;

-- Query the summary table (much faster and cheaper)
SELECT
    month,
    category_name,
    brand,
    SUM(order_count) AS total_orders,
    SUM(gross_revenue) AS total_revenue,
    SUM(gross_profit) AS total_profit
FROM `ecommerce_analytics.monthly_product_sales_summary`
WHERE month BETWEEN '2024-01-01' AND '2024-12-31'
GROUP BY month, category_name, brand
ORDER BY total_revenue DESC;

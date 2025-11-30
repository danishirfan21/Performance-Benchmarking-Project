-- ============================================================================
-- BigQuery Partitioning and Clustering Strategies
-- Optimized for cost reduction and performance
-- ============================================================================

-- Clustering is already defined in the schema
-- This file demonstrates best practices and management

-- ============================================================================
-- PARTITION AND CLUSTER BEST PRACTICES
-- ============================================================================

/*
KEY PRINCIPLES:

1. PARTITIONING:
   - Always partition by date/timestamp for time-series data
   - Use DAY partitioning for most use cases
   - Consider HOUR partitioning for real-time/streaming data
   - ALWAYS include partition filter in queries to reduce cost

2. CLUSTERING:
   - Cluster by columns used in WHERE clauses
   - Order matters: most selective columns first
   - Max 4 clustering columns
   - Common patterns:
     * Fact tables: cluster by dimension FKs
     * Dimension tables: cluster by category columns

3. COST OPTIMIZATION:
   - Partition filter can reduce costs by 90%+
   - Clustering can reduce costs by 50%+ on filtered queries
   - Combine both for maximum savings
*/

-- ============================================================================
-- VERIFY PARTITIONING AND CLUSTERING
-- ============================================================================

-- Check table metadata
SELECT
    table_name,
    partition_field,
    clustering_fields,
    total_rows,
    total_logical_bytes / POW(10, 9) AS size_gb,
    total_billable_bytes / POW(10, 9) AS billable_gb
FROM `ecommerce_analytics.INFORMATION_SCHEMA.PARTITIONS`
WHERE table_name IN ('orders', 'order_items', 'customers', 'products')
    AND partition_id IS NULL  -- Summary row
ORDER BY table_name;

-- ============================================================================
-- PARTITION MANAGEMENT
-- ============================================================================

-- Set partition expiration (data lifecycle management)
ALTER TABLE `ecommerce_analytics.orders`
SET OPTIONS (
    partition_expiration_days = 1095  -- 3 years
);

-- Require partition filter (enforce cost control in production)
ALTER TABLE `ecommerce_analytics.orders`
SET OPTIONS (
    require_partition_filter = true
);

-- View partition information
SELECT
    table_name,
    partition_id,
    total_rows,
    total_logical_bytes / POW(10, 6) AS size_mb
FROM `ecommerce_analytics.INFORMATION_SCHEMA.PARTITIONS`
WHERE table_name = 'orders'
    AND partition_id IS NOT NULL
ORDER BY partition_id DESC
LIMIT 10;

-- ============================================================================
-- RE-CLUSTERING (Automatic, but can be monitored)
-- ============================================================================

-- BigQuery automatically re-clusters tables
-- Check last modification time
SELECT
    table_name,
    TIMESTAMP_MILLIS(last_modified_time) AS last_modified
FROM `ecommerce_analytics.__TABLES__`
WHERE table_id IN ('orders', 'order_items', 'customers', 'products');

-- ============================================================================
-- COST ESTIMATION QUERIES
-- ============================================================================

-- Estimate query cost BEFORE running (dry run)
-- Use BigQuery Console with "Dry Run" or:

-- Example: Check bytes that would be scanned
SELECT
    COUNT(*) AS estimated_rows
FROM `ecommerce_analytics.orders`
WHERE DATE(order_date) = '2024-01-01';  -- WITH PARTITION FILTER

-- vs

SELECT
    COUNT(*) AS estimated_rows
FROM `ecommerce_analytics.orders`
WHERE order_id = 12345;  -- WITHOUT PARTITION FILTER (expensive!)

-- ============================================================================
-- QUERY OPTIMIZATION PATTERNS
-- ============================================================================

-- EFFICIENT: Partition filter + clustering columns
SELECT customer_id, order_id, total_amount
FROM `ecommerce_analytics.orders`
WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-01-31'  -- Partition filter
    AND customer_id = 12345                                    -- Clustered column
    AND order_status = 'completed';                           -- Clustered column

-- INEFFICIENT: No partition filter
SELECT customer_id, order_id, total_amount
FROM `ecommerce_analytics.orders`
WHERE customer_id = 12345;  -- Scans entire table (3 years!)

-- EFFICIENT: Column selection
SELECT customer_id, total_amount
FROM `ecommerce_analytics.orders`
WHERE DATE(order_date) = CURRENT_DATE();
-- Scans only 2 columns

-- INEFFICIENT: Select all
SELECT *
FROM `ecommerce_analytics.orders`
WHERE DATE(order_date) = CURRENT_DATE();
-- Scans all 15+ columns

-- ============================================================================
-- PARTITION PRUNING EXAMPLES
-- ============================================================================

-- Good: Explicit date range
WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-12-31'

-- Good: Relative date
WHERE DATE(order_date) >= CURRENT_DATE() - 30

-- Good: Single day
WHERE DATE(order_date) = '2024-06-15'

-- Bad: Function that prevents pruning
WHERE EXTRACT(YEAR FROM order_date) = 2024  -- Scans all partitions!

-- Bad: No filter
WHERE customer_id = 12345  -- Scans all partitions!

-- ============================================================================
-- CLUSTERING COLUMN SELECTION GUIDE
-- ============================================================================

/*
ORDERS TABLE:
✅ Cluster by: customer_id, order_status
- Most queries filter by customer_id (high cardinality)
- order_status is common filter (low cardinality but frequent)
- Order matters: high cardinality first

ORDER_ITEMS TABLE:
✅ Cluster by: product_id
- Product analysis is primary use case
- High cardinality column

CUSTOMERS TABLE:
✅ Cluster by: customer_segment, country
- Segment analysis is common
- Geographic filtering is frequent

PRODUCTS TABLE:
✅ Cluster by: category_id, brand
- Category is primary dimension
- Brand is secondary filter
*/

-- ============================================================================
-- MONITORING QUERY PERFORMANCE
-- ============================================================================

-- View query execution history and costs
SELECT
    creation_time,
    query,
    total_bytes_processed / POW(10, 9) AS gb_processed,
    total_slot_ms / 1000 AS slot_seconds,
    TIMESTAMP_DIFF(
        end_time,
        start_time,
        MILLISECOND
    ) / 1000 AS execution_time_sec,
    -- Estimated cost at $5 per TB
    (total_bytes_billed / POW(10, 12)) * 5 AS estimated_cost_usd
FROM `region-us`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
WHERE creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
    AND job_type = 'QUERY'
    AND state = 'DONE'
ORDER BY total_bytes_processed DESC
LIMIT 10;

-- ============================================================================
-- ALTERNATIVE OPTIMIZATION: Integer Range Partitioning
-- ============================================================================

-- For non-time-series data, use integer range partitioning
/*
CREATE TABLE `ecommerce_analytics.orders_by_customer`
PARTITION BY RANGE_BUCKET(customer_id, GENERATE_ARRAY(0, 10000000, 10000))
CLUSTER BY order_date
AS SELECT * FROM `ecommerce_analytics.orders`;
*/

-- ============================================================================
-- COST REDUCTION CHECKLIST
-- ============================================================================

/*
Before running queries:

□ Added DATE(partition_column) filter?
□ Using only needed columns (not SELECT *)?
□ Filtering on clustered columns?
□ Tested with dry run to check bytes scanned?
□ Considered using approximate functions (APPROX_COUNT_DISTINCT)?
□ Using summary tables for repeated queries?
□ Avoided WHERE clauses that prevent partition pruning?

Example cost reduction:
- Full table scan: 500 GB = $2.50
- With partition (1 month): 50 GB = $0.25 (90% savings)
- With partition + clustering: 5 GB = $0.025 (99% savings!)
*/

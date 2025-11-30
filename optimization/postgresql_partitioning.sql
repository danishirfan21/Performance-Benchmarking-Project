-- ============================================================================
-- PostgreSQL Partitioning Strategies
-- Time-based partitioning for analytics optimization
-- ============================================================================

-- Partitioning is already implemented in the main schema
-- This file demonstrates management and best practices

-- ============================================================================
-- PARTITION MAINTENANCE
-- ============================================================================

-- Add new partitions for future data (run quarterly)
-- 2025 Partitions
CREATE TABLE IF NOT EXISTS orders_2025_q1 PARTITION OF orders
    FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');

CREATE TABLE IF NOT EXISTS orders_2025_q2 PARTITION OF orders
    FOR VALUES FROM ('2025-04-01') TO ('2025-07-01');

CREATE TABLE IF NOT EXISTS order_items_2025_q1 PARTITION OF order_items
    FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');

CREATE TABLE IF NOT EXISTS order_items_2025_q2 PARTITION OF order_items
    FOR VALUES FROM ('2025-04-01') TO ('2025-07-01');

-- ============================================================================
-- DROP OLD PARTITIONS (for data retention policies)
-- ============================================================================

-- Example: Drop partitions older than 3 years
-- DROP TABLE IF EXISTS orders_2019_q1;
-- DROP TABLE IF EXISTS orders_2019_q2;
-- DROP TABLE IF EXISTS order_items_2019_q1;
-- DROP TABLE IF EXISTS order_items_2019_q2;

-- ============================================================================
-- DETACH AND ARCHIVE OLD PARTITIONS
-- ============================================================================

-- Detach partition (makes it a standalone table)
-- ALTER TABLE orders DETACH PARTITION orders_2020_q1;

-- Archive to separate tablespace or export
-- CREATE TABLE orders_archive_2020_q1 AS SELECT * FROM orders_2020_q1;

-- ============================================================================
-- PARTITION PRUNING VERIFICATION
-- ============================================================================

-- Verify partition pruning is working
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*)
FROM orders
WHERE order_date >= '2024-01-01'
  AND order_date < '2024-04-01';

-- Should show: "Partitions Pruned: X" in the plan
-- Should only scan orders_2024_q1 partition

-- ============================================================================
-- PARTITION STATISTICS
-- ============================================================================

-- Check partition sizes
SELECT
    schemaname,
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS size
FROM pg_tables
WHERE tablename LIKE 'orders_20%'
   OR tablename LIKE 'order_items_20%'
ORDER BY tablename;

-- Row counts per partition
SELECT
    schemaname,
    tablename,
    n_live_tup AS estimated_rows
FROM pg_stat_user_tables
WHERE tablename LIKE 'orders_20%'
   OR tablename LIKE 'order_items_20%'
ORDER BY tablename;

-- ============================================================================
-- ALTERNATIVE: Daily Partitions (for very high volume)
-- ============================================================================

-- For extremely high-volume data, consider daily partitions
-- This would require partition management automation

/*
CREATE TABLE orders_daily (
    LIKE orders INCLUDING ALL
) PARTITION BY RANGE (order_date);

-- Create daily partitions programmatically
DO $$
DECLARE
    start_date DATE := '2024-01-01';
    end_date DATE := '2024-12-31';
    partition_date DATE;
    partition_name TEXT;
BEGIN
    partition_date := start_date;
    WHILE partition_date <= end_date LOOP
        partition_name := 'orders_' || TO_CHAR(partition_date, 'YYYY_MM_DD');
        EXECUTE format(
            'CREATE TABLE IF NOT EXISTS %I PARTITION OF orders_daily
             FOR VALUES FROM (%L) TO (%L)',
            partition_name,
            partition_date,
            partition_date + INTERVAL '1 day'
        );
        partition_date := partition_date + INTERVAL '1 day';
    END LOOP;
END $$;
*/

-- ============================================================================
-- PARTITION-WISE OPERATIONS
-- ============================================================================

-- Enable partition-wise joins and aggregations
SET enable_partitionwise_join = on;
SET enable_partitionwise_aggregate = on;

-- Test partition-wise aggregation
EXPLAIN (ANALYZE)
SELECT
    DATE_TRUNC('month', order_date) AS month,
    COUNT(*) AS order_count,
    SUM(total_amount) AS revenue
FROM orders
WHERE order_date >= '2024-01-01'
  AND order_date < '2025-01-01'
GROUP BY DATE_TRUNC('month', order_date);

-- Should show parallel scans on each partition

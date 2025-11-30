-- ============================================================================
-- PostgreSQL Indexing Strategy
-- Optimized for Analytical Queries
-- ============================================================================

-- ============================================================================
-- ORDERS TABLE INDEXES
-- ============================================================================

-- Primary index for date-based queries with partition pruning
CREATE INDEX IF NOT EXISTS idx_orders_date_status_customer
ON orders (order_date, order_status, customer_id)
WHERE order_status = 'completed';

-- Customer-centric queries
CREATE INDEX IF NOT EXISTS idx_orders_customer_date
ON orders (customer_id, order_date DESC)
INCLUDE (total_amount, order_status);

-- Status and payment analysis
CREATE INDEX IF NOT EXISTS idx_orders_status_payment
ON orders (order_status, payment_method, order_date);

-- Geographic analysis
CREATE INDEX IF NOT EXISTS idx_orders_country_date
ON orders (shipping_country, order_date)
INCLUDE (total_amount);

-- ============================================================================
-- ORDER_ITEMS TABLE INDEXES
-- ============================================================================

-- Product performance analysis
CREATE INDEX IF NOT EXISTS idx_order_items_product_date
ON order_items (product_id, order_date)
INCLUDE (quantity, line_total);

-- Order lookup and joins
CREATE INDEX IF NOT EXISTS idx_order_items_order_product
ON order_items (order_id, product_id)
INCLUDE (quantity, line_total, unit_price);

-- Date-based item analysis
CREATE INDEX IF NOT EXISTS idx_order_items_date_product
ON order_items (order_date, product_id);

-- ============================================================================
-- CUSTOMERS TABLE INDEXES
-- ============================================================================

-- Segment analysis
CREATE INDEX IF NOT EXISTS idx_customers_segment_country
ON customers (customer_segment, country)
INCLUDE (registration_date, total_lifetime_value);

-- Email lookup (already has unique index, but for completeness)
-- Unique index on email column is created by UNIQUE constraint

-- Registration date analysis
CREATE INDEX IF NOT EXISTS idx_customers_registration_date
ON customers (registration_date)
WHERE is_active = TRUE;

-- Lifetime value ranking
CREATE INDEX IF NOT EXISTS idx_customers_ltv_segment
ON customers (total_lifetime_value DESC, customer_segment);

-- ============================================================================
-- PRODUCTS TABLE INDEXES
-- ============================================================================

-- Category and brand analysis
CREATE INDEX IF NOT EXISTS idx_products_category_brand
ON products (category_id, brand)
INCLUDE (unit_price, cost_price, product_name);

-- Active products filter
CREATE INDEX IF NOT EXISTS idx_products_active
ON products (is_active, category_id)
WHERE is_active = TRUE;

-- Price range queries
CREATE INDEX IF NOT EXISTS idx_products_price_category
ON products (unit_price, category_id);

-- ============================================================================
-- CATEGORIES TABLE INDEXES
-- ============================================================================

-- Parent-child hierarchy
CREATE INDEX IF NOT EXISTS idx_categories_parent
ON categories (parent_category_id);

-- ============================================================================
-- MAINTENANCE OPERATIONS
-- ============================================================================

-- Update table statistics (run regularly, especially after data loads)
ANALYZE orders;
ANALYZE order_items;
ANALYZE customers;
ANALYZE products;
ANALYZE categories;

-- Check index usage statistics
SELECT
    schemaname,
    tablename,
    indexname,
    idx_scan,
    idx_tup_read,
    idx_tup_fetch
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
ORDER BY idx_scan DESC;

-- Find unused indexes (candidates for removal)
SELECT
    schemaname,
    tablename,
    indexname,
    idx_scan
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
    AND idx_scan = 0
    AND indexname NOT LIKE '%_pkey';

-- Check index sizes
SELECT
    tablename,
    indexname,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
ORDER BY pg_relation_size(indexrelid) DESC;

-- Reindex if needed (after bulk updates)
-- REINDEX TABLE CONCURRENTLY orders;
-- REINDEX TABLE CONCURRENTLY order_items;

-- ============================================================================
-- PERFORMANCE CONFIGURATION
-- ============================================================================

-- Recommended postgresql.conf settings for analytics workload:
/*
# Memory settings
shared_buffers = 8GB                    # 25% of system RAM
effective_cache_size = 24GB             # 75% of system RAM
work_mem = 256MB                        # Per operation memory
maintenance_work_mem = 2GB              # For VACUUM, CREATE INDEX

# Query planning
random_page_cost = 1.1                  # For SSD storage
effective_io_concurrency = 200          # For SSD storage
default_statistics_target = 100         # More accurate query plans

# Parallelism
max_parallel_workers_per_gather = 4     # CPU cores available
max_parallel_workers = 8                # Total parallel workers
max_worker_processes = 8                # Background workers

# Partitioning
enable_partition_pruning = on           # Essential for partitioned tables
enable_partitionwise_join = on          # Faster partition joins
enable_partitionwise_aggregate = on     # Faster partition aggregations

# Write-ahead log (if needed)
# wal_buffers = 16MB
# checkpoint_completion_target = 0.9
*/

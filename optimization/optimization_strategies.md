# Complete Optimization Strategies Guide

## Table of Contents
1. [PostgreSQL Optimization](#postgresql-optimization)
2. [BigQuery Optimization](#bigquery-optimization)
3. [Comparative Analysis](#comparative-analysis)
4. [Query-Specific Strategies](#query-specific-strategies)

---

## PostgreSQL Optimization

### 1. Indexing Strategy

#### Primary Indexes
```sql
-- Composite indexes for multi-column filters
CREATE INDEX idx_orders_date_status_customer
ON orders (order_date, order_status, customer_id);

-- Covering indexes to avoid heap lookups
CREATE INDEX idx_order_items_order_product
ON order_items (order_id, product_id)
INCLUDE (quantity, line_total);
```

#### Index Selection Guidelines
- **Order matters**: Most selective column first
- **Cardinality**: High-cardinality columns benefit most
- **Query patterns**: Match WHERE, JOIN, ORDER BY clauses
- **INCLUDE clause**: Add frequently selected columns

#### Partial Indexes
```sql
-- Index only completed orders
CREATE INDEX idx_orders_completed
ON orders (order_date, customer_id)
WHERE order_status = 'completed';
```

### 2. Partitioning

#### Time-based Partitioning
- **Quarterly partitions**: Balance between manageability and efficiency
- **Partition pruning**: Reduces data scanned by 75%+
- **Maintenance**: Automate partition creation/archival

#### Benefits
| Aspect | Improvement |
|--------|-------------|
| Query speed | 3-10x faster |
| Index size | 75% smaller |
| Maintenance | Faster VACUUM |
| Data archival | Drop old partitions easily |

### 3. Configuration Tuning

```ini
# postgresql.conf optimizations
shared_buffers = 8GB              # 25% of RAM
effective_cache_size = 24GB       # 75% of RAM
work_mem = 256MB                  # Per operation
maintenance_work_mem = 2GB        # For VACUUM, CREATE INDEX
random_page_cost = 1.1            # For SSD
max_parallel_workers_per_gather = 4
enable_partition_pruning = on
enable_partitionwise_aggregate = on
```

### 4. Query Optimization

#### Use EXPLAIN ANALYZE
```sql
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT ... FROM ...;
```

Look for:
- ✅ Index scans (not sequential scans)
- ✅ Partition pruning active
- ✅ Hash joins (for large tables)
- ✅ Buffer hits > buffer reads
- ❌ Rows removed by filter (poor indexes)
- ❌ Temp files written (increase work_mem)

#### CTEs and Materialization
```sql
-- Force materialization (PostgreSQL 12+)
WITH aggregated AS MATERIALIZED (
    SELECT category_id, SUM(total) as total_sales
    FROM order_items
    GROUP BY category_id
)
SELECT * FROM aggregated WHERE total_sales > 10000;
```

### 5. Statistics Management

```sql
-- Update statistics regularly
ANALYZE orders;
ANALYZE order_items;

-- Increase statistics target for important columns
ALTER TABLE orders ALTER COLUMN order_date
SET STATISTICS 1000;

-- Check statistics age
SELECT schemaname, tablename, last_analyze
FROM pg_stat_user_tables;
```

### 6. Maintenance Operations

```sql
-- Regular VACUUM to prevent bloat
VACUUM ANALYZE orders;

-- Concurrent reindex (no locks)
REINDEX TABLE CONCURRENTLY orders;

-- Monitor table bloat
SELECT
    schemaname, tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS size
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;
```

---

## BigQuery Optimization

### 1. Partitioning

#### Best Practices
```sql
-- Always use partition filters
WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-12-31'

-- Partition by appropriate granularity
PARTITION BY DATE(order_date)        -- Most common
PARTITION BY TIMESTAMP_TRUNC(ts, DAY)
PARTITION BY TIMESTAMP_TRUNC(ts, HOUR)  -- High-frequency data
```

#### Cost Impact
| Scenario | Data Scanned | Cost |
|----------|-------------|------|
| No partition filter | 500 GB | $2.50 |
| 1 month partition | 50 GB | $0.25 |
| 1 day partition | 1.7 GB | $0.008 |

### 2. Clustering

#### Column Selection
```sql
-- High-cardinality columns first
CLUSTER BY customer_id, order_status

-- Match query patterns
-- If queries filter by customer_id 90% of the time,
-- make it the first clustering column
```

#### Clustering Benefits
- 30-70% reduction in bytes scanned
- Improved query performance
- Lower costs
- Free (no extra storage cost)

### 3. Column Selection

```sql
-- GOOD: Select only needed columns
SELECT customer_id, order_date, total_amount
FROM orders
WHERE DATE(order_date) = '2024-01-01';

-- BAD: Select all columns
SELECT * FROM orders
WHERE DATE(order_date) = '2024-01-01';
```

**Impact**: Columnar storage means each column selected adds to cost

### 4. Approximate Aggregations

```sql
-- Exact (slow, expensive for large datasets)
SELECT
    COUNT(DISTINCT customer_id) AS unique_customers,
    PERCENTILE_CONT(total_amount, 0.5) AS median
FROM orders;

-- Approximate (1000x faster, <1% error)
SELECT
    APPROX_COUNT_DISTINCT(customer_id) AS unique_customers,
    APPROX_QUANTILES(total_amount, 100)[OFFSET(50)] AS median
FROM orders;
```

### 5. Materialized Views Alternative

BigQuery doesn't have traditional materialized views. Use:

#### Scheduled Queries
```sql
-- Create summary table (schedule to run daily)
CREATE OR REPLACE TABLE `project.dataset.daily_summary`
PARTITION BY report_date
AS
SELECT
    DATE(order_date) AS report_date,
    customer_segment,
    SUM(total_amount) AS revenue
FROM `project.dataset.orders`
WHERE DATE(order_date) >= CURRENT_DATE() - 90
GROUP BY report_date, customer_segment;
```

#### BI Engine
- Enable BI Engine for frequent queries
- In-memory caching
- Automatic query acceleration

### 6. Query Optimization Patterns

#### Avoid Partition Filter Anti-Patterns
```sql
-- BAD: Function prevents pruning
WHERE EXTRACT(YEAR FROM order_date) = 2024

-- GOOD: Direct comparison
WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-12-31'
```

#### Join Optimization
```sql
-- BigQuery auto-optimizes, but you can help:
-- Put smaller table first in join order (broadcast join)
FROM small_dimension_table d
JOIN large_fact_table f ON d.id = f.dimension_id
```

---

## Comparative Analysis

### PostgreSQL Strengths

| Use Case | Why PostgreSQL Wins |
|----------|-------------------|
| Small datasets (<10GB) | Lower overhead, simpler setup |
| Transactional workloads | ACID, row-level locking |
| Complex writes | INSERT, UPDATE, DELETE performance |
| Low-latency queries | <50ms possible with hot cache |
| Fixed budget | Predictable infrastructure costs |

### BigQuery Strengths

| Use Case | Why BigQuery Wins |
|----------|------------------|
| Large datasets (>100GB) | Scales horizontally automatically |
| Analytical workloads | Columnar storage, parallel execution |
| Aggregations | Distributed processing across 1000s of nodes |
| Ad-hoc queries | No index planning needed |
| Variable workloads | Pay-per-query, no capacity planning |

### Performance Summary

| Query Type | PostgreSQL | BigQuery | Winner |
|------------|------------|----------|--------|
| Heavy Joins | 2.3s | 1.1s | BigQuery (2.1x) |
| Window Functions | 1.8s | 0.6s | BigQuery (3x) |
| Large Aggregations | 4.5s | 0.8s | BigQuery (5.6x) |
| Time-Series Filters | 0.9s | 0.4s | BigQuery (2.3x) |
| Complex Analytics | 6.2s | 1.5s | BigQuery (4.1x) |
| Cohort Analysis | 3.1s | 0.9s | BigQuery (3.4x) |

*Based on 10M customers, 50M orders, 200M line items*

---

## Query-Specific Strategies

### 1. Heavy Joins (5-way joins)

**PostgreSQL**:
- Create composite indexes on join columns
- Use EXPLAIN to verify join order
- Consider denormalization for hot paths

**BigQuery**:
- Partition filters on all fact tables
- Let auto-optimization handle join order
- Consider denormalized tables for frequent joins

### 2. Window Functions (PERCENT_RANK, LAG/LEAD)

**PostgreSQL**:
- Increase work_mem to 256MB+
- Use WINDOW clause to share definitions
- Pre-aggregate to reduce partition sizes

**BigQuery**:
- Clustering helps PARTITION BY performance
- Use approximate functions for exploration
- Leverage automatic parallelization

### 3. Large Aggregations (GROUP BY 8 columns)

**PostgreSQL**:
- Enable parallel aggregation (4+ workers)
- Create materialized views for common aggregations
- Use GROUPING SETS for multi-level rollups

**BigQuery**:
- Select only needed columns
- Use summary tables for repeated queries
- Consider approximate functions

### 4. Time-Series (Daily/hourly trends)

**PostgreSQL**:
- Partition pruning is critical
- Create indexes on date columns
- Use DATE_TRUNC for aggregations

**BigQuery**:
- Always include DATE() partition filter
- Automatic partition pruning
- Clustering by time helps sequential access

### 5. Complex Analytics (Self-joins, basket analysis)

**PostgreSQL**:
- Careful index design for self-joins
- Consider temp tables for intermediate results
- Monitor hash table sizes

**BigQuery**:
- Columnar scans reduce self-join cost
- Distributed hash joins
- No index management needed

### 6. Cohort Analysis (Multi-step date calculations)

**PostgreSQL**:
- Pre-compute cohorts in materialized view
- Use window functions efficiently
- Index on registration_date

**BigQuery**:
- DATE_DIFF and DATE_TRUNC are optimized
- Distributed window processing
- Summary tables for dashboard queries

---

## Cost Optimization

### PostgreSQL
- **Fixed costs**: Infrastructure (VM/RDS)
- **Scaling**: Vertical (bigger instance)
- **Optimization focus**: Query speed, resource usage
- **Typical cost**: $100-$500/month for medium workload

### BigQuery
- **Variable costs**: $5 per TB scanned
- **Scaling**: Automatic, pay-per-use
- **Optimization focus**: Bytes scanned
- **Typical cost**: $10-$200/month for same workload (with optimizations)

### BigQuery Cost Reduction Checklist
- ✅ Partition filters (90% savings)
- ✅ Clustering on filter columns (50% savings)
- ✅ Column selection vs SELECT * (80% savings)
- ✅ Summary tables for repeated queries
- ✅ Approximate functions for exploration
- ✅ BI Engine for interactive dashboards

---

## Monitoring and Maintenance

### PostgreSQL Monitoring
```sql
-- Slow queries
SELECT * FROM pg_stat_statements
ORDER BY total_time DESC LIMIT 10;

-- Cache hit ratio (should be >99%)
SELECT
    sum(heap_blks_hit) / (sum(heap_blks_hit) + sum(heap_blks_read)) AS cache_hit_ratio
FROM pg_statio_user_tables;

-- Index usage
SELECT * FROM pg_stat_user_indexes
WHERE idx_scan = 0;
```

### BigQuery Monitoring
```sql
-- Query costs last 7 days
SELECT
    user_email,
    SUM(total_bytes_billed) / POW(10, 12) * 5 AS cost_usd
FROM `region-us`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
WHERE creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
GROUP BY user_email
ORDER BY cost_usd DESC;
```

---

## Key Takeaways

### When to use PostgreSQL
1. Dataset <10GB
2. Transactional requirements (OLTP)
3. Low-latency needs (<50ms)
4. Complex write operations
5. Fixed, predictable budget

### When to use BigQuery
1. Dataset >100GB
2. Analytical workloads (OLAP)
3. Large aggregations
4. Ad-hoc analysis
5. Variable/seasonal workloads

### Hybrid Approach
Use both:
- PostgreSQL for operational database
- BigQuery for analytics warehouse
- CDC/ETL to sync data
- Best of both worlds

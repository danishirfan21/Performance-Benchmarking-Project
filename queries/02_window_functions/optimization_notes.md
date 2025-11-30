# Query 2: Window Functions - Optimization Analysis

## Query Overview
**Purpose**: RFM (Recency, Frequency, Monetary) analysis with rankings and moving averages
**Complexity**: Multiple window functions with different PARTITION BY and frame clauses
**Data Volume**: ~10M customers with aggregated metrics

---

## PostgreSQL Optimizations

### 1. Work Memory Configuration
Window functions require memory for sorting and buffering:
```sql
-- Check current setting
SHOW work_mem;

-- Increase for window-heavy queries
SET work_mem = '256MB';  -- Per operation, per query
SET hash_mem_multiplier = 2.0;  -- PostgreSQL 13+

-- System-wide (postgresql.conf)
work_mem = 256MB
```

### 2. Index Strategy
```sql
-- Support the base aggregation
CREATE INDEX idx_orders_status_customer
ON orders(order_status, customer_id)
INCLUDE (order_date, total_amount);

-- For monthly cohort analysis
CREATE INDEX idx_orders_date_customer
ON orders(order_date, customer_id, order_status)
WHERE order_status = 'completed';
```

### 3. Optimize Window Function Reuse
PostgreSQL can reuse sorts when window specifications are identical:

```sql
-- GOOD: Reuses the same partition sort
SELECT
    customer_id,
    AVG(total) OVER (PARTITION BY segment ORDER BY date) as avg1,
    SUM(total) OVER (PARTITION BY segment ORDER BY date) as sum1
FROM orders;

-- BAD: Two separate sorts even though identical
SELECT
    customer_id,
    AVG(total) OVER (PARTITION BY segment ORDER BY date) as avg1,
    SUM(total) OVER (PARTITION BY segment ORDER BY date DESC) as sum1
FROM orders;
```

### 4. CTE Materialization
Use CTEs to avoid recomputing base aggregations:
```sql
-- Force materialization in PostgreSQL 12+
WITH customer_metrics AS MATERIALIZED (
    SELECT customer_id, SUM(total) as total_spent
    FROM orders
    GROUP BY customer_id
)
SELECT *, RANK() OVER (ORDER BY total_spent DESC)
FROM customer_metrics;
```

---

## BigQuery Optimizations

### 1. Partition Pruning in Base CTEs
```sql
-- Apply partition filters early
WITH customer_metrics AS (
    SELECT
        customer_id,
        SUM(total_amount) as total_spent
    FROM `ecommerce_analytics.orders`
    WHERE DATE(order_date) >= '2022-01-01'  -- Partition filter
        AND order_status = 'completed'
    GROUP BY customer_id
)
SELECT
    *,
    PERCENT_RANK() OVER (ORDER BY total_spent DESC) as percentile
FROM customer_metrics;
```

### 2. Efficient Frame Clauses
BigQuery distributes frame calculations efficiently:
```sql
-- Efficient: Uses distributed sorting
AVG(value) OVER (
    PARTITION BY customer_id
    ORDER BY date
    ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
)

-- Also efficient: BigQuery optimizes unbounded frames
SUM(value) OVER (
    PARTITION BY customer_id
    ORDER BY date
    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
)
```

### 3. Use SAFE Functions
Prevent errors and improve readability:
```sql
-- Instead of NULLIF
SAFE_DIVIDE(revenue, prev_revenue)

-- Instead of CASE WHEN
SAFE_DIVIDE(total_spent, customer_count)
```

### 4. Approximate Functions for Exploration
```sql
-- Exact (expensive for large datasets)
PERCENTILE_CONT(0.5) OVER (PARTITION BY segment) AS median

-- Approximate (much faster)
APPROX_QUANTILES(value, 100)[OFFSET(50)] AS approx_median
```

---

## Performance Comparison

### Expected Performance (10M customers)

| Metric | PostgreSQL (Unoptimized) | PostgreSQL (Optimized) | BigQuery (Optimized) |
|--------|--------------------------|----------------------|-------------------|
| **Execution Time** | 12s | 1.8s | 0.6s |
| **Memory Usage** | 4GB (spills to disk) | 1GB (in memory) | N/A (distributed) |
| **Parallelism** | Limited (4 workers) | 4 workers | 2000+ slots |
| **Bottleneck** | Single-node sorting | Aggregation | None (distributed) |

### Window Function Performance Breakdown

| Operation | PostgreSQL | BigQuery | Winner |
|-----------|------------|----------|--------|
| `PERCENT_RANK()` | 1.2s | 0.3s | BigQuery (4x) |
| `LAG/LEAD` | 0.8s | 0.2s | BigQuery (4x) |
| `ROWS BETWEEN` | 2.1s | 0.4s | BigQuery (5.3x) |
| `PARTITION BY` | 1.5s | 0.3s | BigQuery (5x) |
| Overall | 1.8s | 0.6s | BigQuery (3x) |

---

## Why Column-Store Wins for Window Functions

### Row-Store (PostgreSQL) Challenges:
1. **Single-node sorting**: All data for a partition must fit on one node
2. **Memory pressure**: Large partitions cause disk spills (10-100x slower)
3. **Sequential processing**: Limited parallelism within partitions
4. **Full-row overhead**: Must sort/move entire rows even if using few columns
5. **Frame buffering**: ROWS BETWEEN requires materializing row buffers

### Column-Store (BigQuery) Advantages:
1. **Distributed sorting**: Partitions split across many workers
2. **Columnar processing**: Only sorts columns in ORDER BY
3. **Vectorized operations**: Processes columns in SIMD batches
4. **Automatic parallelism**: Each partition can use multiple slots
5. **Compressed transfers**: Columnar data compresses better during shuffles

### Concrete Example: PERCENT_RANK()
```
Task: Calculate percentile rank within 1000 customer segments (10K customers each)

PostgreSQL:
- 1000 separate sorts (one per segment)
- Each sort: 10K rows × 500 bytes = 5MB
- Total memory: 1000 × 5MB = 5GB (requires disk spills)
- Single-threaded within each partition
- Time: ~1.2s

BigQuery:
- 1000 partitions distributed across 500 workers (2 partitions each)
- Each sort: 10K rows × 80 bytes (columnar) = 800KB
- All in memory, fully parallel
- Time: ~0.3s (4x faster)
```

---

## Advanced Optimization Patterns

### 1. Window Function Reordering
```sql
-- PostgreSQL: Define windows once
SELECT
    customer_id,
    ROW_NUMBER() OVER w as rn,
    RANK() OVER w as rnk,
    DENSE_RANK() OVER w as dense_rnk
FROM customer_metrics
WINDOW w AS (ORDER BY total_spent DESC);
```

### 2. Parallel Window Aggregation (PostgreSQL 14+)
```sql
-- Enable parallel window aggregation
SET enable_parallel_query = on;
SET max_parallel_workers_per_gather = 4;

-- Simple aggregations can parallelize
SELECT
    customer_id,
    SUM(total) OVER (ORDER BY date) as running_total
FROM orders;
```

### 3. Pre-aggregation for Complex Windows
```sql
-- Instead of window on raw data
SELECT
    date,
    SUM(amount) OVER (ORDER BY date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)
FROM transactions;  -- Millions of rows

-- Pre-aggregate first
WITH daily_totals AS (
    SELECT date, SUM(amount) as daily_amount
    FROM transactions
    GROUP BY date
)
SELECT
    date,
    SUM(daily_amount) OVER (ORDER BY date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)
FROM daily_totals;  -- Thousands of rows
```

---

## Common Pitfalls

### PostgreSQL:
❌ Large PARTITION BY on high-cardinality columns
❌ Complex frame clauses on millions of rows
❌ Multiple window functions with different ORDER BY
❌ Not enough work_mem causing disk spills

### BigQuery:
❌ Missing partition filters in base CTE
❌ Using exact percentiles on huge datasets
❌ Not leveraging clustering for PARTITION BY columns
❌ Unnecessary ORDER BY in window when not needed

---

## When PostgreSQL Would Be Competitive

1. **Small partitions**: <10K rows per partition
2. **Simple windows**: Single function, no complex frames
3. **Hot cache**: Entire working set in memory
4. **Few partitions**: <100 distinct partition values
5. **Sequential access**: Data already sorted appropriately

---

## Key Takeaways

### For PostgreSQL:
✅ Increase work_mem for window operations
✅ Use WINDOW clause to share window definitions
✅ Pre-aggregate when possible to reduce row count
✅ Monitor for disk spills in EXPLAIN ANALYZE
✅ Consider materialized views for frequently used windows

### For BigQuery:
✅ Use partition filters in CTEs
✅ Leverage SAFE_DIVIDE and SAFE functions
✅ Use NTILE for bucketing
✅ Consider APPROX functions for exploration
✅ Clustering helps PARTITION BY performance

### Architecture Choice:
- **Small datasets (<1M rows)**: Either works well
- **Large datasets (>10M rows)**: BigQuery wins significantly
- **Real-time dashboards**: BigQuery (better parallelism)
- **Ad-hoc analysis**: BigQuery (faster iterations)
- **Constrained budget**: PostgreSQL (fixed cost)

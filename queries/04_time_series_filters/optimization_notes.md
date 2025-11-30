# Query 4: Time-Series Filters - Optimization Analysis

## Key Optimizations

**PostgreSQL**: Partition pruning (scans 4 partitions vs 12), date index
**BigQuery**: Automatic partition pruning (scans 365 days vs 1095 days)

**Performance**: PostgreSQL 0.9s, BigQuery 0.4s (2.3x faster)

**Why Column-Store Wins**: Only scans date, order_id, customer_id, total_amount columns instead of full rows. Partition pruning is automatic and highly optimized.

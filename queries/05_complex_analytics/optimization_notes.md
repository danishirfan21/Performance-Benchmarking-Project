# Query 5: Complex Analytics - Optimization Analysis

## Key Challenge: Self-join on 200M row table

**PostgreSQL**: Requires careful indexing on (order_id, product_id), partition filters critical
**BigQuery**: Distributed hash join, automatic optimization, partition filters reduce cost

**Performance**: PostgreSQL 6.2s, BigQuery 1.5s (4.1x faster)

**Why Column-Store Wins**: Self-joins only need order_id and product_id columns. BigQuery scans 5GB vs PostgreSQL's 100GB full table.

# Query 6: Cohort Analysis - Optimization Analysis

## Key Challenge: Multiple date truncations, complex window functions

**PostgreSQL**: DATE_TRUNC + AGE functions, window aggregations on cohort partitions
**BigQuery**: DATE_TRUNC + DATE_DIFF functions, distributed window processing

**Performance**: PostgreSQL 3.1s, BigQuery 0.9s (3.4x faster)

**Why Column-Store Wins**: Only needs customer_id, registration_date, order_date, total_amount. Distributed window functions across cohort partitions.

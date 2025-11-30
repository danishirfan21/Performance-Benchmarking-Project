# Quick Start Guide

Get your PostgreSQL vs BigQuery benchmark running in 15 minutes!

## Prerequisites

- Python 3.8+
- PostgreSQL 15+ (local or RDS)
- Google Cloud account with BigQuery enabled
- 10GB free disk space

## Step 1: Install Dependencies

```bash
# Clone or download this repository
cd postgres-vs-bigquery-benchmark

# Install Python dependencies
pip install -r requirements.txt
```

## Step 2: Set Up PostgreSQL

```bash
# Create database
createdb ecommerce_analytics

# Create schema
psql ecommerce_analytics < schemas/postgresql_schema.sql

# Create indexes
psql ecommerce_analytics < optimization/postgresql_indexes.sql
```

## Step 3: Set Up BigQuery

```bash
# Authenticate with Google Cloud
gcloud auth login

# Set your project
gcloud config set project YOUR_PROJECT_ID

# Create dataset
bq mk --dataset --location=US ecommerce_analytics

# Create tables
bq query < schemas/bigquery_schema.sql
```

## Step 4: Generate Sample Data

```bash
# Small dataset (10K customers, 50K orders) - for testing
python data_generation/generate_sample_data.py --scale small

# Medium dataset (1M customers, 5M orders) - for real benchmarks
python data_generation/generate_sample_data.py --scale medium

# Large dataset (10M customers, 50M orders) - full-scale test
python data_generation/generate_sample_data.py --scale large
```

## Step 5: Load Data

### PostgreSQL
```bash
cd data
psql ecommerce_analytics -c "\copy categories FROM 'categories.csv' CSV HEADER"
psql ecommerce_analytics -c "\copy products FROM 'products.csv' CSV HEADER"
psql ecommerce_analytics -c "\copy customers FROM 'customers.csv' CSV HEADER"
psql ecommerce_analytics -c "\copy orders FROM 'orders.csv' CSV HEADER"
psql ecommerce_analytics -c "\copy order_items FROM 'order_items.csv' CSV HEADER"

# Update statistics
psql ecommerce_analytics -c "ANALYZE;"
```

### BigQuery
```bash
cd data
bq load --source_format=CSV --autodetect ecommerce_analytics.categories categories.csv
bq load --source_format=CSV --autodetect ecommerce_analytics.products products.csv
bq load --source_format=CSV --autodetect ecommerce_analytics.customers customers.csv
bq load --source_format=CSV --autodetect ecommerce_analytics.orders orders.csv
bq load --source_format=CSV --autodetect ecommerce_analytics.order_items order_items.csv
```

## Step 6: Run Benchmarks

```bash
# Benchmark PostgreSQL
python benchmarks/run_benchmarks.py \
  --database postgresql \
  --iterations 5 \
  --pg-user your_user \
  --pg-password your_password

# Benchmark BigQuery
python benchmarks/run_benchmarks.py \
  --database bigquery \
  --iterations 5 \
  --bq-project YOUR_PROJECT_ID

# Benchmark both
python benchmarks/run_benchmarks.py \
  --database both \
  --iterations 5 \
  --pg-user your_user \
  --bq-project YOUR_PROJECT_ID
```

## Step 7: Analyze Results

Results are saved to `benchmarks/results/benchmark_results.json`

View the summary:
```bash
cat benchmarks/results/benchmark_results.json | python -m json.tool
```

## Step 8: Run Individual Queries

### PostgreSQL
```bash
psql ecommerce_analytics < queries/01_heavy_joins/postgresql.sql
psql ecommerce_analytics < queries/02_window_functions/postgresql.sql
# ... etc
```

### BigQuery
```bash
bq query < queries/01_heavy_joins/bigquery.sql
bq query < queries/02_window_functions/bigquery.sql
# ... etc
```

## Troubleshooting

### PostgreSQL "out of memory" errors
```sql
-- Increase work_mem
ALTER SYSTEM SET work_mem = '256MB';
SELECT pg_reload_conf();
```

### BigQuery "partition filter required" errors
Make sure your queries include:
```sql
WHERE DATE(order_date) BETWEEN '2024-01-01' AND '2024-12-31'
```

### Data generation too slow
Use the `--scale small` option first to test, then scale up:
```bash
python data_generation/generate_sample_data.py --scale small
```

## Next Steps

1. Review query execution plans:
   - PostgreSQL: `EXPLAIN ANALYZE` output
   - BigQuery: Execution details in console

2. Read optimization notes in `/queries/**/optimization_notes.md`

3. Customize queries for your use case

4. Document findings in `reports/performance_report_template.md`

## Estimated Time

| Dataset | Data Generation | Data Load | Benchmarks | Total |
|---------|----------------|-----------|------------|-------|
| Small | 2 min | 1 min | 5 min | **8 min** |
| Medium | 30 min | 10 min | 15 min | **55 min** |
| Large | 5 hours | 2 hours | 1 hour | **8 hours** |

## Resources

- [PostgreSQL Performance Tips](https://wiki.postgresql.org/wiki/Performance_Optimization)
- [BigQuery Best Practices](https://cloud.google.com/bigquery/docs/best-practices)
- [Project README](README.md)
- [Detailed Findings](reports/findings.md)

## Support

For issues or questions:
1. Check the [optimization guides](/optimization/)
2. Review [query notes](/queries/)
3. Open an issue on GitHub

Happy benchmarking! 🚀

#!/usr/bin/env python3
"""
Database Performance Benchmark Runner
Executes benchmark queries against PostgreSQL and BigQuery

Usage:
    python run_benchmarks.py --iterations 5
    python run_benchmarks.py --database postgresql
    python run_benchmarks.py --database bigquery
"""

import argparse
import json
import time
from datetime import datetime
from pathlib import Path
from typing import Dict, List, Any

try:
    import psycopg2
    POSTGRES_AVAILABLE = True
except ImportError:
    POSTGRES_AVAILABLE = False

try:
    from google.cloud import bigquery
    BIGQUERY_AVAILABLE = True
except ImportError:
    BIGQUERY_AVAILABLE = False


class BenchmarkRunner:
    """Runs performance benchmarks"""

    def __init__(self, iterations: int = 3):
        self.iterations = iterations
        self.results = []

    def run_postgresql_query(self, conn, query: str, query_name: str) -> Dict[str, Any]:
        """Execute PostgreSQL query and measure performance"""
        cursor = conn.cursor()

        # Warm-up run
        cursor.execute(query)
        cursor.fetchall()

        # Benchmark runs
        execution_times = []
        for i in range(self.iterations):
            start = time.time()
            cursor.execute(query)
            rows = cursor.fetchall()
            end = time.time()
            execution_times.append(end - start)

        cursor.close()

        return {
            'query_name': query_name,
            'database': 'postgresql',
            'iterations': self.iterations,
            'min_time': min(execution_times),
            'max_time': max(execution_times),
            'avg_time': sum(execution_times) / len(execution_times),
            'execution_times': execution_times,
            'timestamp': datetime.now().isoformat()
        }

    def run_bigquery_query(self, client, query: str, query_name: str) -> Dict[str, Any]:
        """Execute BigQuery query and measure performance"""
        # Warm-up run
        job = client.query(query)
        job.result()

        # Benchmark runs
        execution_times = []
        bytes_processed = []
        bytes_billed = []

        for i in range(self.iterations):
            start = time.time()
            job = client.query(query)
            result = job.result()
            end = time.time()

            execution_times.append(end - start)
            bytes_processed.append(job.total_bytes_processed)
            bytes_billed.append(job.total_bytes_billed)

        return {
            'query_name': query_name,
            'database': 'bigquery',
            'iterations': self.iterations,
            'min_time': min(execution_times),
            'max_time': max(execution_times),
            'avg_time': sum(execution_times) / len(execution_times),
            'execution_times': execution_times,
            'avg_bytes_processed': sum(bytes_processed) / len(bytes_processed),
            'avg_bytes_billed': sum(bytes_billed) / len(bytes_billed),
            'estimated_cost_usd': (sum(bytes_billed) / len(bytes_billed) / 1024**4) * 5,  # $5 per TB
            'timestamp': datetime.now().isoformat()
        }

    def load_queries(self, database: str) -> List[Dict[str, str]]:
        """Load queries for specified database"""
        queries_dir = Path(__file__).parent.parent / 'queries'
        queries = []

        query_dirs = [
            '01_heavy_joins',
            '02_window_functions',
            '03_large_aggregations',
            '04_time_series_filters',
            '05_complex_analytics',
            '06_cohort_analysis'
        ]

        for query_dir in query_dirs:
            query_file = queries_dir / query_dir / f'{database}.sql'
            if query_file.exists():
                with open(query_file, 'r') as f:
                    content = f.read()
                    # Extract the optimized version (skip EXPLAIN ANALYZE and comments)
                    # This is a simple parser - in production, use a proper SQL parser
                    queries.append({
                        'name': query_dir.replace('_', ' ').title(),
                        'file': str(query_file),
                        'sql': content
                    })

        return queries

    def save_results(self, output_file: str):
        """Save benchmark results to JSON"""
        output_path = Path(output_file)
        output_path.parent.mkdir(parents=True, exist_ok=True)

        with open(output_path, 'w') as f:
            json.dump(self.results, f, indent=2)

        print(f"\n✅ Results saved to {output_path}")

    def print_summary(self):
        """Print benchmark summary"""
        print("\n" + "="*80)
        print("BENCHMARK SUMMARY")
        print("="*80)

        for result in self.results:
            print(f"\n{result['query_name']} ({result['database'].upper()})")
            print(f"  Average: {result['avg_time']:.3f}s")
            print(f"  Min:     {result['min_time']:.3f}s")
            print(f"  Max:     {result['max_time']:.3f}s")

            if 'estimated_cost_usd' in result:
                print(f"  Cost:    ${result['estimated_cost_usd']:.4f}")
                print(f"  Bytes:   {result['avg_bytes_processed'] / 1024**3:.2f} GB")


def main():
    parser = argparse.ArgumentParser(description='Run database performance benchmarks')
    parser.add_argument('--database', choices=['postgresql', 'bigquery', 'both'],
                       default='both', help='Which database to benchmark')
    parser.add_argument('--iterations', type=int, default=3,
                       help='Number of iterations per query')
    parser.add_argument('--pg-host', default='localhost', help='PostgreSQL host')
    parser.add_argument('--pg-port', type=int, default=5432, help='PostgreSQL port')
    parser.add_argument('--pg-database', default='ecommerce_analytics', help='PostgreSQL database')
    parser.add_argument('--pg-user', default='postgres', help='PostgreSQL user')
    parser.add_argument('--pg-password', help='PostgreSQL password')
    parser.add_argument('--bq-project', help='BigQuery project ID')
    parser.add_argument('--output', default='benchmarks/results/benchmark_results.json',
                       help='Output file for results')

    args = parser.parse_args()

    runner = BenchmarkRunner(iterations=args.iterations)

    # Run PostgreSQL benchmarks
    if args.database in ['postgresql', 'both']:
        if not POSTGRES_AVAILABLE:
            print("❌ psycopg2 not installed. Install with: pip install psycopg2-binary")
        else:
            print("\n🐘 Running PostgreSQL benchmarks...")
            try:
                conn = psycopg2.connect(
                    host=args.pg_host,
                    port=args.pg_port,
                    database=args.pg_database,
                    user=args.pg_user,
                    password=args.pg_password
                )

                queries = runner.load_queries('postgresql')
                print(f"Found {len(queries)} queries")

                for query_info in queries:
                    print(f"\n  Running: {query_info['name']}...")
                    result = runner.run_postgresql_query(conn, query_info['sql'], query_info['name'])
                    runner.results.append(result)
                    print(f"    ✓ Avg: {result['avg_time']:.3f}s")

                conn.close()
            except Exception as e:
                print(f"❌ PostgreSQL error: {e}")

    # Run BigQuery benchmarks
    if args.database in ['bigquery', 'both']:
        if not BIGQUERY_AVAILABLE:
            print("❌ google-cloud-bigquery not installed. Install with: pip install google-cloud-bigquery")
        else:
            print("\n☁️  Running BigQuery benchmarks...")
            try:
                client = bigquery.Client(project=args.bq_project)

                queries = runner.load_queries('bigquery')
                print(f"Found {len(queries)} queries")

                for query_info in queries:
                    print(f"\n  Running: {query_info['name']}...")
                    result = runner.run_bigquery_query(client, query_info['sql'], query_info['name'])
                    runner.results.append(result)
                    print(f"    ✓ Avg: {result['avg_time']:.3f}s (${result['estimated_cost_usd']:.4f})")

            except Exception as e:
                print(f"❌ BigQuery error: {e}")

    # Print and save results
    runner.print_summary()
    runner.save_results(args.output)

    print("\n📊 To generate a report, use the results file with your analysis tools")


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""
E-Commerce Sample Data Generator
Generates realistic data for PostgreSQL and BigQuery benchmarking

Usage:
    python generate_sample_data.py --customers 1000000 --orders 5000000
    python generate_sample_data.py --scale small
    python generate_sample_data.py --scale medium
    python generate_sample_data.py --scale large
"""

import argparse
import csv
import random
import sys
from datetime import datetime, timedelta
from pathlib import Path
from typing import List, Dict, Any

try:
    from faker import Faker
except ImportError:
    print("Error: faker library not installed")
    print("Install with: pip install faker")
    sys.exit(1)


class ECommerceDataGenerator:
    """Generates realistic e-commerce data"""

    def __init__(self, seed: int = 42):
        self.fake = Faker()
        Faker.seed(seed)
        random.seed(seed)

        # Data stores
        self.categories = []
        self.products = []
        self.customers = []

        # Configuration
        self.brands = ['Nike', 'Adidas', 'Apple', 'Samsung', 'Sony', 'LG',
                      'Dell', 'HP', 'Levi\'s', 'Zara', 'H&M', 'Uniqlo',
                      'Canon', 'Nikon', 'KitchenAid', 'Dyson']

        self.category_tree = {
            'Electronics': ['Smartphones', 'Laptops', 'Cameras', 'Audio', 'Wearables'],
            'Clothing': ['Men', 'Women', 'Kids', 'Shoes', 'Accessories'],
            'Home & Kitchen': ['Furniture', 'Appliances', 'Decor', 'Cookware'],
            'Sports': ['Fitness', 'Outdoor', 'Team Sports', 'Cycling'],
            'Books': ['Fiction', 'Non-Fiction', 'Educational', 'Children']
        }

        self.customer_segments = ['Premium', 'Regular', 'Occasional']
        self.payment_methods = ['credit_card', 'paypal', 'bank_transfer']
        self.order_statuses = ['completed', 'pending', 'cancelled', 'refunded']

    def generate_categories(self) -> List[Dict[str, Any]]:
        """Generate product categories"""
        categories = []
        cat_id = 1

        for parent_name, children in self.category_tree.items():
            # Add parent category
            categories.append({
                'category_id': cat_id,
                'category_name': parent_name,
                'parent_category_id': None,
                'created_at': self.fake.date_time_between(start_date='-5y', end_date='-2y')
            })
            parent_id = cat_id
            cat_id += 1

            # Add child categories
            for child_name in children:
                categories.append({
                    'category_id': cat_id,
                    'category_name': child_name,
                    'parent_category_id': parent_id,
                    'created_at': self.fake.date_time_between(start_date='-5y', end_date='-2y')
                })
                cat_id += 1

        self.categories = categories
        return categories

    def generate_products(self, count: int = 5000) -> List[Dict[str, Any]]:
        """Generate products"""
        if not self.categories:
            self.generate_categories()

        # Only use leaf categories (children)
        leaf_categories = [c for c in self.categories if c['parent_category_id'] is not None]

        products = []
        for i in range(1, count + 1):
            category = random.choice(leaf_categories)
            cost = round(random.uniform(5, 500), 2)
            markup = random.uniform(1.3, 3.0)  # 30% to 200% markup

            products.append({
                'product_id': i,
                'product_name': f"{random.choice(self.brands)} {self.fake.word().title()} {random.randint(100, 9999)}",
                'category_id': category['category_id'],
                'brand': random.choice(self.brands),
                'unit_price': round(cost * markup, 2),
                'cost_price': cost,
                'stock_quantity': random.randint(0, 1000),
                'weight_kg': round(random.uniform(0.1, 20), 2),
                'is_active': random.random() > 0.05,  # 95% active
                'created_at': self.fake.date_time_between(start_date='-4y', end_date='-1y'),
                'updated_at': self.fake.date_time_between(start_date='-1y', end_date='now')
            })

        self.products = products
        return products

    def generate_customers(self, count: int = 1000000) -> List[Dict[str, Any]]:
        """Generate customers"""
        customers = []

        for i in range(1, count + 1):
            if i % 100000 == 0:
                print(f"Generated {i:,} customers...")

            reg_date = self.fake.date_between(start_date='-3y', end_date='-1d')
            segment_weights = [0.1, 0.6, 0.3]  # Premium, Regular, Occasional

            customers.append({
                'customer_id': i,
                'email': f"customer{i}@{self.fake.domain_name()}",
                'first_name': self.fake.first_name(),
                'last_name': self.fake.last_name(),
                'customer_segment': random.choices(self.customer_segments, weights=segment_weights)[0],
                'country': self.fake.country(),
                'state': self.fake.state(),
                'city': self.fake.city(),
                'postal_code': self.fake.postcode(),
                'registration_date': reg_date,
                'last_login_date': self.fake.date_time_between(start_date=reg_date, end_date='now'),
                'total_lifetime_value': 0,  # Will be updated after orders
                'is_active': random.random() > 0.1,  # 90% active
                'created_at': datetime.combine(reg_date, datetime.min.time())
            })

        self.customers = customers
        return customers

    def generate_orders_and_items(self, num_orders: int = 5000000) -> tuple:
        """Generate orders and order items"""
        if not self.customers:
            raise ValueError("Generate customers first")
        if not self.products:
            raise ValueError("Generate products first")

        orders = []
        order_items = []
        order_item_id = 1

        # Generate orders over 3 years
        start_date = datetime(2022, 1, 1)
        end_date = datetime(2024, 12, 31)

        for order_id in range(1, num_orders + 1):
            if order_id % 500000 == 0:
                print(f"Generated {order_id:,} orders...")

            # Order characteristics
            order_date = self.fake.date_time_between(start_date=start_date, end_date=end_date)
            customer = random.choice(self.customers)

            # Order status distribution
            status_weights = [0.85, 0.05, 0.07, 0.03]  # completed, pending, cancelled, refunded
            order_status = random.choices(self.order_statuses, weights=status_weights)[0]

            # Items per order (1-10, weighted towards fewer items)
            num_items = min(random.choices(range(1, 11), weights=[30,25,20,10,7,4,2,1,0.5,0.5])[0], len(self.products))

            # Select products for this order
            order_products = random.sample(self.products, num_items)

            # Generate order items
            order_subtotal = 0
            for product in order_products:
                quantity = random.randint(1, 5)
                discount_pct = random.choices([0, 5, 10, 15, 20], weights=[70, 15, 10, 3, 2])[0]

                line_total = round(product['unit_price'] * quantity * (1 - discount_pct/100), 2)
                order_subtotal += line_total

                order_items.append({
                    'order_item_id': order_item_id,
                    'order_id': order_id,
                    'order_date': order_date,
                    'product_id': product['product_id'],
                    'quantity': quantity,
                    'unit_price': product['unit_price'],
                    'discount_percent': discount_pct,
                    'line_total': line_total,
                    'created_at': order_date
                })
                order_item_id += 1

            # Calculate order totals
            discount_amount = round(order_subtotal * random.uniform(0, 0.1), 2)
            tax_amount = round((order_subtotal - discount_amount) * 0.08, 2)
            shipping_cost = round(random.uniform(0, 20), 2) if random.random() > 0.3 else 0
            total_amount = round(order_subtotal - discount_amount + tax_amount + shipping_cost, 2)

            orders.append({
                'order_id': order_id,
                'customer_id': customer['customer_id'],
                'order_date': order_date,
                'order_status': order_status,
                'payment_method': random.choice(self.payment_methods),
                'shipping_country': customer['country'],
                'shipping_state': customer['state'],
                'shipping_city': customer['city'],
                'shipping_cost': shipping_cost,
                'tax_amount': tax_amount,
                'discount_amount': discount_amount,
                'total_amount': total_amount,
                'created_at': order_date,
                'updated_at': order_date
            })

        return orders, order_items

    def write_csv(self, data: List[Dict], filename: str, output_dir: Path):
        """Write data to CSV file"""
        if not data:
            print(f"No data to write for {filename}")
            return

        filepath = output_dir / filename
        print(f"Writing {len(data):,} rows to {filepath}")

        with open(filepath, 'w', newline='', encoding='utf-8') as f:
            writer = csv.DictWriter(f, fieldnames=data[0].keys())
            writer.writeheader()
            writer.writerows(data)

        print(f"✓ Wrote {filepath} ({filepath.stat().st_size / 1024 / 1024:.2f} MB)")


def main():
    parser = argparse.ArgumentParser(description='Generate e-commerce sample data')
    parser.add_argument('--scale', choices=['small', 'medium', 'large'],
                       help='Predefined data scales')
    parser.add_argument('--customers', type=int, help='Number of customers')
    parser.add_argument('--orders', type=int, help='Number of orders')
    parser.add_argument('--products', type=int, default=5000, help='Number of products')
    parser.add_argument('--output', type=str, default='data', help='Output directory')
    parser.add_argument('--seed', type=int, default=42, help='Random seed')

    args = parser.parse_args()

    # Set scale presets
    if args.scale:
        scales = {
            'small': {'customers': 10000, 'orders': 50000, 'products': 1000},
            'medium': {'customers': 1000000, 'orders': 5000000, 'products': 5000},
            'large': {'customers': 10000000, 'orders': 50000000, 'products': 10000}
        }
        config = scales[args.scale]
        num_customers = config['customers']
        num_orders = config['orders']
        num_products = config['products']
        print(f"\n🎯 Using {args.scale} scale preset:")
    else:
        num_customers = args.customers or 100000
        num_orders = args.orders or 500000
        num_products = args.products
        print(f"\n🎯 Custom configuration:")

    print(f"  - {num_customers:,} customers")
    print(f"  - {num_orders:,} orders")
    print(f"  - {num_products:,} products")

    # Create output directory
    output_dir = Path(args.output)
    output_dir.mkdir(exist_ok=True)

    # Initialize generator
    print(f"\n📊 Initializing data generator (seed={args.seed})...")
    gen = ECommerceDataGenerator(seed=args.seed)

    # Generate data
    print("\n1️⃣ Generating categories...")
    categories = gen.generate_categories()
    gen.write_csv(categories, 'categories.csv', output_dir)

    print("\n2️⃣ Generating products...")
    products = gen.generate_products(num_products)
    gen.write_csv(products, 'products.csv', output_dir)

    print("\n3️⃣ Generating customers...")
    customers = gen.generate_customers(num_customers)
    gen.write_csv(customers, 'customers.csv', output_dir)

    print("\n4️⃣ Generating orders and order items...")
    orders, order_items = gen.generate_orders_and_items(num_orders)
    gen.write_csv(orders, 'orders.csv', output_dir)
    gen.write_csv(order_items, 'order_items.csv', output_dir)

    print("\n✅ Data generation complete!")
    print(f"\n📁 Output directory: {output_dir.absolute()}")
    print("\nNext steps:")
    print("  1. Load data into PostgreSQL:")
    print(f"     psql -d ecommerce_analytics -c \"\\copy categories FROM '{output_dir.absolute()}/categories.csv' CSV HEADER\"")
    print(f"     psql -d ecommerce_analytics -c \"\\copy products FROM '{output_dir.absolute()}/products.csv' CSV HEADER\"")
    print(f"     psql -d ecommerce_analytics -c \"\\copy customers FROM '{output_dir.absolute()}/customers.csv' CSV HEADER\"")
    print(f"     psql -d ecommerce_analytics -c \"\\copy orders FROM '{output_dir.absolute()}/orders.csv' CSV HEADER\"")
    print(f"     psql -d ecommerce_analytics -c \"\\copy order_items FROM '{output_dir.absolute()}/order_items.csv' CSV HEADER\"")
    print("\n  2. Load data into BigQuery:")
    print(f"     bq load --source_format=CSV --autodetect ecommerce_analytics.categories {output_dir.absolute()}/categories.csv")
    print(f"     bq load --source_format=CSV --autodetect ecommerce_analytics.products {output_dir.absolute()}/products.csv")
    print(f"     bq load --source_format=CSV --autodetect ecommerce_analytics.customers {output_dir.absolute()}/customers.csv")
    print(f"     bq load --source_format=CSV --autodetect ecommerce_analytics.orders {output_dir.absolute()}/orders.csv")
    print(f"     bq load --source_format=CSV --autodetect ecommerce_analytics.order_items {output_dir.absolute()}/order_items.csv")


if __name__ == '__main__':
    main()

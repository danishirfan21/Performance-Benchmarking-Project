-- ============================================================================
-- PostgreSQL Schema for E-Commerce Analytics
-- Row-Store Optimized Design
-- ============================================================================

-- Drop existing tables if they exist
DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS customers CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS categories CASCADE;

-- ============================================================================
-- Categories Table
-- ============================================================================
CREATE TABLE categories (
    category_id SERIAL PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL,
    parent_category_id INTEGER REFERENCES categories(category_id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- Products Table
-- ============================================================================
CREATE TABLE products (
    product_id SERIAL PRIMARY KEY,
    product_name VARCHAR(255) NOT NULL,
    category_id INTEGER NOT NULL REFERENCES categories(category_id),
    brand VARCHAR(100),
    unit_price DECIMAL(10,2) NOT NULL,
    cost_price DECIMAL(10,2) NOT NULL,
    stock_quantity INTEGER DEFAULT 0,
    weight_kg DECIMAL(8,2),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- Customers Table
-- ============================================================================
CREATE TABLE customers (
    customer_id SERIAL PRIMARY KEY,
    email VARCHAR(255) NOT NULL UNIQUE,
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    customer_segment VARCHAR(50), -- 'Premium', 'Regular', 'Occasional'
    country VARCHAR(100),
    state VARCHAR(100),
    city VARCHAR(100),
    postal_code VARCHAR(20),
    registration_date DATE NOT NULL,
    last_login_date TIMESTAMP,
    total_lifetime_value DECIMAL(12,2) DEFAULT 0,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- Orders Table (Partitioned by order_date)
-- ============================================================================
CREATE TABLE orders (
    order_id BIGSERIAL,
    customer_id INTEGER NOT NULL REFERENCES customers(customer_id),
    order_date TIMESTAMP NOT NULL,
    order_status VARCHAR(50) NOT NULL, -- 'pending', 'completed', 'cancelled', 'refunded'
    payment_method VARCHAR(50), -- 'credit_card', 'paypal', 'bank_transfer'
    shipping_country VARCHAR(100),
    shipping_state VARCHAR(100),
    shipping_city VARCHAR(100),
    shipping_cost DECIMAL(10,2) DEFAULT 0,
    tax_amount DECIMAL(10,2) DEFAULT 0,
    discount_amount DECIMAL(10,2) DEFAULT 0,
    total_amount DECIMAL(12,2) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (order_id, order_date)
) PARTITION BY RANGE (order_date);

-- Create partitions for each quarter (example for 3 years)
-- 2022 Partitions
CREATE TABLE orders_2022_q1 PARTITION OF orders
    FOR VALUES FROM ('2022-01-01') TO ('2022-04-01');
CREATE TABLE orders_2022_q2 PARTITION OF orders
    FOR VALUES FROM ('2022-04-01') TO ('2022-07-01');
CREATE TABLE orders_2022_q3 PARTITION OF orders
    FOR VALUES FROM ('2022-07-01') TO ('2022-10-01');
CREATE TABLE orders_2022_q4 PARTITION OF orders
    FOR VALUES FROM ('2022-10-01') TO ('2023-01-01');

-- 2023 Partitions
CREATE TABLE orders_2023_q1 PARTITION OF orders
    FOR VALUES FROM ('2023-01-01') TO ('2023-04-01');
CREATE TABLE orders_2023_q2 PARTITION OF orders
    FOR VALUES FROM ('2023-04-01') TO ('2023-07-01');
CREATE TABLE orders_2023_q3 PARTITION OF orders
    FOR VALUES FROM ('2023-07-01') TO ('2023-10-01');
CREATE TABLE orders_2023_q4 PARTITION OF orders
    FOR VALUES FROM ('2023-10-01') TO ('2024-01-01');

-- 2024 Partitions
CREATE TABLE orders_2024_q1 PARTITION OF orders
    FOR VALUES FROM ('2024-01-01') TO ('2024-04-01');
CREATE TABLE orders_2024_q2 PARTITION OF orders
    FOR VALUES FROM ('2024-04-01') TO ('2024-07-01');
CREATE TABLE orders_2024_q3 PARTITION OF orders
    FOR VALUES FROM ('2024-07-01') TO ('2024-10-01');
CREATE TABLE orders_2024_q4 PARTITION OF orders
    FOR VALUES FROM ('2024-10-01') TO ('2025-01-01');

-- ============================================================================
-- Order Items Table (Partitioned by order_date)
-- ============================================================================
CREATE TABLE order_items (
    order_item_id BIGSERIAL,
    order_id BIGINT NOT NULL,
    order_date TIMESTAMP NOT NULL, -- Denormalized for partitioning
    product_id INTEGER NOT NULL REFERENCES products(product_id),
    quantity INTEGER NOT NULL,
    unit_price DECIMAL(10,2) NOT NULL,
    discount_percent DECIMAL(5,2) DEFAULT 0,
    line_total DECIMAL(12,2) NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (order_item_id, order_date),
    FOREIGN KEY (order_id, order_date) REFERENCES orders(order_id, order_date)
) PARTITION BY RANGE (order_date);

-- Create matching partitions for order_items
-- 2022 Partitions
CREATE TABLE order_items_2022_q1 PARTITION OF order_items
    FOR VALUES FROM ('2022-01-01') TO ('2022-04-01');
CREATE TABLE order_items_2022_q2 PARTITION OF order_items
    FOR VALUES FROM ('2022-04-01') TO ('2022-07-01');
CREATE TABLE order_items_2022_q3 PARTITION OF order_items
    FOR VALUES FROM ('2022-07-01') TO ('2022-10-01');
CREATE TABLE order_items_2022_q4 PARTITION OF order_items
    FOR VALUES FROM ('2022-10-01') TO ('2023-01-01');

-- 2023 Partitions
CREATE TABLE order_items_2023_q1 PARTITION OF order_items
    FOR VALUES FROM ('2023-01-01') TO ('2023-04-01');
CREATE TABLE order_items_2023_q2 PARTITION OF order_items
    FOR VALUES FROM ('2023-04-01') TO ('2023-07-01');
CREATE TABLE order_items_2023_q3 PARTITION OF order_items
    FOR VALUES FROM ('2023-07-01') TO ('2023-10-01');
CREATE TABLE order_items_2023_q4 PARTITION OF order_items
    FOR VALUES FROM ('2023-10-01') TO ('2024-01-01');

-- 2024 Partitions
CREATE TABLE order_items_2024_q1 PARTITION OF order_items
    FOR VALUES FROM ('2024-01-01') TO ('2024-04-01');
CREATE TABLE order_items_2024_q2 PARTITION OF order_items
    FOR VALUES FROM ('2024-04-01') TO ('2024-07-01');
CREATE TABLE order_items_2024_q3 PARTITION OF order_items
    FOR VALUES FROM ('2024-07-01') TO ('2024-10-01');
CREATE TABLE order_items_2024_q4 PARTITION OF order_items
    FOR VALUES FROM ('2024-10-01') TO ('2025-01-01');

-- ============================================================================
-- Comments for Documentation
-- ============================================================================
COMMENT ON TABLE categories IS 'Product category hierarchy';
COMMENT ON TABLE products IS 'Product catalog with pricing and inventory';
COMMENT ON TABLE customers IS 'Customer master data with segmentation';
COMMENT ON TABLE orders IS 'Order headers partitioned by order_date';
COMMENT ON TABLE order_items IS 'Order line items partitioned by order_date';

-- ============================================================================
-- Create sequences for manual ID generation if needed
-- ============================================================================
CREATE SEQUENCE IF NOT EXISTS order_items_seq START 1;

-- ============================================================================
-- Grant permissions (adjust as needed)
-- ============================================================================
-- GRANT SELECT ON ALL TABLES IN SCHEMA public TO analytics_user;
-- GRANT INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO app_user;

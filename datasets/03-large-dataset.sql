-- =============================================================================
-- ShopSphere at scale - the Week 06 performance dataset (schema "perf")
-- Dialect: PostgreSQL 14+ (tested on 17)
--
-- Builds about 3.1 million rows (~300 MB on disk) in a separate schema so that query plans,
-- index choices and statistics behave the way they do in production. The small ShopSphere
-- tables in "public" are untouched, and the lab's "Reset database" does not remove this schema.
--
-- Load it:   .\lab.ps1 bigdata   (Windows)        ./lab.sh bigdata   (macOS, Linux)
-- Manually:  psql -U <user> -d sql_practice -v ON_ERROR_STOP=1 -f 03-large-dataset.sql
-- Remove:    DROP SCHEMA perf CASCADE;
--
-- The script is idempotent (it drops and rebuilds the schema) and deterministic: setseed()
-- fixes the random sequence, so everyone gets the same rows, row counts and plan shapes.
-- Only primary keys, one UNIQUE constraint and the foreign keys exist afterwards. Adding the
-- right indexes is the point of Week 06.
-- =============================================================================

SET client_min_messages = warning;
SET statement_timeout = 0;

DROP SCHEMA IF EXISTS perf CASCADE;
CREATE SCHEMA perf;

CREATE TABLE perf.customers (
    customer_id  BIGINT        PRIMARY KEY,
    email        VARCHAR(100)  NOT NULL UNIQUE,
    first_name   VARCHAR(50)   NOT NULL,
    last_name    VARCHAR(50)   NOT NULL,
    city         VARCHAR(50)   NOT NULL,
    country      VARCHAR(50)   NOT NULL,
    signup_date  DATE          NOT NULL
);

CREATE TABLE perf.products (
    product_id  INTEGER        PRIMARY KEY,
    name        VARCHAR(100)   NOT NULL,
    category    VARCHAR(50)    NOT NULL,
    unit_price  NUMERIC(10,2)  NOT NULL
);

CREATE TABLE perf.orders (
    order_id     BIGINT       PRIMARY KEY,
    customer_id  BIGINT       NOT NULL,
    order_date   TIMESTAMP    NOT NULL,
    status       VARCHAR(20)  NOT NULL,
    channel      VARCHAR(10)  NOT NULL
);

CREATE TABLE perf.order_items (
    order_id    BIGINT         NOT NULL,
    line_no     SMALLINT       NOT NULL,
    product_id  INTEGER        NOT NULL,
    quantity    INTEGER        NOT NULL,
    unit_price  NUMERIC(10,2)  NOT NULL,
    PRIMARY KEY (order_id, line_no)
);

DO $$ BEGIN PERFORM setseed(0.42); END $$;

-- 100,000 customers. City and country are perfectly correlated (Exercise 6), the big Indian
-- cities are the most common, and every 20th email has mixed case (Exercise 4).
WITH g AS (
    SELECT i, 1 + floor(random() ^ 2 * 12)::int AS k
    FROM   generate_series(1, 100000) AS i
)
INSERT INTO perf.customers
SELECT g.i,
       CASE WHEN g.i % 20 = 0 THEN 'User' || g.i || '@Example.com'
            ELSE 'user' || g.i || '@example.com' END,
       (ARRAY['Aarav','Diya','Kabir','Meera','Rohan','Sara','Vikram','Anya','Arjun','Zara'])[1 + g.i % 10],
       (ARRAY['Sharma','Patel','Iyer','Khan','Reddy','Das','Mehta','Smith','Garcia','Chen'])[1 + (g.i / 10) % 10],
       c.city,
       c.country,
       DATE '2020-01-01' + (g.i * 1460 / 100000)::int
FROM   g
JOIN  (VALUES ( 1, 'Mumbai',        'India'),     ( 2, 'Delhi',      'India'),
              ( 3, 'Bengaluru',     'India'),     ( 4, 'Pune',       'India'),
              ( 5, 'Chennai',       'India'),     ( 6, 'Hyderabad',  'India'),
              ( 7, 'New York',      'USA'),       ( 8, 'Austin',     'USA'),
              ( 9, 'San Francisco', 'USA'),       (10, 'London',     'UK'),
              (11, 'Manchester',    'UK'),        (12, 'Singapore',  'Singapore')
      ) AS c (k, city, country) ON c.k = g.k;

-- 1,000 products across ten categories; one in five has "Pro" in its name (Exercise 4).
INSERT INTO perf.products
SELECT i,
       (ARRAY['Basic','Plus','Pro','Max','Mini'])[1 + i % 5] || ' '
           || (ARRAY['Laptop','Phone','Tablet','Monitor','Keyboard','Mouse','Headphones',
                     'Speaker','Camera','Router'])[1 + (i / 5) % 10] || ' ' || lpad(i::text, 4, '0'),
       (ARRAY['Computers','Phones','Tablets','Displays','Accessories','Accessories','Audio',
              'Audio','Cameras','Networking'])[1 + (i / 5) % 10],
       round((5 + random() * 995)::numeric, 2)
FROM   generate_series(1, 1000) AS i;

-- 1,000,000 orders from 2021-01-01 to the end of 2024, inserted in date order (so order_date is
-- physically correlated with the heap - Exercise 3 uses that for BRIN). Customer activity is
-- heavily skewed: low customer_ids are the frequent buyers (Exercise 6). Only the newest orders
-- can still be pending or shipped, which makes them a tiny fraction (Exercise 3, partial index).
WITH g AS (
    SELECT i, random() AS r_customer, random() AS r_status, random() AS r_channel, random() AS r_time
    FROM   generate_series(1, 1000000) AS i
)
INSERT INTO perf.orders
SELECT i,
       1 + floor(100000 * r_customer ^ 3)::bigint,
       date_trunc('second', TIMESTAMP '2021-01-01' + i * INTERVAL '126 seconds' + r_time * INTERVAL '1 hour'),
       CASE WHEN i > 990000 AND r_status < 0.50 THEN 'pending'
            WHEN i > 990000 AND r_status < 0.80 THEN 'shipped'
            WHEN i > 990000                     THEN 'delivered'
            WHEN r_status < 0.90                THEN 'delivered'
            WHEN r_status < 0.95                THEN 'cancelled'
            ELSE                                     'returned' END,
       CASE WHEN r_channel < 0.70 THEN 'web'
            WHEN r_channel < 0.95 THEN 'app'
            ELSE                       'store' END
FROM   g;

-- 2,000,000 order lines: one to three per order, popular products favoured.
WITH g AS (
    SELECT o.i                                   AS order_id,
           l.n                                   AS line_no,
           1 + floor(1000 * random() ^ 2)::int   AS product_id,
           1 + floor(random() * 3)::int          AS quantity
    FROM   generate_series(1, 1000000) AS o (i)
    CROSS JOIN LATERAL generate_series(1, 1 + o.i % 3) AS l (n)
)
INSERT INTO perf.order_items
SELECT g.order_id, g.line_no, g.product_id, g.quantity, p.unit_price
FROM   g
JOIN   perf.products AS p ON p.product_id = g.product_id;

-- Foreign keys are added after the load (validating once is far cheaper than per row).
-- Note that none of the referencing columns is indexed yet.
ALTER TABLE perf.orders      ADD FOREIGN KEY (customer_id) REFERENCES perf.customers (customer_id);
ALTER TABLE perf.order_items ADD FOREIGN KEY (order_id)    REFERENCES perf.orders (order_id);
ALTER TABLE perf.order_items ADD FOREIGN KEY (product_id)  REFERENCES perf.products (product_id);

-- Fresh statistics and an all-visible visibility map, so plans (including index-only scans)
-- are stable from the first query.
VACUUM (ANALYZE) perf.customers;
VACUUM (ANALYZE) perf.products;
VACUUM (ANALYZE) perf.orders;
VACUUM (ANALYZE) perf.order_items;

SELECT 'perf.customers'   AS table_name, COUNT(*) AS row_count FROM perf.customers
UNION ALL SELECT 'perf.products',    COUNT(*) FROM perf.products
UNION ALL SELECT 'perf.orders',      COUNT(*) FROM perf.orders
UNION ALL SELECT 'perf.order_items', COUNT(*) FROM perf.order_items;

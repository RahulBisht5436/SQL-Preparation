-- Week 05 - Exercise 2 - Normalise to 3NF
-- Run this file as the learner (the lab's Run button, or psql -U learner) so that you own the
-- legacy_clean schema it creates. Re-running it rebuilds the schema from scratch.
--
-- Functional dependencies found in Exercise 1 (after cleaning):
--   LOWER(customer_email)  -> customer_name, customer_city
--   LOWER(customer_email)  ->> phone              (multi-valued: one customer, many phones)
--   product_sku            -> product_name, category
--   sales_rep              -> rep_office
--   order_ref              -> order_date, customer, sales_rep
--   (order_ref, product_sku) -> quantity, unit_price
-- One table per determinant gives 3NF (in fact BCNF: every determinant is a key of its table).
--
-- Survivorship rule for conflicting copies: the value on the customer's / product's / rep's most
-- recent order wins (latest order_date, then highest order_ref). DISTINCT ON keeps the first row of
-- each group in ORDER BY order, which is exactly "the latest row per key".

-- 2.1 customers: 7 rows (Ravi's two email spellings collapse into one customer)
-- @check 2.1 columns=email,full_name,city
SELECT DISTINCT ON (LOWER(customer_email))
       LOWER(customer_email)  AS email,
       customer_name          AS full_name,
       customer_city          AS city
FROM   legacy_orders
ORDER  BY LOWER(customer_email), order_date DESC, order_ref DESC;

-- 2.2 customer_phones: 7 rows. string_to_array splits the packed column, unnest turns the array into
--     rows, TRIM removes the space after each ';'. A NULL column produces no rows at all.
-- @check 2.2 columns=email,phone
SELECT DISTINCT
       LOWER(lo.customer_email)  AS email,
       TRIM(p.phone)             AS phone
FROM   legacy_orders AS lo
CROSS  JOIN LATERAL unnest(string_to_array(lo.customer_phones, ';')) AS p (phone)
WHERE  TRIM(p.phone) <> ''
ORDER  BY email, phone;

-- 2.3 products: 6 rows, name and category from each SKU's most recent order line
-- @check 2.3 columns=product_sku,product_name,category
SELECT DISTINCT ON (product_sku)
       product_sku, product_name, category
FROM   legacy_orders
ORDER  BY product_sku, order_date DESC, order_ref DESC;

-- 2.4 orders: 11 rows. L-1005's two dates disagree; the earliest is taken as the order date.
-- @check 2.4 columns=order_ref,order_date,customer_email,sales_rep
SELECT order_ref,
       MIN(order_date)             AS order_date,
       MIN(LOWER(customer_email))  AS customer_email,
       MIN(sales_rep)              AS sales_rep
FROM   legacy_orders
GROUP  BY order_ref
ORDER  BY order_ref;

-- 2.5 sales_reps: 2 rows, office from each rep's most recent order
-- @check 2.5 columns=sales_rep,office
SELECT DISTINCT ON (sales_rep)
       sales_rep, rep_office AS office
FROM   legacy_orders
WHERE  sales_rep IS NOT NULL
ORDER  BY sales_rep, order_date DESC, order_ref DESC;

-- 2.6 order_lines: 17 rows. unit_price stays here: it depends on the whole key (order, SKU).
-- @check 2.6 columns=order_ref,product_sku,quantity,unit_price
SELECT order_ref, product_sku, quantity, unit_price
FROM   legacy_orders
ORDER  BY order_ref, product_sku;

-- -----------------------------------------------------------------------------
-- 2.7 Build the normalised schema and load it (not auto-checked: verify with the queries at the end)
-- -----------------------------------------------------------------------------
DROP SCHEMA IF EXISTS legacy_clean CASCADE;
CREATE SCHEMA legacy_clean;

CREATE TABLE legacy_clean.customers (
    customer_id  BIGINT        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email        VARCHAR(100)  NOT NULL UNIQUE CHECK (email = LOWER(email)),
    full_name    VARCHAR(100)  NOT NULL,
    city         VARCHAR(50)
);

CREATE TABLE legacy_clean.customer_phones (
    customer_id  BIGINT       NOT NULL REFERENCES legacy_clean.customers ON DELETE CASCADE,
    phone        VARCHAR(30)  NOT NULL CHECK (phone <> ''),
    PRIMARY KEY (customer_id, phone)
);

CREATE TABLE legacy_clean.sales_reps (
    rep_id  INTEGER      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name    VARCHAR(50)  NOT NULL UNIQUE,
    office  VARCHAR(50)  NOT NULL
);

CREATE TABLE legacy_clean.products (
    product_sku   VARCHAR(20)   PRIMARY KEY,
    product_name  VARCHAR(100)  NOT NULL,
    category      VARCHAR(50)   NOT NULL
);

CREATE TABLE legacy_clean.orders (
    order_ref    VARCHAR(10)  PRIMARY KEY,
    order_date   DATE         NOT NULL,
    customer_id  BIGINT       NOT NULL REFERENCES legacy_clean.customers,
    rep_id       INTEGER      REFERENCES legacy_clean.sales_reps        -- NULL = online order
);

CREATE TABLE legacy_clean.order_lines (
    order_ref    VARCHAR(10)    NOT NULL REFERENCES legacy_clean.orders ON DELETE CASCADE,
    product_sku  VARCHAR(20)    NOT NULL REFERENCES legacy_clean.products,
    quantity     INTEGER        NOT NULL CHECK (quantity > 0),
    unit_price   NUMERIC(10,2)  NOT NULL CHECK (unit_price >= 0),
    PRIMARY KEY (order_ref, product_sku)
);
CREATE INDEX ON legacy_clean.order_lines (product_sku);
CREATE INDEX ON legacy_clean.orders (customer_id);
CREATE INDEX ON legacy_clean.orders (rep_id);

-- Load parents before children. Each INSERT ... SELECT is the corresponding graded query above.
INSERT INTO legacy_clean.customers (email, full_name, city)
SELECT DISTINCT ON (LOWER(customer_email)) LOWER(customer_email), customer_name, customer_city
FROM   legacy_orders
ORDER  BY LOWER(customer_email), order_date DESC, order_ref DESC;

INSERT INTO legacy_clean.customer_phones (customer_id, phone)
SELECT DISTINCT c.customer_id, TRIM(p.phone)
FROM   legacy_orders AS lo
CROSS  JOIN LATERAL unnest(string_to_array(lo.customer_phones, ';')) AS p (phone)
JOIN   legacy_clean.customers AS c ON c.email = LOWER(lo.customer_email)
WHERE  TRIM(p.phone) <> '';

INSERT INTO legacy_clean.sales_reps (name, office)
SELECT DISTINCT ON (sales_rep) sales_rep, rep_office
FROM   legacy_orders
WHERE  sales_rep IS NOT NULL
ORDER  BY sales_rep, order_date DESC, order_ref DESC;

INSERT INTO legacy_clean.products (product_sku, product_name, category)
SELECT DISTINCT ON (product_sku) product_sku, product_name, category
FROM   legacy_orders
ORDER  BY product_sku, order_date DESC, order_ref DESC;

INSERT INTO legacy_clean.orders (order_ref, order_date, customer_id, rep_id)
SELECT lo.order_ref, MIN(lo.order_date), MIN(c.customer_id), MIN(r.rep_id)
FROM   legacy_orders AS lo
JOIN   legacy_clean.customers  AS c ON c.email = LOWER(lo.customer_email)
LEFT   JOIN legacy_clean.sales_reps AS r ON r.name = lo.sales_rep
GROUP  BY lo.order_ref;

INSERT INTO legacy_clean.order_lines (order_ref, product_sku, quantity, unit_price)
SELECT order_ref, product_sku, quantity, unit_price
FROM   legacy_orders;

-- Acceptance check 1: row counts. Expected 7, 7, 2, 6, 11, 17.
SELECT 'customers' AS table_name, COUNT(*) AS row_count FROM legacy_clean.customers
UNION ALL SELECT 'customer_phones', COUNT(*) FROM legacy_clean.customer_phones
UNION ALL SELECT 'sales_reps',      COUNT(*) FROM legacy_clean.sales_reps
UNION ALL SELECT 'products',        COUNT(*) FROM legacy_clean.products
UNION ALL SELECT 'orders',          COUNT(*) FROM legacy_clean.orders
UNION ALL SELECT 'order_lines',     COUNT(*) FROM legacy_clean.order_lines;

-- Acceptance check 2: the decomposition is lossless for the facts that were never in conflict.
-- Joining the tables back together must reproduce every legacy line exactly (0 rows each way).
WITH rebuilt AS (
    SELECT o.order_ref, ol.product_sku, c.email, ol.quantity, ol.unit_price
    FROM   legacy_clean.order_lines AS ol
    JOIN   legacy_clean.orders      AS o ON o.order_ref = ol.order_ref
    JOIN   legacy_clean.customers   AS c ON c.customer_id = o.customer_id
),
original AS (
    SELECT order_ref, product_sku, LOWER(customer_email) AS email, quantity, unit_price
    FROM   legacy_orders
)
SELECT 'missing from rebuilt' AS problem, * FROM (SELECT * FROM original EXCEPT SELECT * FROM rebuilt) AS m
UNION ALL
SELECT 'extra in rebuilt', * FROM (SELECT * FROM rebuilt EXCEPT SELECT * FROM original) AS x;

-- Acceptance check 3: the anomalies are now impossible. Renaming a product is one UPDATE of one row,
-- and the old system's two spellings of SKU-104 cannot come back.
SELECT product_sku, product_name FROM legacy_clean.products ORDER BY product_sku;

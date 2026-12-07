-- Week 05 - Exercise 7 - Mini-capstone: a star schema for sales analytics
-- 7.1 and 7.2 are auto-checked: they are the SELECTs that load the date dimension and the fact table.
-- 7.3-7.5 build and query the mart schema; run the whole file as the learner (lab Run or psql).
-- It is idempotent.

-- 7.1 The date dimension: one row per day of 2023 and 2024 (731 rows; 2024 is a leap year).
--     date_key is an integer YYYYMMDD: readable, sortable, and stable across reloads.
--     FMMonth = full month name without the blank padding that 'Month' adds.
-- @check 7.1 columns=date_key,full_date,year,quarter,month,month_name,iso_day_of_week,is_weekend
SELECT TO_CHAR(d, 'YYYYMMDD')::INTEGER           AS date_key,
       d::DATE                                   AS full_date,
       EXTRACT(YEAR    FROM d)::INTEGER          AS year,
       EXTRACT(QUARTER FROM d)::INTEGER          AS quarter,
       EXTRACT(MONTH   FROM d)::INTEGER          AS month,
       TO_CHAR(d, 'FMMonth')                     AS month_name,
       EXTRACT(ISODOW  FROM d)::INTEGER          AS iso_day_of_week,
       EXTRACT(ISODOW  FROM d) IN (6, 7)         AS is_weekend
FROM   generate_series(DATE '2023-01-01', DATE '2024-12-31', INTERVAL '1 day') AS g (d)
ORDER  BY date_key;

-- 7.2 The fact rows: one per order line of a completed (delivered or shipped) order. The grain is
--     "one product on one order". Measures are additive: revenue and cost can be summed along any
--     dimension. Cost uses the product's current unit_cost (the only cost the source keeps).
-- @check 7.2 columns=order_id,product_id,customer_id,date_key,quantity,revenue,cost
SELECT oi.order_id,
       oi.product_id,
       o.customer_id,
       TO_CHAR(o.order_date, 'YYYYMMDD')::INTEGER                       AS date_key,
       oi.quantity,
       ROUND(oi.quantity * oi.unit_price * (1 - oi.discount), 2)       AS revenue,
       ROUND(oi.quantity * p.unit_cost, 2)                             AS cost
FROM   order_items oi
JOIN   orders   o ON o.order_id = oi.order_id
JOIN   products p ON p.product_id = oi.product_id
WHERE  o.status IN ('delivered', 'shipped')
ORDER  BY oi.order_id, oi.product_id;

-- -----------------------------------------------------------------------------
-- 7.3 Build the mart (not auto-checked)
-- -----------------------------------------------------------------------------
DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;

CREATE TABLE mart.dim_date (
    date_key         INTEGER      PRIMARY KEY,
    full_date        DATE         NOT NULL UNIQUE,
    year             SMALLINT     NOT NULL,
    quarter          SMALLINT     NOT NULL,
    month            SMALLINT     NOT NULL,
    month_name       VARCHAR(9)   NOT NULL,
    iso_day_of_week  SMALLINT     NOT NULL,
    is_weekend       BOOLEAN      NOT NULL
);

-- Type 2 slowly changing dimension: a change of city closes the current row and opens a new one,
-- so old sales stay attributed to the city the customer lived in at the time.
CREATE TABLE mart.dim_customer (
    customer_key  INTEGER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,   -- surrogate key
    customer_id   INTEGER       NOT NULL,                                   -- natural (business) key
    full_name     VARCHAR(101)  NOT NULL,
    city          VARCHAR(50)   NOT NULL,
    country       VARCHAR(50)   NOT NULL,
    valid_from    DATE          NOT NULL,
    valid_to      DATE          NOT NULL DEFAULT DATE '9999-12-31',
    is_current    BOOLEAN       NOT NULL DEFAULT TRUE
);
CREATE UNIQUE INDEX dim_customer_one_current ON mart.dim_customer (customer_id) WHERE is_current;

-- The category hierarchy is flattened into the product dimension (a star, not a snowflake).
CREATE TABLE mart.dim_product (
    product_key   INTEGER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id    INTEGER       NOT NULL UNIQUE,
    product_name  VARCHAR(100)  NOT NULL,
    category      VARCHAR(50)   NOT NULL,
    top_category  VARCHAR(50)   NOT NULL
);

CREATE TABLE mart.fact_sales (
    order_id      INTEGER        NOT NULL,                  -- degenerate dimension
    product_key   INTEGER        NOT NULL REFERENCES mart.dim_product,
    customer_key  INTEGER        NOT NULL REFERENCES mart.dim_customer,
    date_key      INTEGER        NOT NULL REFERENCES mart.dim_date,
    quantity      INTEGER        NOT NULL,
    revenue       NUMERIC(12,2)  NOT NULL,
    cost          NUMERIC(12,2)  NOT NULL,
    PRIMARY KEY (order_id, product_key)
);
CREATE INDEX ON mart.fact_sales (date_key);
CREATE INDEX ON mart.fact_sales (customer_key);

INSERT INTO mart.dim_date
SELECT TO_CHAR(d, 'YYYYMMDD')::INTEGER, d::DATE, EXTRACT(YEAR FROM d), EXTRACT(QUARTER FROM d),
       EXTRACT(MONTH FROM d), TO_CHAR(d, 'FMMonth'), EXTRACT(ISODOW FROM d), EXTRACT(ISODOW FROM d) IN (6, 7)
FROM   generate_series(DATE '2023-01-01', DATE '2024-12-31', INTERVAL '1 day') AS g (d);

-- Unknown city becomes an explicit 'Unknown' member: dimensions should not contain NULL attributes,
-- otherwise GROUP BY city silently creates an unlabelled bucket.
INSERT INTO mart.dim_customer (customer_id, full_name, city, country, valid_from)
SELECT customer_id, first_name || ' ' || last_name, COALESCE(city, 'Unknown'), country, signup_date
FROM   customers;

INSERT INTO mart.dim_product (product_id, product_name, category, top_category)
SELECT p.product_id,
       p.name,
       COALESCE(c.name, 'Uncategorised'),
       COALESCE(parent.name, c.name, 'Uncategorised')
FROM   products p
LEFT   JOIN categories c      ON c.category_id = p.category_id
LEFT   JOIN categories parent ON parent.category_id = c.parent_category_id;

-- Facts look up surrogate keys. For a type 2 dimension, pick the version valid on the order date.
INSERT INTO mart.fact_sales
SELECT oi.order_id,
       dp.product_key,
       dc.customer_key,
       TO_CHAR(o.order_date, 'YYYYMMDD')::INTEGER,
       oi.quantity,
       ROUND(oi.quantity * oi.unit_price * (1 - oi.discount), 2),
       ROUND(oi.quantity * p.unit_cost, 2)
FROM   order_items oi
JOIN   orders   o  ON o.order_id = oi.order_id
JOIN   products p  ON p.product_id = oi.product_id
JOIN   mart.dim_product  dp ON dp.product_id = oi.product_id
JOIN   mart.dim_customer dc ON dc.customer_id = o.customer_id
                           AND o.order_date::DATE >= dc.valid_from
                           AND o.order_date::DATE <  dc.valid_to
WHERE  o.status IN ('delivered', 'shipped');

-- -----------------------------------------------------------------------------
-- 7.4 Query the star (acceptance: these must match Weeks 02 and 04)
-- -----------------------------------------------------------------------------
-- Total revenue 18738.25 from 43 fact rows.
SELECT COUNT(*) AS fact_rows, SUM(revenue) AS total_revenue FROM mart.fact_sales;

-- Revenue by year and top-level category. Electronics: 12045.70 (2023) and 4817.10 (2024),
-- the same numbers as Week 04 Exercise 6.1. Every star query has this shape: facts joined to the
-- dimensions you slice by, grouped by dimension attributes.
SELECT d.year, p.top_category, SUM(f.revenue) AS revenue, SUM(f.revenue - f.cost) AS margin
FROM   mart.fact_sales f
JOIN   mart.dim_date    d ON d.date_key = f.date_key
JOIN   mart.dim_product p ON p.product_key = f.product_key
GROUP  BY d.year, p.top_category
ORDER  BY d.year, revenue DESC;

-- -----------------------------------------------------------------------------
-- 7.5 A type 2 change: customer 1 moves to Hyderabad on 2025-01-01
-- -----------------------------------------------------------------------------
-- Close the current version and open a new one in the same transaction (the partial unique index
-- allows only one current row per customer, so the UPDATE must come first).
UPDATE mart.dim_customer
SET    valid_to = DATE '2025-01-01', is_current = FALSE
WHERE  customer_id = 1 AND is_current;

INSERT INTO mart.dim_customer (customer_id, full_name, city, country, valid_from)
SELECT customer_id, first_name || ' ' || last_name, 'Hyderabad', country, DATE '2025-01-01'
FROM   customers WHERE customer_id = 1;

-- All 8 existing facts still point at the Mumbai version: those sales happened while the customer
-- lived there. A sale in 2025 would join to the Hyderabad version via the valid_from / valid_to lookup
-- used in the fact load above.
SELECT dc.customer_key, dc.city, dc.valid_from, dc.valid_to, dc.is_current,
       COUNT(f.order_id) AS fact_rows
FROM   mart.dim_customer dc
LEFT   JOIN mart.fact_sales f ON f.customer_key = dc.customer_key
WHERE  dc.customer_id = 1
GROUP  BY dc.customer_key, dc.city, dc.valid_from, dc.valid_to, dc.is_current
ORDER  BY dc.valid_from;

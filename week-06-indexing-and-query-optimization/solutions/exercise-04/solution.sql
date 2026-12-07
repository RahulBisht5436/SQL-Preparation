-- Week 06 - Exercise 4 - Make the predicate SARGable
-- 4.1-4.5 are auto-checked on ShopSphere (public). The checker compares results, which a slow query
-- and a fast query share; the point of the exercise is the SHAPE of each WHERE clause, so compare
-- yours with these. Part B shows the same rewrites on perf, where the difference is measurable.
-- SARGable ("Search ARGument-able"): the indexed column stands alone on one side of the comparison,
-- so the planner can turn the predicate into an index range.

-- -----------------------------------------------------------------------------
-- Part A: auto-checked rewrites on ShopSphere
-- -----------------------------------------------------------------------------

-- 4.1 Orders placed in March 2024. 2 rows: 18 and 19.
--     Not SARGable: WHERE EXTRACT(YEAR FROM order_date) = 2024 AND EXTRACT(MONTH FROM order_date) = 3
--     SARGable: a half-open range on the bare column.
-- @check 4.1 columns=order_id,order_date
SELECT order_id, order_date
FROM   orders
WHERE  order_date >= DATE '2024-03-01'
  AND  order_date <  DATE '2024-04-01'
ORDER  BY order_id;

-- 4.2 Orders placed in December 2024. 2 rows: 29 and 30.
--     The trap: order_date is a TIMESTAMP. BETWEEN '2024-12-01' AND '2024-12-31' means
--     "up to 2024-12-31 00:00:00" and silently drops order 30 (2024-12-31 23:30). The half-open range
--     is both SARGable and correct for every data type, with no '23:59:59.999' guesswork.
-- @check 4.2 columns=order_id,order_date
SELECT order_id, order_date
FROM   orders
WHERE  order_date >= DATE '2024-12-01'
  AND  order_date <  DATE '2025-01-01'
ORDER  BY order_id;

-- 4.3 Find the customer who signs in as 'neha.gupta@gmail.com' (any capitalisation). 1 row: customer 2,
--     whose email is stored as 'Neha.Gupta@Gmail.com'.
--     LOWER(email) = ... cannot use the plain unique index on email. Index the same expression
--     (Part B), and write the predicate exactly as the index is defined. Lower-casing the input
--     belongs in the application or in a bind parameter: LOWER($1).
-- @check 4.3 columns=customer_id,email
SELECT customer_id, email
FROM   customers
WHERE  LOWER(email) = LOWER('neha.gupta@gmail.com');

-- 4.4 Orders handled by employee 9 OR placed by customer 3. 8 rows.
--     orders has an index on each column, so PostgreSQL combines them with a BitmapOr. An OR is only
--     a problem when one of its branches has no usable index: then the whole query falls back to a
--     sequential scan. Rewriting as UNION is an option for the planner, not a rule.
-- @check 4.4 columns=order_id,customer_id,employee_id
SELECT order_id, customer_id, employee_id
FROM   orders
WHERE  employee_id = 9
   OR  customer_id = 3
ORDER  BY order_id;

-- 4.5 Products whose name contains 'Pro' (case-sensitive). 3 rows: 1, 18, 20.
--     A leading wildcard ('%Pro%') cannot use a B-tree, whatever you do: a B-tree is sorted from the
--     first character. LIKE 'Pro%' could, with a text_pattern_ops index (or the "C" collation).
--     A substring search needs a trigram index (pg_trgm), shown in Part B.
-- @check 4.5 columns=product_id,name
SELECT product_id, name
FROM   products
WHERE  name LIKE '%Pro%'
ORDER  BY product_id;

-- -----------------------------------------------------------------------------
-- Part B: the same rewrites at scale, on perf (not auto-checked)
-- Each section shows the non-SARGable form, then the fix. The indexes are created IF NOT EXISTS; drop
-- them at the end (last section) so that later exercises start from a known state.
-- -----------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS orders_date_idx ON perf.orders (order_date);

-- B1 A function on the column: the index on order_date cannot be used. Parallel Seq Scan.
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM perf.orders WHERE order_date::date = DATE '2024-06-15';

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM perf.orders
WHERE  EXTRACT(YEAR FROM order_date) = 2024 AND EXTRACT(MONTH FROM order_date) = 6;

-- The fix: a range on the bare column. Index Only Scan.
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM perf.orders
WHERE  order_date >= DATE '2024-06-15' AND order_date < DATE '2024-06-16';

-- B2 A type mismatch: order_id is BIGINT, 123456.0 is NUMERIC. PostgreSQL casts the COLUMN to numeric
--    for every row (there is no bigint = numeric operator), so the primary key cannot be used.
--    This happens in practice when a driver or ORM binds a parameter with the wrong type.
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM perf.orders WHERE order_id = 123456.0;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM perf.orders WHERE order_id = 123456;

-- B3 Case-insensitive lookup (customer 4000 is stored as 'User4000@Example.com'): the unique index on
--    email is useless for LOWER(email).
EXPLAIN (ANALYZE, BUFFERS)
SELECT customer_id FROM perf.customers WHERE LOWER(email) = 'user4000@example.com';

-- An expression index stores LOWER(email). It must match the query's expression exactly.
-- Making it UNIQUE also enforces "one account per email, whatever the capitalisation".
CREATE UNIQUE INDEX IF NOT EXISTS customers_email_lower_idx ON perf.customers (LOWER(email));
EXPLAIN (ANALYZE, BUFFERS)
SELECT customer_id FROM perf.customers WHERE LOWER(email) = 'user4000@example.com';

-- B4 Substring search: '%...%' cannot use a B-tree. A trigram GIN index (pg_trgm) indexes every
--    3-character piece of the text and can serve LIKE, ILIKE and regular expressions.
--    pg_trgm is a trusted extension, so the learner can install it. Because it lives in the
--    extensions schema, the operator class is schema-qualified.
EXPLAIN (ANALYZE, BUFFERS)
SELECT customer_id, email FROM perf.customers WHERE email LIKE '%4000%';

CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pg_trgm SCHEMA extensions;
CREATE INDEX IF NOT EXISTS customers_email_trgm_idx
    ON perf.customers USING gin (email extensions.gin_trgm_ops);
EXPLAIN (ANALYZE, BUFFERS)
SELECT customer_id, email FROM perf.customers WHERE email LIKE '%4000%';

-- B5 OR across two columns. Both branches indexed: BitmapOr of two Bitmap Index Scans.
CREATE INDEX IF NOT EXISTS orders_customer_idx ON perf.orders (customer_id);
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM perf.orders
WHERE  customer_id = 4242 OR order_date >= TIMESTAMP '2024-12-31 23:00';

-- Without an index for one branch, every row must be checked anyway: Parallel Seq Scan.
-- (Exercise 3's BRIN index on order_date would also serve the date branch, so drop both here.)
BEGIN;
DROP INDEX IF EXISTS perf.orders_date_idx, perf.orders_date_brin;
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM perf.orders
WHERE  customer_id = 4242 OR order_date >= TIMESTAMP '2024-12-31 23:00';
ROLLBACK;

-- Clean up Part B's indexes (Exercise 3's indexes are left alone).
DROP INDEX IF EXISTS perf.orders_date_idx, perf.orders_customer_idx,
                     perf.customers_email_lower_idx, perf.customers_email_trgm_idx;

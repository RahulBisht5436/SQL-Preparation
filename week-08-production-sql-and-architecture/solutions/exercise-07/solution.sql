-- =============================================================================
-- Week 08 - Exercise 7: Capstone, a production-shaped marketplace database
-- Part A runs on ShopSphere (auto-checked). Part B is the capstone: capstone.sql builds schema
-- "market", checks.sql proves its guarantees, and this file holds the load test and the evidence.
-- The design decisions and their trade-offs are recorded in adr.md.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 7.1 The executive revenue summary: revenue by top-level category and year, with subtotals
-- Categories form a tree, so each product is rolled up to its root category with a recursive CTE.
-- LEFT JOINs keep the product with no category (Smart Watch Fit) instead of silently dropping its
-- revenue; ROLLUP adds a subtotal per category and a grand total.
-- Expected: 12 rows; grand total 18738.25, which matches the sum of all delivered and shipped lines.
-- -----------------------------------------------------------------------------
-- @check 7.1 columns=category,year,revenue
WITH RECURSIVE category_root AS (
    SELECT category_id, category_id AS root_id
    FROM   categories
    WHERE  parent_category_id IS NULL
    UNION ALL
    SELECT c.category_id, r.root_id
    FROM   categories c
    JOIN   category_root r ON c.parent_category_id = r.category_id
),
sales AS (
    SELECT COALESCE(top.name, 'Uncategorised')              AS category,
           extract(year FROM o.order_date)::integer         AS year,
           oi.quantity * oi.unit_price * (1 - oi.discount)  AS revenue
    FROM   orders o
    JOIN   order_items oi        ON oi.order_id = o.order_id
    JOIN   products p            ON p.product_id = oi.product_id
    LEFT   JOIN category_root cr ON cr.category_id = p.category_id
    LEFT   JOIN categories top   ON top.category_id = cr.root_id
    WHERE  o.status IN ('delivered', 'shipped')
)
SELECT CASE WHEN GROUPING(category) = 1 THEN 'All categories' ELSE category END AS category,
       year,
       round(SUM(revenue), 2) AS revenue
FROM   sales
GROUP  BY ROLLUP (category, year)
ORDER  BY GROUPING(category), category, GROUPING(year), year;
-- A NULL year is a category subtotal; the 'All categories' row is the grand total. GROUPING()
-- distinguishes a subtotal from a real NULL in the data (Week 05).


-- =============================================================================
-- Part B: the capstone
-- 7.2 is capstone.sql plus checks.sql; 7.6 is adr.md. This file covers 7.3 to 7.5.
-- Step 1 (terminal): build it. About 17 s: 300,000 orders in 39 monthly partitions.
--   Get-Content week-08-production-sql-and-architecture/solutions/exercise-07/capstone.sql -Raw | docker exec -i sql-practice-db psql -v ON_ERROR_STOP=1 -U learner -d sql_practice
-- Step 2 (terminal): prove its guarantees. Nine "ok" lines, then ROLLBACK.
--   Get-Content week-08-production-sql-and-architecture/solutions/exercise-07/checks.sql -Raw | docker exec -i sql-practice-db psql -v ON_ERROR_STOP=1 -U learner -d sql_practice
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 7.3 Load test: concurrent, retried orders on one listing with limited stock
-- -----------------------------------------------------------------------------
UPDATE market.listings SET stock = 500 WHERE listing_id = 1;

-- Terminal: 8 clients x 500 attempts. Keys come from 3,000 values, so many attempts are retries.
--   Get-Content week-08-production-sql-and-architecture/load/place-order.sql -Raw | docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 8 -j 2 -t 500 -f -
-- Result: 4000/4000 transactions, 0 failed, about 3,700 per second.

SELECT outcome, COUNT(*) AS requests, COUNT(order_id) AS with_order
FROM   market.order_requests
GROUP  BY outcome
ORDER  BY outcome;
-- created      |  500 | 500
-- out_of_stock | 1721 |   0       (about 2,221 distinct keys; the other ~1,779 attempts were replays)

SELECT stock FROM market.listings WHERE listing_id = 1;                                    -- 0, never negative

SELECT COUNT(*) AS live_orders, COUNT(DISTINCT order_id) AS distinct_ids
FROM   market.orders
WHERE  listing_id = 1 AND status = 'placed';                                               -- 500 | 500

SELECT COUNT(*) AS created_without_order
FROM   market.order_requests r
WHERE  r.outcome = 'created'
  AND  NOT EXISTS (SELECT 1 FROM market.orders o WHERE o.order_id = r.order_id);           -- 0

-- -----------------------------------------------------------------------------
-- 7.4 Evidence: the plans behind the main access paths, as the roles that run them
-- -----------------------------------------------------------------------------
BEGIN;
SET LOCAL ROLE shop_app;
SELECT set_config('app.seller_id', '2', true);

-- Seller dashboard: one month of one seller's orders.
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT date_trunc('day', created_at) AS day, COUNT(*) AS orders, SUM(amount) AS revenue
FROM   market.orders
WHERE  created_at >= '2024-03-01 00:00+00' AND created_at < '2024-04-01 00:00+00'
  AND  status IN ('placed', 'delivered')
GROUP  BY 1
ORDER  BY 1;
-- Index Only Scan on orders_2024_03 only (38 partitions pruned). The RLS predicate is part of the
-- Index Cond: seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer.
-- 14 buffers, about 0.9 ms, Heap Fetches: 0.

-- Customer order history: no condition on the partition key.
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT order_id, listing_id, amount, status, created_at
FROM   market.orders
WHERE  customer_id = 1234
ORDER  BY created_at DESC
LIMIT  20;
-- Append over all 39 partitions (27 of them empty future months in this lab), about 140 buffers,
-- planning 15 ms on a cold session. The RLS predicate is only a Filter here: the index does not lead
-- with seller_id. Fixes, in order of preference: bound the query in time (the UI shows recent orders),
-- and index (seller_id, customer_id, created_at DESC) so the tenant predicate is an index condition.
COMMIT;

-- Analyst: quarterly revenue per seller from the star schema.
SET ROLE shop_analyst;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT d.month, s.name, SUM(f.revenue) AS revenue
FROM   market.fact_daily_sales f
JOIN   market.dim_date d   USING (date_key)
JOIN   market.dim_seller s USING (seller_id)
WHERE  d.year = 2024 AND d.quarter = 1
GROUP  BY 1, 2
ORDER  BY 1, 3 DESC;
-- Seq Scan of the whole fact table (136,510 rows, about 26 ms): the filter is on dim_date, so the
-- planner cannot turn it into a date_key range. Fine at this size. At scale, add the range on the fact
-- key as well (f.date_key >= '2024-01-01' AND f.date_key < '2024-04-01'), partition the fact by date,
-- or use a columnar store for analytics.
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 7.5 Operations: the scheduled jobs this design needs
-- -----------------------------------------------------------------------------
SELECT market.ensure_partitions(date '2024-01-01');                -- daily; returns 0 when nothing is missing
REFRESH MATERIALIZED VIEW CONCURRENTLY market.fact_daily_sales;    -- e.g. every 15 minutes; readers never block

-- Retention (when the policy says 24 months): detach, archive, then drop the oldest partition.
--   ALTER TABLE market.orders DETACH PARTITION market.orders_2024_01 CONCURRENTLY;
--   (archive it: pg_dump -t market.orders_2024_01, then) DROP TABLE market.orders_2024_01;

-- Monitoring (Exercise 6): partitions ahead, idempotency table growth, matview freshness.
SELECT MAX(c.relname) AS newest_partition
FROM   pg_inherits i
JOIN   pg_class c ON c.oid = i.inhrelid
WHERE  i.inhparent = 'market.orders'::regclass;

-- Idempotency keys only need to live as long as clients retry (Stripe keeps them 24 hours).
-- A daily job keeps the table small:
--   DELETE FROM market.order_requests WHERE created_at < now() - interval '7 days';

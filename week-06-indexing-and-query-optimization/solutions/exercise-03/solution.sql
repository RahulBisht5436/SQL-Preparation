-- Week 06 - Exercise 3 - Index design for a workload
-- Not auto-checked. Run as the learner on the perf schema, one section at a time, comparing the plan,
-- the buffers and the time BEFORE and AFTER each CREATE INDEX. Indexes are created IF NOT EXISTS, so the
-- file is re-runnable; the last section lists what you built and what it costs.
-- Building an index on 1M rows takes about a second. On a live table use CREATE INDEX CONCURRENTLY.

-- -----------------------------------------------------------------------------
-- Q1: a customer's 20 most recent orders (the "My orders" page). Runs on every page view.
-- -----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status
FROM   perf.orders
WHERE  customer_id = 4242
ORDER  BY order_date DESC
LIMIT  20;
-- Before: Parallel Seq Scan of ~8,300 pages for 30 rows, then a Sort.

-- The tempting index, on the filter column only. Fine for customer 4242 (30 orders), terrible for
-- customer 1 (21,581 orders): it fetches every one of them from ~7,700 heap pages and sorts them
-- to keep 20. Try both customers with it, then drop it.
CREATE INDEX IF NOT EXISTS orders_customer_only_idx ON perf.orders (customer_id);
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status FROM perf.orders WHERE customer_id = 1 ORDER BY order_date DESC LIMIT 20;
DROP INDEX perf.orders_customer_only_idx;

-- The right index: equality column first, then the ORDER BY column in the same direction. The index
-- returns customer 1's rows already sorted newest first, so the scan stops after 20 entries:
-- ~11 buffers and well under 1 ms for any customer.
CREATE INDEX IF NOT EXISTS orders_customer_date_idx ON perf.orders (customer_id, order_date DESC);
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status FROM perf.orders WHERE customer_id = 1 ORDER BY order_date DESC LIMIT 20;

-- The wrong column order, (order_date, customer_id): the planner ignores it for Q1, because customer_id
-- is not a leading column. (Try it: create it, EXPLAIN Q1, drop it.)

-- -----------------------------------------------------------------------------
-- Q2: the fulfilment queue, the 50 oldest pending orders. 0.5% of rows are pending.
-- -----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date
FROM   perf.orders
WHERE  status = 'pending'
ORDER  BY order_date
LIMIT  50;

-- A partial index contains only the pending rows: ~128 kB instead of ~7 MB for an index on all
-- statuses, already in order_date order, and untouched by writes to delivered orders.
-- The query's WHERE must imply the index's WHERE for the planner to use it.
CREATE INDEX IF NOT EXISTS orders_pending_date_idx ON perf.orders (order_date) WHERE status = 'pending';
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date FROM perf.orders WHERE status = 'pending' ORDER BY order_date LIMIT 50;

-- -----------------------------------------------------------------------------
-- Q3: orders per day for a date range (a reporting query over recent history)
-- -----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_date::date AS day, COUNT(*)
FROM   perf.orders
WHERE  order_date >= '2024-12-01' AND order_date < '2024-12-08'
GROUP  BY day
ORDER  BY day;

-- orders is append-only and was inserted in date order (pg_stats.correlation = 1 for order_date),
-- so a BRIN index works: it stores only the min and max date of each 128-page block range.
-- About 24 kB versus about 21 MB for a B-tree. It reads a few lossy block ranges and rechecks rows,
-- so it is slower than a B-tree for small ranges but tiny and almost free to maintain.
CREATE INDEX IF NOT EXISTS orders_date_brin ON perf.orders USING brin (order_date);
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_date::date AS day, COUNT(*)
FROM   perf.orders
WHERE  order_date >= '2024-12-01' AND order_date < '2024-12-08'
GROUP  BY day
ORDER  BY day;

SELECT attname, correlation
FROM   pg_stats
WHERE  schemaname = 'perf' AND tablename = 'orders' AND attname IN ('order_date', 'customer_id');

-- -----------------------------------------------------------------------------
-- Q4: status breakdown for one customer (an account dashboard). Make it an index-only scan.
-- -----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT status, COUNT(*) FROM perf.orders WHERE customer_id = 1 GROUP BY status;
-- With orders_customer_date_idx alone: a Bitmap Heap Scan that visits ~7,800 heap pages to read the
-- status of 21,581 rows (~12 ms).

-- INCLUDE adds status to the index leaf pages without making it part of the key, so the query can be
-- answered from the index alone. Rather than keeping two indexes that both start with customer_id,
-- replace Q1's index with the covering version: it serves Q1 and Q4.
CREATE INDEX IF NOT EXISTS orders_customer_date_cov_idx
    ON perf.orders (customer_id, order_date DESC) INCLUDE (status);
DROP INDEX IF EXISTS perf.orders_customer_date_idx;
-- Index-only scans need the visibility map to say "every row on this page is visible to everyone".
-- VACUUM sets it; autovacuum does this eventually, on its own schedule.
VACUUM perf.orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT status, COUNT(*) FROM perf.orders WHERE customer_id = 1 GROUP BY status;
-- Look for "Index Only Scan" and "Heap Fetches" at or near 0: ~130 index pages instead of ~7,800
-- heap pages (~4 ms).

-- -----------------------------------------------------------------------------
-- Q5: the missing foreign-key index. "Which orders contain product 777?" and deleting a product.
-- -----------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM perf.order_items WHERE product_id = 777;
-- Before: Parallel Seq Scan of 2,000,000 rows (~16,000 pages, ~100 ms).

CREATE INDEX IF NOT EXISTS order_items_product_idx ON perf.order_items (product_id);
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM perf.order_items WHERE product_id = 777;

-- -----------------------------------------------------------------------------
-- What you built, and what it costs
-- -----------------------------------------------------------------------------
SELECT i.indexrelid::regclass                         AS index_name,
       i.indrelid::regclass                           AS table_name,
       pg_size_pretty(pg_relation_size(i.indexrelid)) AS size,
       s.idx_scan                                     AS times_used
FROM   pg_index i
JOIN   pg_stat_user_indexes s ON s.indexrelid = i.indexrelid
WHERE  i.indrelid::regclass::text LIKE 'perf.%'
ORDER  BY pg_relation_size(i.indexrelid) DESC;

-- times_used can lag by a second or so: statistics counters are flushed in the background.

-- The write cost: every INSERT maintains every index on the table. Insert 100,000 orders in a
-- transaction that is rolled back, with and without this exercise's indexes. Read two lines:
--   "Insert on orders (actual time=...)" is the row and index writing: about 190 ms with only the
--     primary key, about 440 ms with the three extra indexes (and twice the buffers touched).
--   "Trigger for constraint orders_customer_id_fkey: time=... calls=100000" is the foreign-key check,
--     one primary-key lookup in customers per row: about 1.5 s either way. Bulk loads often pay
--     more for constraint checks than for index maintenance.
BEGIN;
DROP INDEX perf.orders_customer_date_cov_idx, perf.orders_pending_date_idx, perf.orders_date_brin;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
INSERT INTO perf.orders (order_id, customer_id, order_date, status, channel)
SELECT 2000000 + i, 1 + i % 100000, TIMESTAMP '2025-01-01' + i * INTERVAL '1 minute', 'pending', 'web'
FROM   generate_series(1, 100000) AS i;
ROLLBACK;

BEGIN;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
INSERT INTO perf.orders (order_id, customer_id, order_date, status, channel)
SELECT 2000000 + i, 1 + i % 100000, TIMESTAMP '2025-01-01' + i * INTERVAL '1 minute', 'pending', 'web'
FROM   generate_series(1, 100000) AS i;
ROLLBACK;

-- Week 06 - Exercise 2 - Read plans
-- Not auto-checked: plans are read, not graded. Run on a freshly built perf schema (.\lab.ps1 bigdata)
-- BEFORE Exercise 3, which adds indexes that change these plans. Timings vary by machine; the plan
-- shapes, row counts and buffer counts should be close to the ones in the explanation.
-- BUFFERS: "shared hit" = 8 kB pages found in PostgreSQL's cache, "read" = pages fetched from the OS.
-- Run each statement twice: the second run is usually all hits.

-- 2.1 Primary-key lookup: Index Scan using orders_pkey, 1 row, a handful of buffers.
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM perf.orders WHERE order_id = 123456;

-- 2.2 A filter on an unindexed column: (Parallel) Seq Scan of all ~8,300 pages for 6 rows.
--     Compare the estimated rows (21) with the actual rows (6).
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM perf.orders WHERE customer_id = 50000;

-- 2.3 A range on the primary key: Index Scan with a two-sided Index Cond, 101 rows.
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM perf.orders WHERE order_id BETWEEN 1000 AND 1100;

-- 2.4 ORDER BY ... LIMIT without a matching index: every row is read, but the Sort node only keeps
--     the best 10 ("top-N heapsort"), so it needs almost no memory.
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM perf.orders ORDER BY order_date DESC LIMIT 10;

-- 2.5 Join and aggregate: Parallel Hash Join (customers is hashed, orders streams past it), then a
--     partial aggregate per worker, merged by Finalize.
EXPLAIN (ANALYZE, BUFFERS)
SELECT c.city, COUNT(*) AS orders
FROM   perf.orders o
JOIN   perf.customers c ON c.customer_id = o.customer_id
GROUP  BY c.city;

-- 2.6 The small table: public.orders has 30 rows (1 page) and an index on customer_id.
--     After a reset the table has never been analysed (reltuples = -1: autovacuum ignores tables
--     with fewer than 50 changed rows), so the planner assumes a default size and uses the index.
--     Once it knows the table is one page, a Seq Scan is cheaper: one page read instead of an index
--     page plus the same table page. Note that ANALYZE's page and row counts survive a ROLLBACK.
SELECT relpages, reltuples FROM pg_class WHERE oid = 'public.orders'::regclass;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE customer_id = 1;
ANALYZE orders;
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders WHERE customer_id = 1;

-- 2.7 Estimates without running: EXPLAIN alone plans the query but does not execute it, so it is safe
--     for an UPDATE or DELETE. EXPLAIN ANALYZE *runs* the statement: wrap writes in BEGIN ... ROLLBACK.
EXPLAIN
SELECT * FROM perf.orders WHERE status = 'pending';

BEGIN;
EXPLAIN (ANALYZE, BUFFERS)
UPDATE perf.orders SET channel = 'web' WHERE order_id = 1;
ROLLBACK;

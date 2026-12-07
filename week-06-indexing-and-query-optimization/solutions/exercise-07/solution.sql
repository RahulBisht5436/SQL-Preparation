-- Week 06 - Exercise 7 - Mini-capstone: tune ShopSphere's slow pages
-- 7.1 and 7.2 are auto-checked on ShopSphere (public). 7.3-7.5 run on perf and are not auto-checked;
-- they assume Exercise 3's indexes exist (run that solution first, or create them as shown below).
-- 7.5 uses REINDEX CONCURRENTLY, so run the perf part with psql, not with the lab's Run button.
-- The pg_stat_statements part is in the explanation: the extension needs a superuser and a server
-- restart (shared_preload_libraries), which the lab deliberately does not give the learner.

-- -----------------------------------------------------------------------------
-- 7.1 The order-history page, without N+1
-- -----------------------------------------------------------------------------
-- The application ran one query for customer 1's orders and then, in a loop, one query per order for
-- its lines: 1 + N round trips. One query returns the page. 4 rows; order 25 is worth 1804.05.
-- Revenue follows the course definition: quantity * unit_price * (1 - discount), rounded to cents.
-- The LEFT JOIN keeps an order that has no lines yet (it shows 0 items, 0.00).
-- @check 7.1 columns=order_id,order_date,status,line_count,item_count,order_value order=order_id
SELECT o.order_id,
       o.order_date,
       o.status,
       COUNT(oi.product_id)                                                   AS line_count,
       COALESCE(SUM(oi.quantity), 0)                                          AS item_count,
       ROUND(COALESCE(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 0), 2) AS order_value
FROM   orders o
LEFT   JOIN order_items oi ON oi.order_id = o.order_id
WHERE  o.customer_id = 1
GROUP  BY o.order_id
ORDER  BY o.order_date DESC, o.order_id DESC;

-- -----------------------------------------------------------------------------
-- 7.2 The admin customer list, without N+1
-- -----------------------------------------------------------------------------
-- One row per customer with order_count and last_order_date, in one query instead of one COUNT per
-- customer. 20 rows; customers 18, 19 and 20 have 0 orders and no last order date.
-- COUNT(o.order_id), not COUNT(*): with a LEFT JOIN, COUNT(*) counts the NULL row as 1.
-- @check 7.2 columns=customer_id,order_count,last_order_date order=customer_id
SELECT c.customer_id,
       c.first_name,
       c.last_name,
       COUNT(o.order_id)  AS order_count,
       MAX(o.order_date)  AS last_order_date
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
GROUP  BY c.customer_id
ORDER  BY c.customer_id;

-- -----------------------------------------------------------------------------
-- 7.3 The same page at scale (perf, not auto-checked)
-- -----------------------------------------------------------------------------
-- Exercise 3's covering index serves "this customer's orders, newest first".
CREATE INDEX IF NOT EXISTS orders_customer_date_cov_idx
    ON perf.orders (customer_id, order_date DESC) INCLUDE (status);

-- A page of 20, not the whole history: paginate first (Exercise 5), then fetch the lines of just
-- those 20 orders. The CTE reads ~20 index entries; the join probes order_items' primary key 20 times.
-- (The plan shows an Incremental Sort for the order_id tie-breaker, which the index does not contain:
-- cheap here; an index on (customer_id, order_date DESC, order_id DESC) would remove it.)
EXPLAIN (ANALYZE, BUFFERS)
WITH page AS (
    SELECT order_id, order_date, status
    FROM   perf.orders
    WHERE  customer_id = 1
    ORDER  BY order_date DESC, order_id DESC
    LIMIT  20
)
SELECT p.order_id, p.order_date, p.status,
       COUNT(*)                         AS line_count,
       SUM(oi.quantity)                 AS item_count,
       SUM(oi.quantity * oi.unit_price) AS order_value
FROM   page p
JOIN   perf.order_items oi ON oi.order_id = p.order_id
GROUP  BY p.order_id, p.order_date, p.status
ORDER  BY p.order_date DESC, p.order_id DESC;

-- The anti-pattern for comparison: aggregate the customer's whole history, then keep 20. It reads
-- all 21,581 orders and their ~43,000 lines to show 20 rows.
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.order_id, o.order_date, o.status,
       COUNT(*)                         AS line_count,
       SUM(oi.quantity)                 AS item_count,
       SUM(oi.quantity * oi.unit_price) AS order_value
FROM   perf.orders o
JOIN   perf.order_items oi ON oi.order_id = o.order_id
WHERE  o.customer_id = 1
GROUP  BY o.order_id
ORDER  BY o.order_date DESC, o.order_id DESC
LIMIT  20;

-- -----------------------------------------------------------------------------
-- 7.4 Index review: unused and redundant indexes (perf, not auto-checked)
-- -----------------------------------------------------------------------------
-- A redundant index, the kind that accumulates when every developer adds "an index on customer_id":
-- it is a prefix of orders_customer_date_cov_idx, so anything it can do, the wider index can do.
CREATE INDEX IF NOT EXISTS orders_customer_id_dup_idx ON perf.orders (customer_id);

-- Redundant: another index on the same table whose leading key columns start with all of this
-- index's key columns (and neither is unique or partial or an expression index, which have other jobs).
SELECT a.indexrelid::regclass                         AS redundant_index,
       b.indexrelid::regclass                         AS covered_by,
       pg_size_pretty(pg_relation_size(a.indexrelid)) AS wasted_space
FROM   pg_index a
JOIN   pg_index b
       ON  b.indrelid = a.indrelid
       AND b.indexrelid <> a.indexrelid
       AND b.indnkeyatts >= a.indnkeyatts
       AND (b.indkey::int2[])[0:a.indnkeyatts - 1] = (a.indkey::int2[])[0:a.indnkeyatts - 1]
WHERE  a.indrelid::regclass::text LIKE 'perf.%'
  AND  NOT a.indisunique
  AND  a.indpred IS NULL AND b.indpred IS NULL
  AND  a.indexprs IS NULL AND b.indexprs IS NULL
  AND  (b.indnkeyatts > a.indnkeyatts OR a.indexrelid > b.indexrelid);

-- Unused: never scanned since statistics were last reset. Never drop on this alone: the counters are
-- per server (check every replica), reset by pg_stat_reset(), and a monthly report may not have run
-- yet. Unique and primary-key indexes enforce rules, so they stay even with 0 scans.
SELECT s.relname                                       AS table_name,
       s.indexrelname                                  AS index_name,
       s.idx_scan                                      AS scans,
       pg_size_pretty(pg_relation_size(s.indexrelid))  AS size,
       i.indisunique                                   AS enforces_uniqueness
FROM   pg_stat_user_indexes s
JOIN   pg_index i ON i.indexrelid = s.indexrelid
WHERE  s.schemaname = 'perf'
ORDER  BY s.idx_scan, pg_relation_size(s.indexrelid) DESC;

-- When did these counters start? (NULL means "since the database was created".)
SELECT stats_reset FROM pg_stat_database WHERE datname = current_database();

-- Act on the finding. On a live table: DROP INDEX CONCURRENTLY (outside a transaction).
DROP INDEX IF EXISTS perf.orders_customer_id_dup_idx;

-- -----------------------------------------------------------------------------
-- 7.5 What it costs to keep the indexes (perf, not auto-checked)
-- -----------------------------------------------------------------------------
-- Total index size against table size. Indexes larger than the table they serve deserve a review.
SELECT c.relname                                       AS table_name,
       pg_size_pretty(pg_relation_size(c.oid))         AS table_size,
       pg_size_pretty(pg_indexes_size(c.oid))          AS index_size,
       (SELECT COUNT(*) FROM pg_index i WHERE i.indrelid = c.oid) AS indexes
FROM   pg_class c
JOIN   pg_namespace n ON n.oid = c.relnamespace
WHERE  n.nspname = 'perf' AND c.relkind = 'r'
ORDER  BY pg_relation_size(c.oid) DESC;

-- Index bloat: if you ran the rolled-back inserts in Exercises 3 and 6, every index on orders kept
-- the dead entries. ROLLBACK removes rows logically; the index pages they filled stay allocated.
-- orders_pending_date_idx grows from ~128 kB to ~12 MB that way. VACUUM makes the space reusable but
-- rarely shrinks an index; a rebuild does, without blocking writes:
SELECT pg_size_pretty(pg_relation_size('perf.orders_pending_date_idx')) AS before_rebuild;
REINDEX INDEX CONCURRENTLY perf.orders_pending_date_idx;
SELECT pg_size_pretty(pg_relation_size('perf.orders_pending_date_idx')) AS after_rebuild;
-- REINDEX ... CONCURRENTLY cannot run inside a transaction block: run this file with psql, or run
-- this statement on its own.

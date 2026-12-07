-- Week 06 - Exercise 6 - When the planner guesses wrong
-- Not auto-checked. Run as the learner on perf, section by section, and compare "rows=" in the
-- estimate (first parenthesis) with "rows=" in the actual (second parenthesis) of each plan node.
-- A misestimate of 10x or more on a node that feeds a join or a sort is worth investigating.
-- Plain EXPLAIN is used where only the estimate matters: it does not run the query.

-- -----------------------------------------------------------------------------
-- 6.1 Correlated columns: city determines country
-- -----------------------------------------------------------------------------
-- The planner assumes columns are independent and multiplies selectivities:
--   P(city = 'London') * P(country = 'UK') = 4.7% * 9.1% = 0.43%  ->  ~420 rows, but every London
-- customer is in the UK, so the truth is 4,687 rows: a 10x underestimate.
EXPLAIN ANALYZE SELECT * FROM perf.customers WHERE city = 'London' AND country = 'UK';
EXPLAIN ANALYZE SELECT * FROM perf.customers WHERE city = 'Mumbai' AND country = 'India';

-- The number of groups is overestimated the same way: distinct(city) * distinct(country) = 48 groups
-- estimated, 12 real.
EXPLAIN ANALYZE SELECT city, country, COUNT(*) FROM perf.customers GROUP BY city, country;

-- The consequence on a join: the planner sizes the join for ~420 London customers.
EXPLAIN ANALYZE
SELECT COUNT(*)
FROM   perf.customers c
JOIN   perf.orders o ON o.customer_id = c.customer_id
WHERE  c.city = 'London' AND c.country = 'UK';

-- Extended statistics teach the planner the dependency. They are only collected by ANALYZE.
CREATE STATISTICS IF NOT EXISTS perf.customers_city_country (dependencies, ndistinct)
    ON city, country FROM perf.customers;
ANALYZE perf.customers;

EXPLAIN ANALYZE SELECT * FROM perf.customers WHERE city = 'London' AND country = 'UK';
EXPLAIN ANALYZE SELECT city, country, COUNT(*) FROM perf.customers GROUP BY city, country;
EXPLAIN ANALYZE
SELECT COUNT(*)
FROM   perf.customers c
JOIN   perf.orders o ON o.customer_id = c.customer_id
WHERE  c.city = 'London' AND c.country = 'UK';

-- What was learned: a dependency degree of 1 means "city fully determines country".
SELECT statistics_name, dependencies, n_distinct
FROM   pg_stats_ext
WHERE  schemaname = 'perf' AND statistics_name = 'customers_city_country';

-- -----------------------------------------------------------------------------
-- 6.2 Skew: the most common values list
-- -----------------------------------------------------------------------------
-- customer_id is heavily skewed: customer 1 has ~21,600 orders, a typical customer has about 10.
-- ANALYZE stores the most common values with their frequencies, so the estimate depends on the value.
EXPLAIN SELECT * FROM perf.orders WHERE customer_id = 1;      -- ~21,000 rows estimated
EXPLAIN SELECT * FROM perf.orders WHERE customer_id = 50000;  -- ~20 rows estimated (actual: 6)

SELECT n_distinct,
       (most_common_vals::text::bigint[])[1:5] AS top_customers,
       most_common_freqs[1:5]                  AS their_frequency,
       array_length(most_common_vals::text::bigint[], 1) AS mcv_entries
FROM   pg_stats
WHERE  schemaname = 'perf' AND tablename = 'orders' AND attname = 'customer_id';
-- n_distinct is estimated from a sample of 30,000 rows (300 x default_statistics_target 100).
-- The real number of distinct customers is about 100,000: values outside the MCV list share the
-- leftover frequency evenly, which is why customer 50000 is estimated at ~20 instead of 6.
SELECT COUNT(DISTINCT customer_id) AS real_distinct FROM perf.orders;

-- A larger sample for one column (more MCV entries, better n_distinct), at the cost of a slower
-- ANALYZE and slightly slower planning. Try it, compare n_distinct, then reset it.
ALTER TABLE perf.orders ALTER COLUMN customer_id SET STATISTICS 1000;
ANALYZE perf.orders (customer_id);
SELECT n_distinct FROM pg_stats
WHERE  schemaname = 'perf' AND tablename = 'orders' AND attname = 'customer_id';
ALTER TABLE perf.orders ALTER COLUMN customer_id SET STATISTICS -1;
ANALYZE perf.orders (customer_id);

-- -----------------------------------------------------------------------------
-- 6.3 Stale statistics after a bulk load
-- -----------------------------------------------------------------------------
-- Statistics describe the table at the last ANALYZE. A bulk load changes the data immediately and
-- the statistics only when autovacuum gets round to it (by default after 10% of the rows change).
-- Simulated inside a transaction that is rolled back: 200,000 new pending orders with one line each.
BEGIN;
INSERT INTO perf.orders (order_id, customer_id, order_date, status, channel)
SELECT 2000000 + i, 1 + i % 100000, TIMESTAMP '2025-01-01' + i * INTERVAL '10 seconds', 'pending', 'web'
FROM   generate_series(1, 200000) AS i;
INSERT INTO perf.order_items (order_id, line_no, product_id, quantity, unit_price)
SELECT 2000000 + i, 1, 1 + i % 1000, 1, 10.00
FROM   generate_series(1, 200000) AS i;

-- The statistics still say 0.5% of orders are pending: the join is estimated at ~5,000 rows and
-- produces ~210,000. Sized for 5,000, the planner picks a Nested Loop: one index probe into
-- order_items per pending order, 205,041 probes ("loops=205041" on the inner Index Scan).
EXPLAIN ANALYZE
SELECT p.category, COUNT(*)
FROM   perf.orders o
JOIN   perf.order_items oi ON oi.order_id = o.order_id
JOIN   perf.products p     ON p.product_id = oi.product_id
WHERE  o.status = 'pending'
GROUP  BY p.category;

-- After a bulk load, run ANALYZE yourself rather than waiting for autovacuum. The estimate becomes
-- ~155,000 and the planner switches to a Parallel Hash Join over a sequential scan of order_items.
--
-- Now compare the two execution times. On the lab, where all of perf fits in memory, the stale
-- nested-loop plan is often a little FASTER (roughly 105-115 ms against 135-150 ms): 205,041 probes
-- into cached pages are cheap. That is the honest lesson: accurate statistics make the planner's
-- choice predictable, they do not make every query faster. The cost model prices each of those
-- probes as a possible random disk read (random_page_cost = 4). On a production table larger than
-- memory, or after a restart with a cold cache, they are, and the plan that was chosen for 5,000
-- rows degrades with every extra row, while the hash join's cost is bounded by two sequential scans.
ANALYZE perf.orders, perf.order_items;
EXPLAIN ANALYZE
SELECT p.category, COUNT(*)
FROM   perf.orders o
JOIN   perf.order_items oi ON oi.order_id = o.order_id
JOIN   perf.products p     ON p.product_id = oi.product_id
WHERE  o.status = 'pending'
GROUP  BY p.category;
ROLLBACK;

-- ROLLBACK undoes the rows and the pg_statistic entries, but NOT the page and row counts that ANALYZE
-- writes into pg_class (those are updated in place). Re-analyse so the planner sees the real table.
ANALYZE perf.orders, perf.order_items;
SELECT relname, reltuples::bigint FROM pg_class
WHERE  oid IN ('perf.orders'::regclass, 'perf.order_items'::regclass);

-- When were the statistics last refreshed, and how many rows changed since?
SELECT relname, n_live_tup, n_mod_since_analyze, last_analyze, last_autoanalyze
FROM   pg_stat_user_tables
WHERE  schemaname = 'perf'
ORDER  BY relname;

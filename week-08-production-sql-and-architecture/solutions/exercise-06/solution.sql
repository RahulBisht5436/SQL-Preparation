-- =============================================================================
-- Week 08 - Exercise 6: Backup, restore and observability
-- Part A runs on ShopSphere (auto-checked). Part B runs on mkt: rebuild it with setup.sql first.
-- Terminal steps (pg_dump, pg_restore, pgbench) are given as comments, in PowerShell form; for bash,
-- replace `Get-Content file -Raw | cmd` with `cmd < file`. They run inside the database container,
-- so the dump file stays in the container's /tmp and never contains anything outside schema mkt.
-- Run Part B one step at a time, in order, with the terminal steps in between. Run in one go, the SQL
-- alone would delete seller 3's orders with no backup to recover them from (setup.sql brings them back).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 6.1 A fingerprint per table, to prove a restore is identical to the source
-- Each row is turned into text, the texts are joined in primary-key order and hashed. Two copies with
-- the same count and fingerprint have the same rows (compare them with the same DateStyle/TimeZone).
-- Expected: customers 20, orders 30, payments 29, with the hashes in the exercise table.
-- -----------------------------------------------------------------------------
-- @check 6.1 columns=table_name,row_count,fingerprint order=table_name
SELECT 'customers' AS table_name, COUNT(*) AS row_count,
       md5(string_agg(t::text, '|' ORDER BY customer_id)) AS fingerprint
FROM   customers t
UNION ALL
SELECT 'orders', COUNT(*), md5(string_agg(t::text, '|' ORDER BY order_id))
FROM   orders t
UNION ALL
SELECT 'payments', COUNT(*), md5(string_agg(t::text, '|' ORDER BY payment_id))
FROM   payments t
ORDER  BY table_name;


-- =============================================================================
-- Part B: backup and restore drill on mkt
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 6.2 Fingerprint the source, then take a logical backup
-- -----------------------------------------------------------------------------
SELECT 'mkt' AS schema_name, COUNT(*) AS orders,
       md5(string_agg(o::text, '|' ORDER BY order_id)) AS fingerprint
FROM   mkt.orders o;
-- mkt | 30000 | db09bd2b28a96a25e7b4fbc0c34d0910

-- Terminal: a custom-format (-Fc: compressed, restorable selectively) dump of schema mkt only.
--   docker exec sql-practice-db pg_dump -U learner -d sql_practice -Fc -n mkt -f /tmp/mkt.dump
--   docker exec sql-practice-db pg_restore -l /tmp/mkt.dump      # table of contents, nothing restored
-- About 0.4 s and 255 kB. The listing shows schema, tables, data, constraints, indexes, foreign keys,
-- and (when present) grants, policies, functions and triggers.

-- -----------------------------------------------------------------------------
-- 6.3 Restore drill: restore next to the live schema and prove it is identical
-- pg_restore recreates schema "mkt", so move the live one out of the way first.
-- -----------------------------------------------------------------------------
ALTER SCHEMA mkt RENAME TO mkt_live;

-- Terminal:
--   docker exec sql-practice-db pg_restore -U learner -d sql_practice --exit-on-error /tmp/mkt.dump
-- About 0.45 s. Time it: this number is the restore part of your RTO.

SELECT 'restored' AS copy, COUNT(*), md5(string_agg(o::text, '|' ORDER BY order_id)) FROM mkt.orders o
UNION ALL
SELECT 'live', COUNT(*), md5(string_agg(o::text, '|' ORDER BY order_id)) FROM mkt_live.orders o;
-- both: 30000 | db09bd2b28a96a25e7b4fbc0c34d0910

-- Row-by-row comparison in both directions (a fingerprint says "different"; EXCEPT says where):
SELECT COUNT(*) AS only_in_restore FROM (SELECT * FROM mkt.orders EXCEPT SELECT * FROM mkt_live.orders) d;  -- 0
SELECT COUNT(*) AS only_in_live    FROM (SELECT * FROM mkt_live.orders EXCEPT SELECT * FROM mkt.orders) d;  -- 0

-- Put things back.
DROP SCHEMA mkt CASCADE;
ALTER SCHEMA mkt_live RENAME TO mkt;

-- -----------------------------------------------------------------------------
-- 6.4 Recovering one table after an accident, without restoring the database
-- -----------------------------------------------------------------------------
-- The accident: a cleanup script with the wrong WHERE clause.
DELETE FROM mkt.orders WHERE seller_id = 3;                         -- DELETE 10000

-- Restore only that table's data from the backup into a side schema, never over live data.
CREATE SCHEMA mkt_recovery;
CREATE TABLE mkt_recovery.orders (LIKE mkt.orders);

-- Terminal: extract the COPY block for mkt.orders and point it at the recovery table.
--   docker exec sql-practice-db sh -c "pg_restore --data-only -n mkt -t orders -f - /tmp/mkt.dump | sed 's/^COPY mkt\.orders /COPY mkt_recovery.orders /' | psql -q -U learner -d sql_practice"

SELECT COUNT(*) FROM mkt_recovery.orders;                           -- 30000, as of the backup

-- Copy back only what was lost, and only rows that are not already there (safe to run twice).
BEGIN;
INSERT INTO mkt.orders
SELECT r.*
FROM   mkt_recovery.orders r
WHERE  r.seller_id = 3
  AND  NOT EXISTS (SELECT 1 FROM mkt.orders o WHERE o.order_id = r.order_id);   -- INSERT 0 10000
SELECT COUNT(*), SUM(amount) FROM mkt.orders;                       -- 30000 | 58075000.00
COMMIT;

SELECT md5(string_agg(o::text, '|' ORDER BY order_id)) FROM mkt.orders o;   -- db09bd2b..., as before
DROP SCHEMA mkt_recovery CASCADE;
-- Any order for seller 3 created or changed after the backup is NOT recovered by this. That gap is
-- your RPO, and only WAL archiving (point-in-time recovery) closes it. See the explanation.


-- =============================================================================
-- Part C: observability
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 6.5 Find the expensive queries with pg_stat_statements
-- -----------------------------------------------------------------------------
SELECT extensions.pg_stat_statements_reset();

-- Terminal: 10 seconds of the dashboard workload, 4 clients.
--   Get-Content week-08-production-sql-and-architecture/load/dashboard.sql -Raw | docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 4 -j 2 -T 10 -f -
-- Before indexes: about 1,100 transactions per second, average latency 3.7 ms.

SELECT round(total_exec_time::numeric, 0)                                         AS total_ms,
       calls,
       round(mean_exec_time::numeric, 3)                                          AS mean_ms,
       round((shared_blks_hit + shared_blks_read)::numeric / NULLIF(calls, 0), 1) AS blocks_per_call,
       rows,
       left(regexp_replace(query, '\s+', ' ', 'g'), 80)                           AS query
FROM   extensions.pg_stat_statements
WHERE  dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER  BY total_exec_time DESC
LIMIT  5;
-- Before:  dashboard  ~20,900 ms total, 1.9 ms mean, 281 blocks per call
--          history    ~14,500 ms total, 1.3 ms mean, 281 blocks per call
--          listings      ~230 ms total, 0.02 ms mean, 1 block per call
-- Both orders queries read the whole table (281 pages) on every call: sequential scans.

-- -----------------------------------------------------------------------------
-- 6.6 Fix the top two, then measure again
-- -----------------------------------------------------------------------------
EXPLAIN (COSTS OFF)
SELECT order_id, amount, status, created_at FROM mkt.orders WHERE customer_id = 4 ORDER BY created_at DESC LIMIT 20;
--   Limit -> Sort (top-N heapsort) -> Seq Scan on orders

CREATE INDEX orders_seller_created_idx   ON mkt.orders (seller_id, created_at) INCLUDE (amount);
CREATE INDEX orders_customer_created_idx ON mkt.orders (customer_id, created_at DESC);
VACUUM ANALYZE mkt.orders;      -- fresh statistics, and a visibility map for index-only scans
-- (On a busy production table: CREATE INDEX CONCURRENTLY, outside a transaction. Week 06.)

EXPLAIN (COSTS OFF)
SELECT order_id, amount, status, created_at FROM mkt.orders WHERE customer_id = 4 ORDER BY created_at DESC LIMIT 20;
--   Limit -> Index Scan using orders_customer_created_idx: no sort, stops after 20 rows

SELECT extensions.pg_stat_statements_reset();
-- Terminal: run the same pgbench command again.
-- After: about 8,000 transactions per second (7 times more), average latency 0.5 ms.
--          dashboard  0.087 ms mean, 7 blocks per call (index-only scan)
--          history    0.023 ms mean, 5 blocks per call
--          listings   0.017 ms mean: now the cheapest query is a large share of what is left

-- -----------------------------------------------------------------------------
-- 6.7 A database health check
-- -----------------------------------------------------------------------------
-- Cache hit ratio: share of page reads served from shared_buffers. Below ~99% on an OLTP database,
-- the working set may not fit in memory (or a few big scans are evicting it).
SELECT round(100.0 * blks_hit / NULLIF(blks_hit + blks_read, 0), 2) AS cache_hit_pct,
       xact_commit, xact_rollback, deadlocks, temp_files,
       pg_size_pretty(temp_bytes) AS temp_written
FROM   pg_stat_database
WHERE  datname = current_database();

-- Largest relations, with index overhead.
SELECT c.oid::regclass                                   AS relation,
       pg_size_pretty(pg_table_size(c.oid))              AS table_size,
       pg_size_pretty(pg_indexes_size(c.oid))            AS index_size,
       pg_size_pretty(pg_total_relation_size(c.oid))     AS total_size
FROM   pg_class c
JOIN   pg_namespace n ON n.oid = c.relnamespace
WHERE  c.relkind IN ('r', 'p', 'm') AND n.nspname NOT IN ('pg_catalog', 'information_schema')
ORDER  BY pg_total_relation_size(c.oid) DESC
LIMIT  10;

-- Dead tuples and vacuum activity: a table whose dead tuples keep growing is not being vacuumed
-- often enough (or a long transaction is preventing cleanup, Week 07).
SELECT relname, n_live_tup, n_dead_tup,
       round(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 1) AS dead_pct,
       last_autovacuum, last_autoanalyze
FROM   pg_stat_user_tables
WHERE  schemaname = 'mkt'
ORDER  BY n_dead_tup DESC;

-- Indexes never used since statistics were reset: candidates for removal, after checking replicas
-- and monthly jobs. listings_seller_id_idx shows 0 scans: the table is so small a seq scan wins.
SELECT schemaname, relname, indexrelname, idx_scan,
       pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM   pg_stat_user_indexes
WHERE  schemaname = 'mkt'
ORDER  BY idx_scan, pg_relation_size(indexrelid) DESC;

-- Connections by state. Many "idle in transaction" sessions hold snapshots and locks (Week 07).
SELECT state, COUNT(*) AS connections, max(now() - xact_start) AS oldest_transaction
FROM   pg_stat_activity
WHERE  datname = current_database()
GROUP  BY state
ORDER  BY connections DESC;

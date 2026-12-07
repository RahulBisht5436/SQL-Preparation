-- =============================================================================
-- Week 08 - Exercise 5: Partitioning
-- Part A runs on ShopSphere (auto-checked). Part B runs on Week 06's perf schema (1,000,000 orders,
-- 2021 to 2024): build it with .\lab.ps1 bigdata (./lab.sh bigdata) if it is missing. Part B creates
-- perf.orders_part and perf.orders_flat and leaves perf.orders unchanged; it is re-runnable.
-- Run it in one psql session as the learner (it uses \timing and \gset). One statement fails ON
-- PURPOSE and is left in, marked "expected error".
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 5.1 Sizing a partition scheme: what would each quarter's partition hold?
-- Before partitioning, look at how the data is distributed over the partition key.
-- Expected: 8 rows, 2023-01-01 to 2024-10-01, 3 to 5 orders each; order ids increase with time.
-- -----------------------------------------------------------------------------
-- @check 5.1 columns=quarter_start,orders,first_order_id,last_order_id order=quarter_start
SELECT date_trunc('quarter', order_date)::date AS quarter_start,
       COUNT(*)                                 AS orders,
       MIN(order_id)                            AS first_order_id,
       MAX(order_id)                            AS last_order_id
FROM   orders
GROUP  BY 1
ORDER  BY 1;


-- =============================================================================
-- Part B, on perf
-- =============================================================================
DROP TABLE IF EXISTS perf.orders_part, perf.orders_flat;

-- -----------------------------------------------------------------------------
-- 5.2 A monthly range-partitioned copy of perf.orders
-- -----------------------------------------------------------------------------
-- Expected error: a primary key (or any unique constraint) must include the partition key, because
-- each partition enforces uniqueness only within itself.
CREATE TABLE perf.orders_part (
    order_id     bigint       NOT NULL,
    customer_id  bigint       NOT NULL,
    order_date   timestamp    NOT NULL,
    status       varchar(20)  NOT NULL,
    channel      varchar(10)  NOT NULL,
    PRIMARY KEY (order_id)
) PARTITION BY RANGE (order_date);
--   ERROR:  unique constraint on partitioned table must include all partitioning columns

CREATE TABLE perf.orders_part (
    order_id     bigint       NOT NULL,
    customer_id  bigint       NOT NULL,
    order_date   timestamp    NOT NULL,
    status       varchar(20)  NOT NULL,
    channel      varchar(10)  NOT NULL,
    PRIMARY KEY (order_id, order_date)
) PARTITION BY RANGE (order_date);

-- One partition per month, 2021-01 to 2024-12. Bounds are half-open: FROM is included, TO is not.
DO $$
DECLARE
    m date;
BEGIN
    FOR m IN SELECT generate_series(date '2021-01-01', date '2024-12-01', interval '1 month')::date LOOP
        EXECUTE format('CREATE TABLE perf.%I PARTITION OF perf.orders_part FOR VALUES FROM (%L) TO (%L)',
                       'orders_' || to_char(m, 'YYYY_MM'), m, (m + interval '1 month')::date);
    END LOOP;
END;
$$;
-- Rows outside every range go here instead of failing the INSERT.
CREATE TABLE perf.orders_default PARTITION OF perf.orders_part DEFAULT;

\timing on
INSERT INTO perf.orders_part SELECT * FROM perf.orders;            -- 1,000,000 rows, about 1.9 s
CREATE INDEX ON perf.orders_part (customer_id);                     -- created on every partition
\timing off

-- The unpartitioned comparison: the same rows and indexes, no foreign keys pointing at it.
CREATE TABLE perf.orders_flat AS SELECT * FROM perf.orders;
ALTER TABLE perf.orders_flat ADD PRIMARY KEY (order_id);
CREATE INDEX ON perf.orders_flat (customer_id);
ANALYZE perf.orders_part, perf.orders_flat;

SELECT COUNT(*) AS partitions FROM pg_inherits WHERE inhparent = 'perf.orders_part'::regclass;   -- 49

SELECT tableoid::regclass AS partition, COUNT(*)
FROM   perf.orders_part
WHERE  order_date >= '2024-01-01' AND order_date < '2024-04-01'
GROUP  BY 1
ORDER  BY 1;
-- perf.orders_2024_01 | 21254
-- perf.orders_2024_02 | 19889
-- perf.orders_2024_03 | 21256

-- -----------------------------------------------------------------------------
-- 5.3 Partition pruning, and where it does not help
-- -----------------------------------------------------------------------------
-- (a) A range on the partition key: only March 2024 is scanned.
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT COUNT(*) FROM perf.orders_part WHERE order_date >= '2024-03-01' AND order_date < '2024-04-01';
--   Seq Scan on orders_2024_03, Buffers: shared hit=178, 1.9 ms
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT COUNT(*) FROM perf.orders_flat WHERE order_date >= '2024-03-01' AND order_date < '2024-04-01';
--   Parallel Seq Scan on orders_flat, about 8,300 buffers, 17 ms

-- (b) A function on the partition key defeats pruning, exactly like it defeats an index (Week 06):
EXPLAIN (COSTS OFF)
SELECT COUNT(*) FROM perf.orders_part WHERE date_trunc('month', order_date) = '2024-03-01';
--   Parallel Append over all 49 partitions

-- (c) A query that does not filter on the partition key visits every partition:
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT * FROM perf.orders_part WHERE customer_id = 4242;
--   Append of 49 index scans: Buffers 129, planning 0.4 ms (2.5 to 13 ms the first time in a session,
--   while 49 partitions' metadata is loaded)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT * FROM perf.orders_flat WHERE customer_id = 4242;
--   one Bitmap Heap Scan: Buffers 33, planning 0.3 ms

-- (d) And so does a lookup by order_id alone, although order_id is part of the primary key:
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT * FROM perf.orders_part WHERE order_id = 123456;
--   48 index scans plus a scan of the default partition: Buffers 97, against 4 on orders_flat.
--   Pass the date too (WHERE order_id = ? AND order_date = ?), or keep a lookup table.

-- -----------------------------------------------------------------------------
-- 5.4 Retention: removing 2021
-- -----------------------------------------------------------------------------
\timing on
SELECT pg_current_wal_lsn() AS wal_start \gset
BEGIN;
DELETE FROM perf.orders_flat WHERE order_date < '2022-01-01';      -- 250269 rows, about 156 ms
SELECT pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), :'wal_start')) AS wal_written_by_delete;   -- 26 MB
ROLLBACK;                                                           -- keep the comparison table intact

SELECT pg_current_wal_lsn() AS wal_start \gset
DO $$
DECLARE
    p regclass;
BEGIN
    FOR p IN SELECT c.oid::regclass
             FROM   pg_inherits i
             JOIN   pg_class c ON c.oid = i.inhrelid
             WHERE  i.inhparent = 'perf.orders_part'::regclass
               AND  c.relname LIKE 'orders\_2021\_%'
    LOOP
        EXECUTE format('ALTER TABLE perf.orders_part DETACH PARTITION %s', p);
        -- (in production: archive the detached table first, e.g. pg_dump -t, then drop it)
        EXECUTE format('DROP TABLE %s', p);
    END LOOP;
END;
$$;
SELECT pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), :'wal_start')) AS wal_written_by_drop;     -- about 4.4 MB
\timing off                                                         -- the DO block: about 42 ms
-- The DELETE also leaves 250,269 dead tuples for VACUUM, and the table file does not shrink.
-- DROP gives the disk space back immediately.
SELECT COUNT(*) FROM perf.orders_part;                              -- 749731

-- -----------------------------------------------------------------------------
-- 5.5 The next month, and the default partition trap
-- -----------------------------------------------------------------------------
INSERT INTO perf.orders_part VALUES (2000001, 1, '2025-01-15 10:00', 'placed', 'web');
SELECT tableoid::regclass FROM perf.orders_part WHERE order_id = 2000001;   -- perf.orders_default

-- Expected error: creating January 2025 now would move a row out of the default partition.
-- CREATE TABLE perf.orders_2025_01 PARTITION OF perf.orders_part FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');
--   ERROR:  updated partition constraint for default partition "orders_default" would be violated by some row

-- The fix, in one transaction: detach the default, create the month, move its rows, re-attach.
-- (Attaching the default scans it to validate it; keep it empty and this is instant.)
BEGIN;
ALTER TABLE perf.orders_part DETACH PARTITION perf.orders_default;
CREATE TABLE perf.orders_2025_01 PARTITION OF perf.orders_part
    FOR VALUES FROM ('2025-01-01') TO ('2025-02-01');
INSERT INTO perf.orders_2025_01
SELECT * FROM perf.orders_default WHERE order_date >= '2025-01-01' AND order_date < '2025-02-01';
DELETE FROM perf.orders_default WHERE order_date >= '2025-01-01' AND order_date < '2025-02-01';
ALTER TABLE perf.orders_part ATTACH PARTITION perf.orders_default DEFAULT;
COMMIT;
SELECT tableoid::regclass FROM perf.orders_part WHERE order_id = 2000001;   -- perf.orders_2025_01

-- The real fix is not to need it: create partitions ahead of time (a scheduled job creating the next
-- three months, or the pg_partman extension), and alert if the default partition is ever non-empty.
SELECT COUNT(*) AS rows_in_default FROM perf.orders_default;               -- 0

-- -----------------------------------------------------------------------------
-- 5.6 Inspecting a partitioned table
-- -----------------------------------------------------------------------------
SELECT c.relname                                       AS partition,
       pg_get_expr(c.relpartbound, c.oid)              AS bounds,
       pg_size_pretty(pg_total_relation_size(c.oid))   AS size
FROM   pg_inherits i
JOIN   pg_class c ON c.oid = i.inhrelid
WHERE  i.inhparent = 'perf.orders_part'::regclass
ORDER  BY c.relname
LIMIT  5;

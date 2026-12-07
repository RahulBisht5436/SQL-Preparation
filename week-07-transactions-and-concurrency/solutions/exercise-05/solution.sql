-- =============================================================================
-- Week 07 - Exercise 5: Deadlocks and blocking
-- 5.1 runs on ShopSphere (auto-checked). 5.2-5.5 are timelines for terminal sessions on txn.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 5.1 The global lock order for each pending order: its product ids, ascending
-- Every checkout that locks product rows must lock them in this order. Then two checkouts can
-- still wait for each other, but never in a circle.
-- Expected: 26 {17,18} | 28 {10,12} | 29 {1} | 30 {15}
-- -----------------------------------------------------------------------------
-- @check 5.1 columns=order_id,lock_order order=order_id
SELECT o.order_id,
       array_agg(oi.product_id ORDER BY oi.product_id) AS lock_order
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
WHERE  o.status = 'pending'
GROUP  BY o.order_id
ORDER  BY o.order_id;

-- In the checkout itself, the same order is applied while locking:
--   SELECT product_id FROM products WHERE product_id = ANY (:cart_product_ids)
--   ORDER  BY product_id FOR UPDATE;

-- -----------------------------------------------------------------------------
-- 5.2 A deadlock in two sessions (rebuild txn first: accounts 1 and 2 hold 500.00 and 300.00)
-- -----------------------------------------------------------------------------
/* A1 */ BEGIN;
/* A2 */ UPDATE txn.accounts SET balance = balance - 50 WHERE account_id = 1;   -- A locks row 1
/* B1 */ BEGIN;
/* B2 */ UPDATE txn.accounts SET balance = balance - 20 WHERE account_id = 2;   -- B locks row 2
/* A3 */ UPDATE txn.accounts SET balance = balance + 50 WHERE account_id = 2;   -- A waits for B
/* B3 */ UPDATE txn.accounts SET balance = balance + 20 WHERE account_id = 1;   -- B waits for A: a cycle
-- About one second later (deadlock_timeout = 1s), PostgreSQL cancels one of them, here A:
--   ERROR:  deadlock detected
--   DETAIL:  Process 9565 waits for ShareLock on transaction 13478; blocked by process 9572.
--            Process 9572 waits for ShareLock on transaction 13477; blocked by process 9565.
--   HINT:  See server log for query details.
--   CONTEXT:  while updating tuple (6,4) in relation "accounts"
-- B's statement then completes.
/* A4 */ ROLLBACK;                              -- A's transaction is aborted; it must be retried
/* B4 */ COMMIT;
SELECT SUM(balance) FROM txn.accounts;          -- 2000.00: the survivor's transfer is intact
-- The server log has the full story, including both statements:
--   docker logs sql-practice-db 2>&1 | grep -A 5 "deadlock detected"          (bash)
--   docker logs sql-practice-db 2>&1 | Select-String "deadlock detected" -Context 0,5   (PowerShell)
--   ERROR:  deadlock detected
--   DETAIL:  Process 8180 waits for ShareLock on transaction 9157; blocked by process 8178.
--           Process 8178 waits for ShareLock on transaction 9154; blocked by process 8180.
--           Process 8180: UPDATE txn.accounts SET balance = balance + 0.01 WHERE account_id = 4;
--           Process 8178: UPDATE txn.accounts SET balance = balance + 0.01 WHERE account_id = 2;

-- -----------------------------------------------------------------------------
-- 5.3 Who is blocking whom (run in a third session while one session waits for another)
-- pg_blocking_pids() asks the lock manager directly, so it also catches waits behind a session
-- that is itself waiting (the lock queue in 5.5).
-- -----------------------------------------------------------------------------
SELECT blocked.pid                     AS blocked_pid,
       now() - blocked.query_start     AS waiting,
       left(blocked.query, 60)         AS blocked_query,
       blocking.pid                    AS blocking_pid,
       blocking.state                  AS blocking_state,
       now() - blocking.xact_start     AS blocking_xact_age,
       left(blocking.query, 60)        AS blocking_last_query
FROM   pg_stat_activity AS blocked
CROSS  JOIN LATERAL unnest(pg_blocking_pids(blocked.pid)) AS b(pid)
JOIN   pg_stat_activity AS blocking ON blocking.pid = b.pid
WHERE  blocked.datname = current_database()
ORDER  BY waiting DESC;
-- Observed during 5.5 (one row per waiting session; pids differ):
--   12487 | 00:00:01.5 | ALTER TABLE txn.products ADD COLUMN note text | 12480 | active              | ... | SELECT pg_sleep(...)
--   12494 | 00:00:01.0 | SELECT COUNT(*) FROM txn.products;            | 12487 | active              | ... | ALTER TABLE ...
-- A blocking_state of "idle in transaction" is the classic culprit: an application that began a
-- transaction and went away to do something else.
-- To end a blocker (only after you know what it is doing):
--   SELECT pg_cancel_backend(<pid>);      -- cancels its current statement
--   SELECT pg_terminate_backend(<pid>);   -- ends the session; its transaction rolls back

-- -----------------------------------------------------------------------------
-- 5.4 Deadlocks under load
--   load/transfer-random.sql, 4 clients x 50 transfers (add --failures-detailed):
--     13 deadlock failures of 200 (6.5%), 17 tps, 12 s wall clock; SUM(balance) still 2000.00
--   same with --max-tries=10: 0 failures after 6 retries, 38 tps
--   pgbench-transfer-ordered.sql (this folder): 0 deadlocks, 870 tps, under 1 s
-- Each deadlock costs a full deadlock_timeout (1 s) of waiting for every session in the cycle,
-- which is why throughput collapses long before the failure rate looks alarming. With 10 clients
-- x 200 transfers the random version took over 4 minutes (475 deadlocks, 5.6 tps).
-- -----------------------------------------------------------------------------
SELECT SUM(balance) AS total FROM txn.accounts;   -- 2000.00 after every run

-- -----------------------------------------------------------------------------
-- 5.5 The lock queue
-- -----------------------------------------------------------------------------
/* A1 */ BEGIN;
/* A2 */ UPDATE txn.products SET stock_qty = stock_qty WHERE product_id = 2;    -- RowExclusiveLock on the table
/* B1 */ ALTER TABLE txn.products ADD COLUMN note text;   -- needs AccessExclusiveLock: waits for A
/* C1 */ SELECT COUNT(*) FROM txn.products;               -- needs only AccessShareLock, yet WAITS
--       C is queued behind B. Lock requests are granted in order, so B's pending exclusive request
--       blocks everyone who arrives after it, even readers that A would never have blocked.
--       On a busy table, every new query piles up behind B until A commits: an outage caused by
--       a "metadata-only" ALTER TABLE.
/* A3 */ COMMIT;                                          -- B runs (instantly), then C runs

ALTER TABLE txn.products DROP COLUMN IF EXISTS note;

-- The fix: never let DDL wait long. With lock_timeout, B gives up instead of stalling the table,
-- and a migration tool (or a loop) retries a few seconds later:
/* B1 */ SET lock_timeout = '2s';
/* B2 */ ALTER TABLE txn.products ADD COLUMN note text;
--       ERROR:  canceling statement due to lock timeout          (SQLSTATE 55P03)
--       C, queued behind B, completed the moment B gave up (observed: both at +2 s).
/* B3 */ RESET lock_timeout;

ALTER TABLE txn.products DROP COLUMN IF EXISTS note;

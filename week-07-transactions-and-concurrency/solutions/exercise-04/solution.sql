-- =============================================================================
-- Week 07 - Exercise 4: Fix the lost update
--
-- Each approach is a pgbench script in this folder (pgbench-*.sql); load/sell-naive.sql is 4.1.
-- Run each one from the repository root, after resetting the stock (below):
--
--   PowerShell:
--   Get-Content week-07-transactions-and-concurrency/solutions/exercise-04/pgbench-atomic.sql -Raw |
--       docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 10 -j 2 -t 50 -f -
--   bash:
--   docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 10 -j 2 -t 50 -f - \
--       < week-07-transactions-and-concurrency/solutions/exercise-04/pgbench-atomic.sql
--
-- Measured on a laptop (Docker Desktop, PostgreSQL 17), 10 clients x 50 = 500 sales from 1000:
--
--   approach                         final stock   failed   retries   tps
--   4.1 naive read-then-write             950          0         -      880
--   4.2 atomic UPDATE                     500          0         -      800
--   4.3 SELECT ... FOR UPDATE             500          0         -      820
--   4.4 optimistic (version)              946          0         -      960   54 of 500 won
--   4.5 naive at REPEATABLE READ          949        449         -      620
--   4.5 same, --max-tries=100             512         12      2566      690
--
-- Your numbers will differ; the pattern will not. Timings on 500 tiny transactions are noisy, so
-- compare correctness (stock, failures) more than tps.
-- =============================================================================

-- Before every run:
UPDATE txn.products SET stock_qty = 1000, version = 1 WHERE product_id = 7;

-- -----------------------------------------------------------------------------
-- 4.1 The naive script (load/sell-naive.sql)
--   BEGIN;
--   SELECT stock_qty AS qty FROM txn.products WHERE product_id = 7 \gset
--   UPDATE txn.products SET stock_qty = :qty - 1 WHERE product_id = 7;
--   COMMIT;
-- Final stock 950 after 500 "successful" sales: 450 sales (90%) were lost, with no error at all.
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 4.2 Atomic update (pgbench-atomic.sql): the database does the arithmetic
-- -----------------------------------------------------------------------------
UPDATE txn.products
SET    stock_qty = stock_qty - 1
WHERE  product_id = 7
  AND  stock_qty >= 1;
-- Final stock 500. "UPDATE 0" means sold out: there is no read-then-write gap, and the CHECK
-- (stock_qty >= 0) is a second line of defence, not the mechanism.
-- Add RETURNING stock_qty if the application needs the new value; it costs nothing extra.

-- -----------------------------------------------------------------------------
-- 4.3 Pessimistic lock (pgbench-for-update.sql)
--   BEGIN;
--   SELECT stock_qty AS qty FROM txn.products WHERE product_id = 7 FOR UPDATE \gset
--   UPDATE txn.products SET stock_qty = :qty - 1 WHERE product_id = 7;
--   COMMIT;
-- Final stock 500. Use it when the decision really needs application logic between the read and
-- the write (several rows, an external price rule), and keep the transaction short: every other
-- buyer of this product queues behind the lock.
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 4.4 Optimistic concurrency (pgbench-optimistic.sql)
--   SELECT stock_qty AS qty, version AS ver FROM txn.products WHERE product_id = 7 \gset
--   UPDATE txn.products SET stock_qty = :qty - 1, version = version + 1
--   WHERE  product_id = 7 AND version = :ver;
-- How many attempts succeeded, from the table alone: each success adds exactly 1 to version and
-- removes exactly 1 unit, so they must agree.
-- -----------------------------------------------------------------------------
SELECT stock_qty,
       version - 1               AS successful_sales,
       1000 - stock_qty          AS units_sold,
       (version - 1) = (1000 - stock_qty) AS nothing_lost
FROM   txn.products
WHERE  product_id = 7;
-- After the run: 946 | 54 | 54 | true. 446 attempts got "UPDATE 0" and would be retried by the
-- application (re-read, re-check, write again), or reported to the user ("someone else changed
-- this record; reload?").

-- -----------------------------------------------------------------------------
-- 4.5 REPEATABLE READ (pgbench-repeatable-read.sql)
-- Without retries: 449 of 500 transactions failed with
--   ERROR: could not serialize access due to concurrent update   (SQLSTATE 40001)
-- and the 51 that committed are exactly the 51 units sold (1000 - 949). Nothing was lost, but
-- almost everything failed. With --max-tries=100, pgbench retried 2,566 times and 12 transactions
-- still failed after 100 attempts: 488 sold, 512 left. On one hot row, retry-based isolation
-- spends most of its time redoing work.
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 4.6 The last unit, two sessions, atomic update
-- -----------------------------------------------------------------------------
UPDATE txn.products SET stock_qty = 1 WHERE product_id = 13;
/* A1 */ BEGIN;
/* A2 */ UPDATE txn.products SET stock_qty = stock_qty - 1
         WHERE product_id = 13 AND stock_qty >= 1 RETURNING stock_qty;    -- 0, UPDATE 1
/* B1 */ UPDATE txn.products SET stock_qty = stock_qty - 1
         WHERE product_id = 13 AND stock_qty >= 1 RETURNING stock_qty;    -- waits for A
/* A3 */ COMMIT;
--       B1 completes: UPDATE 0 (no row returned). After waiting, READ COMMITTED re-evaluates the
--       WHERE clause against the row A committed (stock 0), so B correctly sells nothing.
UPDATE txn.products SET stock_qty = 10 WHERE product_id = 13;             -- restore

-- =============================================================================
-- Week 07 - Exercise 2: Reproduce the anomalies (READ COMMITTED, PostgreSQL's default)
--
-- NOT a script to run top to bottom. Each task is a timeline for two terminal sessions:
-- run the lines marked A1 in session A, then B1 in session B, then A2, and so on.
-- Rebuild txn (setup.sql) before you start. The results shown were observed on PostgreSQL 17.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 2.1 Non-repeatable read: the same row, read twice in one transaction, changes
-- -----------------------------------------------------------------------------
/* A1 */ BEGIN;
/* A2 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 12
/* B1 */ UPDATE txn.products SET stock_qty = 11 WHERE product_id = 12;    -- UPDATE 1 (autocommit)
/* A3 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 11
/* A4 */ COMMIT;
-- Why: in READ COMMITTED every STATEMENT takes a fresh snapshot, so A3 sees B's committed change.


-- -----------------------------------------------------------------------------
-- 2.2 Phantom read: a set of rows, counted twice in one transaction, grows
-- -----------------------------------------------------------------------------
/* A1 */ BEGIN;
/* A2 */ SELECT COUNT(*) FROM txn.accounts WHERE balance >= 300;          -- 3 (accounts 1, 2, 3)
/* B1 */ INSERT INTO txn.accounts (account_id, owner, balance)
         VALUES (6, 'Sophie Brown', 400.00);                              -- INSERT 0 1
/* A3 */ SELECT COUNT(*) FROM txn.accounts WHERE balance >= 300;          -- 4: a "phantom" row
/* A4 */ COMMIT;
-- Clean up afterwards (account 6 is not part of the 2000.00 invariant):
DELETE FROM txn.accounts WHERE account_id = 6;


-- -----------------------------------------------------------------------------
-- 2.3 Lost update: two sales, one recorded
-- The "application" reads the value, computes stock - 1 itself, and writes the number back.
-- -----------------------------------------------------------------------------
UPDATE txn.products SET stock_qty = 12 WHERE product_id = 12;             -- start from 12

/* A1 */ BEGIN;
/* A2 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 12 -> app computes 11
/* B1 */ BEGIN;
/* B2 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 12 -> app computes 11
/* A3 */ UPDATE txn.products SET stock_qty = 11 WHERE product_id = 12;    -- UPDATE 1
/* B3 */ UPDATE txn.products SET stock_qty = 11 WHERE product_id = 12;    -- WAITS: A holds the row lock
/* A4 */ COMMIT;                                                          -- B3 now completes: UPDATE 1
/* B4 */ COMMIT;
/* B5 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 11, after TWO sales
-- No error anywhere. B's write was based on a value that was stale by the time it was written.


-- -----------------------------------------------------------------------------
-- 2.4 Read skew: two rows read at different moments are inconsistent with each other
-- -----------------------------------------------------------------------------
-- Accounts 1 and 2 hold 500.00 and 300.00 after a fresh setup.sql (800.00 together).
/* A1 */ BEGIN;
/* A2 */ SELECT balance FROM txn.accounts WHERE account_id = 1;           -- 500.00
/* B1 */ BEGIN;
/* B2 */ UPDATE txn.accounts SET balance = balance - 100 WHERE account_id = 1;
/* B3 */ UPDATE txn.accounts SET balance = balance + 100 WHERE account_id = 2;
/* B4 */ COMMIT;
/* A3 */ SELECT balance FROM txn.accounts WHERE account_id = 2;           -- 400.00
/* A4 */ COMMIT;
-- A saw 500.00 + 400.00 = 900.00, a total that never existed at any moment (it was 800.00
-- before the transfer and 800.00 after). Each read was correct; together they are not.


-- -----------------------------------------------------------------------------
-- 2.5 Dirty read: not possible in PostgreSQL
-- -----------------------------------------------------------------------------
UPDATE txn.products SET stock_qty = 12 WHERE product_id = 12;

/* B1 */ BEGIN;
/* B2 */ UPDATE txn.products SET stock_qty = 0 WHERE product_id = 12;     -- not committed
/* A1 */ BEGIN ISOLATION LEVEL READ UNCOMMITTED;
/* A2 */ SHOW transaction_isolation;                                      -- read uncommitted
/* A3 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 12, not 0
/* A4 */ COMMIT;
/* B3 */ ROLLBACK;
-- PostgreSQL accepts READ UNCOMMITTED but runs it as READ COMMITTED: MVCC never shows another
-- transaction's uncommitted row versions to anyone.

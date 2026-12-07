-- =============================================================================
-- Week 07 - Exercise 3: Isolation levels and MVCC
--
-- Timelines for two sessions (A and B): run the steps in order, one at a time.
-- Rebuild txn (setup.sql) before you start. Results observed on PostgreSQL 17.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- 3.1 Exercise 2 again, both sessions at REPEATABLE READ
-- Start each transaction with: BEGIN ISOLATION LEVEL REPEATABLE READ;
-- -----------------------------------------------------------------------------
-- 2.1 non-repeatable read: A reads 12, B sets 11, A reads 12 again.          -> prevented
-- 2.2 phantom:             A counts 3, B inserts account 6, A counts 3 again. -> prevented
-- 2.4 read skew:           A reads 500.00 and 300.00 (800.00, a real total).  -> prevented
-- 2.3 lost update:
/* A1 */ BEGIN ISOLATION LEVEL REPEATABLE READ;
/* A2 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 12
/* B1 */ BEGIN ISOLATION LEVEL REPEATABLE READ;
/* B2 */ SELECT stock_qty FROM txn.products WHERE product_id = 12;        -- 12
/* A3 */ UPDATE txn.products SET stock_qty = 11 WHERE product_id = 12;    -- UPDATE 1
/* B3 */ UPDATE txn.products SET stock_qty = 11 WHERE product_id = 12;    -- waits for A...
/* A4 */ COMMIT;
--       ...then B3 fails:
--       ERROR:  could not serialize access due to concurrent update        (SQLSTATE 40001)
/* B4 */ ROLLBACK;
-- -> prevented, by aborting B. The application must retry B's whole transaction: on the retry it
--    reads 11 and writes 10, which is correct.


-- -----------------------------------------------------------------------------
-- 3.2 Write skew: each session checks the rule, then changes a DIFFERENT row
-- Reset the rota first:
UPDATE txn.on_call SET on_call = employee_id IN (3, 4);
-- -----------------------------------------------------------------------------
/* A1 */ BEGIN ISOLATION LEVEL SERIALIZABLE;      -- repeat with READ COMMITTED and REPEATABLE READ
/* B1 */ BEGIN ISOLATION LEVEL SERIALIZABLE;
/* A2 */ SELECT COUNT(*) FROM txn.on_call WHERE on_call;                 -- 2, so Rohan may leave
/* B2 */ SELECT COUNT(*) FROM txn.on_call WHERE on_call;                 -- 2, so Sneha may leave
/* A3 */ UPDATE txn.on_call SET on_call = false WHERE employee_id = 3;   -- UPDATE 1
/* A4 */ COMMIT;
/* B3 */ UPDATE txn.on_call SET on_call = false WHERE employee_id = 4;
--   READ COMMITTED:  UPDATE 1, COMMIT succeeds -> nobody on call.
--   REPEATABLE READ: UPDATE 1, COMMIT succeeds -> nobody on call (the rows written do not overlap,
--                    so there is no "concurrent update" to detect).
--   SERIALIZABLE:    ERROR:  could not serialize access due to read/write dependencies among transactions
--                    DETAIL:  Reason code: Canceled on identification as a pivot, during write.
--                    HINT:  The transaction might succeed if retried.
/* B4 */ ROLLBACK;
SELECT string_agg(name, ', ') AS on_call FROM txn.on_call WHERE on_call;    -- SERIALIZABLE: Sneha Kapoor
-- B's retry counts 1 engineer on call and refuses to leave.


-- -----------------------------------------------------------------------------
-- 3.3 Two ways to make 3.2 safe at READ COMMITTED
-- -----------------------------------------------------------------------------
UPDATE txn.on_call SET on_call = employee_id IN (3, 4);

-- Way 1: lock the rows the decision is based on. FOR UPDATE cannot be combined with an aggregate,
-- so lock in a subquery and count outside it.
/* A1 */ BEGIN;
/* A2 */ SELECT COUNT(*) FROM (SELECT 1 FROM txn.on_call WHERE on_call FOR UPDATE) AS locked;   -- 2
/* B1 */ BEGIN;
/* B2 */ SELECT COUNT(*) FROM (SELECT 1 FROM txn.on_call WHERE on_call FOR UPDATE) AS locked;   -- waits
/* A3 */ UPDATE txn.on_call SET on_call = false WHERE employee_id = 3;
/* A4 */ COMMIT;
--       B2 now returns 1: after waiting, READ COMMITTED re-checks the locked rows, and Rohan's row
--       no longer matches "on_call". B sees the rule would break and does not leave.
/* B3 */ ROLLBACK;

UPDATE txn.on_call SET on_call = employee_id IN (3, 4);

-- Way 2: make every change to the rota take the same lock first ("materialise the conflict").
-- A transaction-level advisory lock on an agreed key serialises just these transactions.
/* A1 */ BEGIN;
/* A2 */ SELECT pg_advisory_xact_lock(hashtext('txn.on_call'));
/* A3 */ SELECT COUNT(*) FROM txn.on_call WHERE on_call;                 -- 2
/* B1 */ BEGIN;
/* B2 */ SELECT pg_advisory_xact_lock(hashtext('txn.on_call'));          -- waits
/* A4 */ UPDATE txn.on_call SET on_call = false WHERE employee_id = 3;
/* A5 */ COMMIT;                                                         -- lock released at commit
/* B3 */ SELECT COUNT(*) FROM txn.on_call WHERE on_call;                 -- 1: B must not leave
/* B4 */ ROLLBACK;
-- The same idea without advisory locks: lock one parent row that every change must update
-- (for example a "rota" row per team: SELECT ... FROM rota WHERE team_id = 1 FOR UPDATE).

UPDATE txn.on_call SET on_call = employee_id IN (3, 4);


-- -----------------------------------------------------------------------------
-- 3.4 Row versions: xmin, xmax, ctid
-- Your transaction ids and ctids will differ; the pattern will not.
-- -----------------------------------------------------------------------------
/* A1 */ SELECT xmin, xmax, ctid, balance FROM txn.accounts WHERE account_id = 1;
--        14402 | 0 | (0,36) | 500.00        created by transaction 14402, not deleted
/* A2 */ BEGIN;
/* A3 */ SELECT pg_current_xact_id();                                    -- 14404
/* A4 */ UPDATE txn.accounts SET balance = balance - 1 WHERE account_id = 1;
/* A5 */ SELECT xmin, xmax, ctid, balance FROM txn.accounts WHERE account_id = 1;
--        14404 | 0 | (0,38) | 499.00        A sees ITS new version, at a new place
/* B1 */ SELECT xmin, xmax, ctid, balance FROM txn.accounts WHERE account_id = 1;
--        14402 | 14404 | (0,36) | 500.00    B sees the OLD version, marked "deleted by 14404"
/* A6 */ COMMIT;
/* B2 */ SELECT xmin, xmax, ctid, balance FROM txn.accounts WHERE account_id = 1;
--        14404 | 0 | (0,38) | 499.00        14404 committed, so B's new snapshot sees the new one
UPDATE txn.accounts SET balance = balance + 1 WHERE account_id = 1;      -- restore 500.00


-- -----------------------------------------------------------------------------
-- 3.5 A long transaction keeps dead rows alive
-- -----------------------------------------------------------------------------
/* A1 */ BEGIN ISOLATION LEVEL REPEATABLE READ;
/* A2 */ SELECT COUNT(*) FROM txn.accounts;                              -- the snapshot is taken here
/* B1 */ UPDATE txn.jobs SET attempts = attempts;                        -- UPDATE 1000: 1000 dead versions
/* B2 */ VACUUM (VERBOSE) txn.jobs;
--        tuples: 0 removed, 2000 remain, 1000 are dead but not yet removable
/* A3 */ COMMIT;
/* B3 */ VACUUM (VERBOSE) txn.jobs;
--        tuples: 1000 removed, 1000 remain, 0 are dead but not yet removable
-- Find the sessions holding the oldest snapshots in production:
SELECT pid, usename, state, xact_start, now() - xact_start AS xact_age, backend_xmin, left(query, 60) AS query
FROM   pg_stat_activity
WHERE  backend_xmin IS NOT NULL
ORDER  BY age(backend_xmin) DESC
LIMIT  5;


-- -----------------------------------------------------------------------------
-- 3.6 A multi-query report that always adds up
-- With transfers running (load/transfer-random.sql, or the deadlock-free version from 5.4),
-- five separate reads at READ COMMITTED summed to something other than 2000.00 in 8 of 40 runs
-- (for example 1999.99). In one REPEATABLE READ READ ONLY transaction: 0 of 40.
-- -----------------------------------------------------------------------------
BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SELECT balance FROM txn.accounts WHERE account_id = 1;
SELECT balance FROM txn.accounts WHERE account_id = 2;
SELECT balance FROM txn.accounts WHERE account_id = 3;
SELECT balance FROM txn.accounts WHERE account_id = 4;
SELECT balance FROM txn.accounts WHERE account_id = 5;
COMMIT;
-- A read-only transaction cannot fail with 40001 at REPEATABLE READ: only writes conflict.
-- At SERIALIZABLE, add DEFERRABLE: it waits for a "safe" snapshot once, then can never fail:
BEGIN ISOLATION LEVEL SERIALIZABLE READ ONLY DEFERRABLE;
SELECT SUM(balance) FROM txn.accounts;
COMMIT;

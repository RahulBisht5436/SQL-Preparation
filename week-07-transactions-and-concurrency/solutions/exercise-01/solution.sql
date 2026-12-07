-- =============================================================================
-- Week 07 - Exercise 1: Atomic transfers
-- Part A runs on ShopSphere (auto-checked). Part B runs on txn: rebuild it with setup.sql first.
-- Run this file in one psql session as the learner. Two statements in Part B fail ON PURPOSE
-- (marked "expected error"); psql reports them and carries on.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1.1 Orders whose net payments differ from the order value
-- Aggregate items and payments separately, THEN join: joining both to orders first multiplies
-- payments by items (Week 02's fan-out trap). LEFT JOINs keep orders with no payment.
-- Expected: 7 rows: 5, 7, 17, 19 (cancelled or returned), 26, 28, 30 (pending, not paid yet).
-- -----------------------------------------------------------------------------
-- @check 1.1 columns=order_id,status,order_value,net_paid,difference
WITH order_value AS (
    SELECT o.order_id,
           o.status,
           COALESCE(ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2), 0) AS order_value
    FROM   orders o
    LEFT   JOIN order_items oi ON oi.order_id = o.order_id
    GROUP  BY o.order_id, o.status
),
paid AS (
    SELECT order_id, SUM(amount) AS net_paid
    FROM   payments
    GROUP  BY order_id
)
SELECT v.order_id,
       v.status,
       v.order_value,
       COALESCE(p.net_paid, 0)                 AS net_paid,
       v.order_value - COALESCE(p.net_paid, 0) AS difference
FROM   order_value v
LEFT   JOIN paid p ON p.order_id = v.order_id
WHERE  v.order_value <> COALESCE(p.net_paid, 0)
ORDER  BY v.order_id;

-- -----------------------------------------------------------------------------
-- 1.2 Control totals for delivered and shipped orders
-- Expected: 22 orders, billed 18738.25, collected 18738.25.
-- -----------------------------------------------------------------------------
-- @check 1.2 columns=orders,billed,collected
WITH completed AS (
    SELECT o.order_id,
           ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS order_value
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.order_id
)
SELECT COUNT(*)                                                    AS orders,
       SUM(order_value)                                            AS billed,
       (SELECT SUM(p.amount)
        FROM   payments p
        WHERE  p.order_id IN (SELECT order_id FROM completed))     AS collected
FROM   completed;

-- -----------------------------------------------------------------------------
-- 1.3 Transfer 100.00 from account 1 to account 3, atomically, with a record of it
-- -----------------------------------------------------------------------------
SELECT SUM(balance) AS total_before FROM txn.accounts;               -- 2000.00

BEGIN;
UPDATE txn.accounts
SET    balance = balance - 100.00, version = version + 1, updated_at = now()
WHERE  account_id = 1;
UPDATE txn.accounts
SET    balance = balance + 100.00, version = version + 1, updated_at = now()
WHERE  account_id = 3;
INSERT INTO txn.transfers (from_account, to_account, amount) VALUES (1, 3, 100.00);
COMMIT;

SELECT account_id, balance FROM txn.accounts WHERE account_id IN (1, 3) ORDER BY account_id;
-- 1 | 400.00
-- 3 | 1000.00
SELECT SUM(balance) AS total_after, (SELECT COUNT(*) FROM txn.transfers) AS transfers
FROM   txn.accounts;                                                  -- 2000.00 | 1

-- -----------------------------------------------------------------------------
-- 1.4 Credit first, then a debit that fails
-- Run 1: two plain statements. psql autocommits each one, so the credit is permanent before the
-- debit even starts.
-- -----------------------------------------------------------------------------
UPDATE txn.accounts SET balance = balance + 150.00 WHERE account_id = 2;   -- UPDATE 1 (committed)
UPDATE txn.accounts SET balance = balance - 150.00 WHERE account_id = 5;   -- expected error:
-- ERROR:  new row for relation "accounts" violates check constraint "accounts_balance_check"

SELECT SUM(balance) AS total_after_plain_statements FROM txn.accounts;     -- 2150.00: money created

-- Repair: a compensating update, recorded like any other correction would be.
UPDATE txn.accounts SET balance = balance - 150.00 WHERE account_id = 2;
SELECT SUM(balance) AS total_repaired FROM txn.accounts;                   -- 2000.00

-- Run 2: the same two statements in one transaction.
BEGIN;
UPDATE txn.accounts SET balance = balance + 150.00 WHERE account_id = 2;   -- UPDATE 1 (not committed)
UPDATE txn.accounts SET balance = balance - 150.00 WHERE account_id = 5;   -- expected error (check constraint)
SELECT 1;                                                                  -- expected error:
-- ERROR:  current transaction is aborted, commands ignored until end of transaction block
COMMIT;                                                                    -- prints ROLLBACK

SELECT SUM(balance) AS total_after_transaction FROM txn.accounts;          -- 2000.00
SELECT balance FROM txn.accounts WHERE account_id = 2;                     -- 300.00: the credit is gone

-- In application code, check the balance in the same statement instead of relying on the error:
--   UPDATE txn.accounts SET balance = balance - 150.00 WHERE account_id = 5 AND balance >= 150.00;
-- "UPDATE 0" then means "insufficient funds", and the code rolls back before crediting anyone.

-- -----------------------------------------------------------------------------
-- 1.5 Move stock line by line; skip lines that cannot move, keep the rest
-- A savepoint before each line makes it its own all-or-nothing unit inside the transaction.
-- The decrement checks the stock in its WHERE clause (no read-then-write gap), and the
-- receiving row is upserted in case the warehouse has never stocked the product.
-- -----------------------------------------------------------------------------
SELECT product_id, SUM(qty) AS total_before FROM txn.stock GROUP BY product_id ORDER BY product_id;

BEGIN;

SAVEPOINT line_1;
UPDATE txn.stock SET qty = qty - 2 WHERE warehouse_id = 1 AND product_id = 2;
INSERT INTO txn.stock (warehouse_id, product_id, qty) VALUES (3, 2, 2)
ON CONFLICT (warehouse_id, product_id) DO UPDATE SET qty = txn.stock.qty + EXCLUDED.qty;
RELEASE SAVEPOINT line_1;

SAVEPOINT line_2;
UPDATE txn.stock SET qty = qty - 6 WHERE warehouse_id = 1 AND product_id = 12;
INSERT INTO txn.stock (warehouse_id, product_id, qty) VALUES (3, 12, 6)
ON CONFLICT (warehouse_id, product_id) DO UPDATE SET qty = txn.stock.qty + EXCLUDED.qty;
RELEASE SAVEPOINT line_2;

SAVEPOINT line_3;
UPDATE txn.stock SET qty = qty - 10 WHERE warehouse_id = 1 AND product_id = 13;   -- expected error:
-- ERROR:  new row for relation "stock" violates check constraint "stock_qty_check"  (Mumbai has 5)
ROLLBACK TO SAVEPOINT line_3;            -- undoes line 3 only; the transaction is usable again
SELECT 'product 13: not enough stock in Mumbai, line skipped' AS report;

COMMIT;

SELECT warehouse_id, product_id, qty
FROM   txn.stock
WHERE  product_id IN (2, 12, 13) AND warehouse_id IN (1, 3)
ORDER  BY product_id, warehouse_id;
-- 1 | 2  | 2      3 | 2  | 2
-- 1 | 12 | 2      3 | 12 | 6
-- 1 | 13 | 5      3 | 13 | 2      (unchanged)
SELECT product_id, SUM(qty) AS total_after FROM txn.stock GROUP BY product_id ORDER BY product_id;
-- Identical to total_before: stock moved, none was created or lost.

-- A savepoint is right here because the business accepts a partial transfer and reports the rest.
-- Where partial success is not acceptable (a bank transfer, an order with all its lines), let the
-- whole transaction fail instead.

-- -----------------------------------------------------------------------------
-- 1.6 A connection that dies inside a transaction (needs two sessions)
--   A1  BEGIN;
--   A1  UPDATE txn.products SET stock_qty = 0 WHERE product_id = 12;
--   B1  SELECT pid, state, left(query, 50) FROM pg_stat_activity
--       WHERE usename = current_user AND state = 'idle in transaction';
--   B2  SELECT pg_terminate_backend(<pid from B1>);          -- or simply close A's window
--   A2  any statement: FATAL: terminating connection due to administrator command
--   B3  SELECT stock_qty FROM txn.products WHERE product_id = 12;   -- 12: rolled back
-- PostgreSQL rolls back every transaction whose connection ends without COMMIT.
-- To stop sessions sitting idle inside a transaction (holding locks and old snapshots):
--   SET idle_in_transaction_session_timeout = '30s';   -- per session, or per role/database by an admin
-- -----------------------------------------------------------------------------
SELECT stock_qty AS robot_vacuum_stock FROM txn.products WHERE product_id = 12;   -- 12

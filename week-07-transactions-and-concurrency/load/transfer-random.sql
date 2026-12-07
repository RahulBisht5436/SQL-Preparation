-- Exercise 5.4: transfers of 0.01 between two random accounts, locking them in whatever order the
-- transfer happens to name them. SUM(balance) must stay at 2000.00 however many clients run it.
\set a random(1, 5)
\set b random(1, 5)
BEGIN;
UPDATE txn.accounts SET balance = balance - 0.01 WHERE account_id = :a;
UPDATE txn.accounts SET balance = balance + 0.01 WHERE account_id = :b;
COMMIT;

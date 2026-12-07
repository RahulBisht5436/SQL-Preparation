-- 5.4 fixed: lock both accounts in one statement, in ascending account_id order, before changing
-- either. Every transfer now acquires its locks in the same global order, so no cycle of waits
-- (and therefore no deadlock) is possible. The updates themselves can stay in transfer order.
\set a random(1, 5)
\set b random(1, 5)
BEGIN;
SELECT 1 FROM txn.accounts WHERE account_id IN (:a, :b) ORDER BY account_id FOR UPDATE;
UPDATE txn.accounts SET balance = balance - 0.01 WHERE account_id = :a;
UPDATE txn.accounts SET balance = balance + 0.01 WHERE account_id = :b;
COMMIT;

-- 4.3: pessimistic locking. The read takes the row lock, so the next session's read waits until
-- this transaction commits and then sees the new value.
BEGIN;
SELECT stock_qty AS qty FROM txn.products WHERE product_id = 7 FOR UPDATE \gset
UPDATE txn.products SET stock_qty = :qty - 1 WHERE product_id = 7;
COMMIT;

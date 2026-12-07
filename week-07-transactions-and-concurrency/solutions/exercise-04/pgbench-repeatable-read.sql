-- 4.5: the naive read-then-write, at REPEATABLE READ. PostgreSQL aborts the second writer with
-- SQLSTATE 40001 instead of losing its update. Run it with and without pgbench's --max-tries=100.
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT stock_qty AS qty FROM txn.products WHERE product_id = 7 \gset
UPDATE txn.products SET stock_qty = :qty - 1 WHERE product_id = 7;
COMMIT;

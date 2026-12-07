-- 4.4: optimistic concurrency. No lock is held between the read and the write; the write succeeds
-- only if nobody changed the row in between (the version is still the one that was read).
-- "UPDATE 0" means "someone else got there first": a real application re-reads and retries.
SELECT stock_qty AS qty, version AS ver FROM txn.products WHERE product_id = 7 \gset
UPDATE txn.products
SET    stock_qty = :qty - 1, version = version + 1
WHERE  product_id = 7 AND version = :ver;

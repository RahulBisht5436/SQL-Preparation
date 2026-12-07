-- 4.2: one statement reads, checks and writes. No gap for another session to slip into.
UPDATE txn.products SET stock_qty = stock_qty - 1 WHERE product_id = 7 AND stock_qty >= 1;

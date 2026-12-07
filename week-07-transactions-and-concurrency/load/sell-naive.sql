-- Exercise 4.1: "read, compute in the application, write back", run by many clients at once.
-- Each transaction sells one Wireless Mouse (product 7). Run it with pgbench (see the exercise):
--   10 clients x 50 transactions = 500 sales, so stock should fall from 1000 to 500.
BEGIN;
SELECT stock_qty AS qty FROM txn.products WHERE product_id = 7 \gset
UPDATE txn.products SET stock_qty = :qty - 1 WHERE product_id = 7;
COMMIT;

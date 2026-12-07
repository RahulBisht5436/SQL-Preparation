-- =============================================================================
-- Week 08 - Exercise 1: Views and materialised views
-- Part A runs on ShopSphere (auto-checked). Part B runs on mkt: rebuild it with setup.sql first.
-- Run this file in one psql session as the learner. Statements that fail ON PURPOSE are commented
-- out, with the error they produce; run them by hand to see it. Task 1.6 has a two-session timeline.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1.1 Monthly revenue for 2024: the query a reporting view (or materialised view) would wrap
-- COUNT(DISTINCT) because the join to order_items repeats each order once per line.
-- Expected: 8 rows (months without a delivered or shipped order do not appear), from 2024-01-01
-- (2 orders, 572.20) to 2024-10-01 (1 order, 899.00).
-- -----------------------------------------------------------------------------
-- @check 1.1 columns=month,orders,revenue order=month
SELECT date_trunc('month', o.order_date)::date                         AS month,
       COUNT(DISTINCT o.order_id)                                      AS orders,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2)  AS revenue
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
WHERE  o.status IN ('delivered', 'shipped')
  AND  o.order_date >= '2024-01-01'
  AND  o.order_date <  '2025-01-01'
GROUP  BY 1
ORDER  BY 1;

-- -----------------------------------------------------------------------------
-- 1.2 A customer directory for the support team, without the personal data it does not need
-- As a view, this becomes the only thing support can read (Exercise 3 grants it).
-- Expected: 20 rows; customer 2 is "Neha G.", n***@gmail.com.
-- -----------------------------------------------------------------------------
-- @check 1.2 columns=customer_id,display_name,country,email_masked order=customer_id
SELECT customer_id,
       first_name || ' ' || left(last_name, 1) || '.'                    AS display_name,
       country,
       left(lower(email), 1) || '***' || substr(lower(email), strpos(email, '@')) AS email_masked
FROM   customers
ORDER  BY customer_id;

-- The view itself (not auto-checked: a check runs one SELECT, read-only):
CREATE OR REPLACE VIEW public.support_customer_directory AS
SELECT customer_id,
       first_name || ' ' || left(last_name, 1) || '.'                    AS display_name,
       country,
       left(lower(email), 1) || '***' || substr(lower(email), strpos(email, '@')) AS email_masked
FROM   customers;


-- =============================================================================
-- Part B, in mkt
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1.3 A view as an interface, and what it pins down
-- -----------------------------------------------------------------------------
CREATE VIEW mkt.order_details AS
SELECT o.order_id,
       o.created_at,
       s.name   AS seller,
       l.title  AS listing,
       o.qty,
       o.amount,
       o.status
FROM   mkt.orders o
JOIN   mkt.sellers  s ON s.seller_id  = o.seller_id
JOIN   mkt.listings l ON l.listing_id = o.listing_id;

SELECT * FROM mkt.order_details WHERE order_id = 12345;

-- (a) Changing the type of a column the view uses (expected error):
-- ALTER TABLE mkt.orders ALTER COLUMN amount TYPE numeric(14,2);
--   ERROR:  cannot alter type of a column used by a view or rule
--   DETAIL: rule _RETURN on view mkt.order_details depends on column "amount"
-- Fix in a migration: DROP VIEW, ALTER TABLE, CREATE VIEW, in one transaction.

-- (b) Dropping a table the view reads (expected error):
-- DROP TABLE mkt.listings;
--   ERROR:  cannot drop table mkt.listings because other objects depend on it
--   DETAIL: ... view mkt.order_details depends on table mkt.listings
--   HINT:  Use DROP ... CASCADE to drop the dependent objects too.
-- CASCADE would silently drop the view, and every grant on it, too.

-- (c) A new column in the base table does not appear in the view: a view's column list is fixed
--     when it is created, even if it was written as SELECT *.
ALTER TABLE mkt.orders ADD COLUMN gift_note text;
SELECT column_name FROM information_schema.columns
WHERE  table_schema = 'mkt' AND table_name = 'order_details'
ORDER  BY ordinal_position;                 -- 7 columns, no gift_note
ALTER TABLE mkt.orders DROP COLUMN gift_note;

-- Which views depend on a table? Ask before changing it:
SELECT DISTINCT v.oid::regclass AS dependent_view
FROM   pg_depend d
JOIN   pg_rewrite r ON r.oid = d.objid
JOIN   pg_class v   ON v.oid = r.ev_class
WHERE  d.refobjid = 'mkt.orders'::regclass
  AND  v.oid <> 'mkt.orders'::regclass;

-- -----------------------------------------------------------------------------
-- 1.4 An updatable view with WITH CHECK OPTION
-- A simple view (one table, no aggregates, DISTINCT, GROUP BY or set operations) is automatically
-- updatable. Without a check option, an UPDATE through it can move a row out of it.
-- -----------------------------------------------------------------------------
CREATE VIEW mkt.in_stock_listings AS
SELECT listing_id, seller_id, title, price, stock
FROM   mkt.listings
WHERE  is_active AND stock > 0;

BEGIN;
UPDATE mkt.in_stock_listings SET stock = 0 WHERE listing_id = 12;   -- UPDATE 1
SELECT COUNT(*) FROM mkt.in_stock_listings WHERE listing_id = 12;    -- 0: the row left the view
ROLLBACK;

CREATE OR REPLACE VIEW mkt.in_stock_listings AS
SELECT listing_id, seller_id, title, price, stock
FROM   mkt.listings
WHERE  is_active AND stock > 0
WITH LOCAL CHECK OPTION;

-- Expected error:
-- UPDATE mkt.in_stock_listings SET stock = 0 WHERE listing_id = 12;
--   ERROR:  new row violates check option for view "in_stock_listings"
UPDATE mkt.in_stock_listings SET stock = stock - 1 WHERE listing_id = 12;   -- allowed: still in stock
UPDATE mkt.listings          SET stock = stock + 1 WHERE listing_id = 12;   -- put it back

-- -----------------------------------------------------------------------------
-- 1.5 A materialised view for the seller dashboard
-- The month is computed in UTC, so the result does not depend on the session's time zone.
-- -----------------------------------------------------------------------------
CREATE MATERIALIZED VIEW mkt.seller_monthly_sales AS
SELECT seller_id,
       date_trunc('month', created_at AT TIME ZONE 'UTC')::date AS month,
       COUNT(*)    AS orders,
       SUM(qty)    AS units,
       SUM(amount) AS revenue
FROM   mkt.orders
WHERE  status = 'delivered'
GROUP  BY 1, 2;

SELECT * FROM mkt.seller_monthly_sales WHERE month = '2024-03-01' ORDER BY seller_id;
-- seller 1: 764 orders, 1402 units, 2521098.00
-- seller 2: 765 orders, 1530 units, 1256652.00
-- seller 3: 764 orders, 1654 units,  700596.00

-- Measured: the base query reads 281 pages (every order) to produce 3 rows; the materialised view
-- reads 1 page. On 30,000 orders that is 1.5 ms against 0.01 ms; at 30 million orders, seconds
-- against milliseconds.
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT seller_id, SUM(amount) FROM mkt.orders
WHERE  status = 'delivered' AND created_at >= '2024-03-01' AND created_at < '2024-04-01'
GROUP  BY seller_id;

EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT seller_id, revenue FROM mkt.seller_monthly_sales WHERE month = '2024-03-01';

-- It is a snapshot: a new delivered order does not appear until the next refresh.
INSERT INTO mkt.orders VALUES (30001, 1, 1, 4, 1, 3999.00, 'delivered', '2024-12-31 10:00:00+00');
SELECT orders FROM mkt.seller_monthly_sales WHERE seller_id = 1 AND month = '2024-12-01';   -- 708, unchanged
REFRESH MATERIALIZED VIEW mkt.seller_monthly_sales;
SELECT orders FROM mkt.seller_monthly_sales WHERE seller_id = 1 AND month = '2024-12-01';   -- 709
DELETE FROM mkt.orders WHERE order_id = 30001;
REFRESH MATERIALIZED VIEW mkt.seller_monthly_sales;

-- -----------------------------------------------------------------------------
-- 1.6 Refreshing without blocking the dashboard
-- -----------------------------------------------------------------------------
-- Expected error, before the unique index exists:
-- REFRESH MATERIALIZED VIEW CONCURRENTLY mkt.seller_monthly_sales;
--   ERROR:  cannot refresh materialized view "mkt.seller_monthly_sales" concurrently
--   HINT:  Create a unique index with no WHERE clause on one or more columns of the materialized view.
CREATE UNIQUE INDEX seller_monthly_sales_key ON mkt.seller_monthly_sales (seller_id, month);
REFRESH MATERIALIZED VIEW CONCURRENTLY mkt.seller_monthly_sales;

-- Two-session timeline (run by hand; the transaction in A stands in for a slow refresh):
--   /* A1 */ BEGIN;
--   /* A2 */ REFRESH MATERIALIZED VIEW mkt.seller_monthly_sales;
--   /* B1 */ SELECT COUNT(*) FROM mkt.seller_monthly_sales;     -- waits ...
--   /* A3 */ COMMIT;                                             -- ... B1 returns 36
-- Measured: B1 waited 1.4 s, until A committed. A plain refresh takes an ACCESS EXCLUSIVE lock.
-- Repeat with REFRESH MATERIALIZED VIEW CONCURRENTLY in A2: B1 returns 36 in 3 ms. CONCURRENTLY
-- builds the new result on the side, diffs it against the old one using the unique index, and
-- applies only the changes, holding a lock (EXCLUSIVE) that still allows SELECT.
-- Both took about 16 ms here; on large views CONCURRENTLY is slower and writes more, the price
-- of not blocking readers.

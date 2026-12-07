-- =============================================================================
-- Week 08 - Exercise 4: Row-level security for a multi-tenant marketplace
-- Part A runs on ShopSphere (auto-checked). Part B runs on mkt: rebuild it with setup.sql first, then
-- run this file in one psql session as the learner. Statements that fail ON PURPOSE are left in,
-- marked "expected error".
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 4.1 Which orders may a sales manager see?
-- Rule: a manager sees the orders handled by themselves and by everyone who reports to them,
-- directly or indirectly. This is the predicate a hierarchical RLS policy would evaluate.
-- Expected: 21 rows for Karan Malhotra (7): his reports Meera (8), Divya (10) and Rahul (11), and
-- Arjun (9), who reports to Meera. Karan handled none himself.
-- -----------------------------------------------------------------------------
-- @check 4.1 columns=order_id,employee_id,handled_by,status order=order_id
WITH RECURSIVE team AS (
    SELECT employee_id
    FROM   employees
    WHERE  employee_id = 7
    UNION ALL
    SELECT e.employee_id
    FROM   employees e
    JOIN   team t ON e.manager_id = t.employee_id
)
SELECT o.order_id,
       o.employee_id,
       e.first_name || ' ' || e.last_name AS handled_by,
       o.status
FROM   orders o
JOIN   team t      ON t.employee_id = o.employee_id
JOIN   employees e ON e.employee_id = o.employee_id
ORDER  BY o.order_id;


-- =============================================================================
-- Part B, in mkt
-- The application connects as one role (shop_app) for every seller. After authenticating a seller,
-- it tells the database who the tenant is, per transaction:  SET LOCAL app.seller_id = '2';
-- =============================================================================
GRANT USAGE ON SCHEMA mkt TO shop_app;
GRANT SELECT, INSERT, UPDATE ON mkt.orders, mkt.listings TO shop_app;
GRANT SELECT (seller_id, name) ON mkt.sellers TO shop_app;

-- -----------------------------------------------------------------------------
-- 4.2 Sellers see only their own orders and listings
-- current_setting(name, true) returns NULL instead of failing when the setting does not exist.
-- NULLIF(..., '') matters too: once a session has set app.seller_id, RESET (or the end of a
-- SET LOCAL transaction) leaves it as '' rather than NULL, and ''::integer is an error.
-- A NULL tenant matches nothing: the policy fails closed.
-- -----------------------------------------------------------------------------
ALTER TABLE mkt.orders   ENABLE ROW LEVEL SECURITY;
ALTER TABLE mkt.listings ENABLE ROW LEVEL SECURITY;

CREATE POLICY seller_isolation ON mkt.orders
    TO shop_app
    USING (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);

CREATE POLICY seller_isolation ON mkt.listings
    TO shop_app
    USING (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);

SET ROLE shop_app;
SELECT COUNT(*) AS no_tenant_set FROM mkt.orders;                      -- 0: fails closed
SET app.seller_id = '2';
SELECT COUNT(*), SUM(amount) FROM mkt.orders;                          -- 10000 | 15990000.00
SELECT listing_id, title FROM mkt.listings ORDER BY listing_id;        -- listings 5 to 8 only
UPDATE mkt.orders SET status = 'delivered' WHERE order_id = 12345;     -- UPDATE 0: seller 1's order is invisible
RESET app.seller_id;
SELECT COUNT(*) AS after_reset FROM mkt.orders;                        -- 0 (the setting is now '', not NULL)
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 4.3 Sellers cannot write rows for other sellers
-- Without a WITH CHECK clause, a policy's USING expression is also applied to new and updated rows.
-- Writing it out separately makes the intent explicit, and lets reads and writes differ.
-- -----------------------------------------------------------------------------
ALTER POLICY seller_isolation ON mkt.listings
    USING      (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer)
    WITH CHECK (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);

SET ROLE shop_app;
SET app.seller_id = '2';
INSERT INTO mkt.listings (listing_id, seller_id, title, price, stock)
VALUES (13, 1, 'Fake USB charger', 10.00, 1);                          -- expected error: new row violates row-level security policy
UPDATE mkt.listings SET seller_id = 1 WHERE listing_id = 5;            -- expected error: the same
INSERT INTO mkt.listings (listing_id, seller_id, title, price, stock)
VALUES (13, 2, 'Tulsi Green Tea 100g', 350.00, 40);                    -- allowed
RESET app.seller_id;
RESET ROLE;
DELETE FROM mkt.listings WHERE listing_id = 13;

-- -----------------------------------------------------------------------------
-- 4.4 The owner, and FORCE ROW LEVEL SECURITY
-- The table owner (and superusers, and roles with BYPASSRLS) are not subject to RLS by default.
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS owner_sees FROM mkt.orders;                         -- 30000
ALTER TABLE mkt.orders FORCE ROW LEVEL SECURITY;
SELECT COUNT(*) AS owner_with_force FROM mkt.orders;                   -- 0: no policy applies to learner
ALTER TABLE mkt.orders NO FORCE ROW LEVEL SECURITY;
-- With FORCE, the owner needs its own policy (for example a read-all policy TO learner), and
-- maintenance jobs that must see everything use a role with BYPASSRLS.

-- -----------------------------------------------------------------------------
-- 4.5 The leaky view
-- A view reads its tables with the view OWNER's privileges, and here the owner bypasses RLS.
-- -----------------------------------------------------------------------------
CREATE VIEW mkt.daily_sales AS
SELECT seller_id,
       (created_at AT TIME ZONE 'UTC')::date AS day,
       COUNT(*)    AS orders,
       SUM(amount) AS revenue
FROM   mkt.orders
GROUP  BY 1, 2;
GRANT SELECT ON mkt.daily_sales TO shop_app;

SET ROLE shop_app;
SET app.seller_id = '2';
SELECT seller_id, SUM(orders) FROM mkt.daily_sales GROUP BY 1 ORDER BY 1;   -- all 3 sellers: a leak
RESET ROLE;

ALTER VIEW mkt.daily_sales SET (security_invoker = true);              -- PostgreSQL 15+

SET ROLE shop_app;
SET app.seller_id = '2';
SELECT seller_id, SUM(orders) FROM mkt.daily_sales GROUP BY 1 ORDER BY 1;   -- seller 2 only
RESET app.seller_id;
RESET ROLE;

-- Every view over an RLS table should be security_invoker. Find the ones that are not:
SELECT v.oid::regclass AS view
FROM   pg_class v
WHERE  v.relkind = 'v'
  AND  v.relnamespace = 'mkt'::regnamespace
  AND  NOT COALESCE('security_invoker=true' = ANY (v.reloptions), false);

-- -----------------------------------------------------------------------------
-- 4.6 Setting the tenant safely with a connection pool
-- With a pool (PgBouncer in transaction mode, or the application's own pool), the next transaction
-- on this connection may belong to another seller. SET (session level) would leak the tenant into
-- it. SET LOCAL, or set_config(..., true), lasts until the end of the transaction only.
-- -----------------------------------------------------------------------------
SET ROLE shop_app;
BEGIN;
SELECT set_config('app.seller_id', '3', true);                         -- same as SET LOCAL; takes a parameter
SELECT COUNT(*) FROM mkt.orders;                                       -- 10000 (seller 3)
COMMIT;
SELECT COUNT(*) AS next_transaction FROM mkt.orders;                   -- 0: nothing leaked
RESET ROLE;
-- The application must never let a user influence app.seller_id. An SQL injection could run
-- set_config itself, so RLS is a second line of defence behind parameterised queries, not a
-- replacement for them.

-- -----------------------------------------------------------------------------
-- 4.7 RLS and performance
-- The policy is just another predicate. A tenant's dashboard query needs an index that starts with
-- the tenant column.
-- -----------------------------------------------------------------------------
SET ROLE shop_app;
SET app.seller_id = '2';
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT order_id, amount, status
FROM   mkt.orders
WHERE  created_at >= '2024-12-01'
ORDER  BY created_at DESC
LIMIT  20;
-- Seq Scan on orders, Filter: (created_at >= ...) AND (seller_id = (NULLIF(current_setting(...))))
-- Buffers: shared hit=284, 1.6 ms
RESET ROLE;

CREATE INDEX orders_seller_created_idx ON mkt.orders (seller_id, created_at);

SET ROLE shop_app;
SET app.seller_id = '2';
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT order_id, amount, status
FROM   mkt.orders
WHERE  created_at >= '2024-12-01'
ORDER  BY created_at DESC
LIMIT  20;
-- Index Scan Backward using orders_seller_created_idx
--   Index Cond: ((seller_id = ...) AND (created_at >= ...)), Buffers: 4, 0.05 ms
RESET app.seller_id;
RESET ROLE;

-- The policies, as the catalog sees them:
SELECT tablename, policyname, roles, cmd, qual, with_check FROM pg_policies WHERE schemaname = 'mkt';

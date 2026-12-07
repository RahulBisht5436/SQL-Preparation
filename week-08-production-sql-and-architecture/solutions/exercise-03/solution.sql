-- =============================================================================
-- Week 08 - Exercise 3: Roles, least privilege and SQL injection
-- Part A runs on ShopSphere (auto-checked). Part B runs on mkt: rebuild it with setup.sql first, then
-- run this file in one psql session as the learner. Statements that fail ON PURPOSE (to prove a
-- privilege is missing) are left in, marked "expected error"; psql reports them and carries on.
--
-- The lab provides two roles that cannot log in: shop_app (the application) and shop_analyst (the
-- reporting team). The learner is a member of both, so SET ROLE switches to them, and they hold only
-- what the learner grants them.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 3.1 Who can connect, and who is a member of what
-- pg_roles hides passwords (pg_authid, superuser only, has them). pg_auth_members links members to
-- the roles they belong to. Roles starting with pg_ are PostgreSQL's predefined roles.
-- Expected: 4 rows: learner (login, member of shop_analyst and shop_app), postgres (login,
-- superuser), shop_analyst and shop_app (no login).
-- -----------------------------------------------------------------------------
-- @check 3.1 columns=rolname,can_login,is_superuser,member_of order=rolname
SELECT r.rolname,
       r.rolcanlogin AS can_login,
       r.rolsuper    AS is_superuser,
       ARRAY(SELECT g.rolname
             FROM   pg_auth_members m
             JOIN   pg_roles g ON g.oid = m.roleid
             WHERE  m.member = r.oid
             ORDER  BY g.rolname) AS member_of
FROM   pg_roles r
WHERE  r.rolname !~ '^pg_'
ORDER  BY r.rolname;

-- -----------------------------------------------------------------------------
-- 3.2 Privilege audit of ShopSphere's tables
-- has_table_privilege answers for a role, including privileges it gets through PUBLIC or through
-- roles it is a member of. relkind r = table, p = partitioned table, v = view, m = materialised view.
-- Expected (original data): 9 rows, owned by learner; neither practice role can read or write any.
-- -----------------------------------------------------------------------------
-- @check 3.2 columns=table_name,owner,analyst_can_read,app_can_insert order=table_name
SELECT c.relname                                         AS table_name,
       pg_get_userbyid(c.relowner)                       AS owner,
       has_table_privilege('shop_analyst', c.oid, 'SELECT') AS analyst_can_read,
       has_table_privilege('shop_app', c.oid, 'INSERT')     AS app_can_insert
FROM   pg_class c
WHERE  c.relnamespace = 'public'::regnamespace
  AND  c.relkind IN ('r', 'p', 'v', 'm')
ORDER  BY c.relname;


-- =============================================================================
-- Part B, in mkt
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 3.3 The application role: exactly what the checkout and the seller tools need
-- The app reads listings, customers (to ship) and orders; places orders; changes order status and
-- listing price, stock and visibility. It never deletes, never sees seller bank details, and cannot
-- change an order's amount after the fact.
-- -----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA mkt TO shop_app;
GRANT SELECT ON mkt.listings, mkt.customers, mkt.orders TO shop_app;
GRANT SELECT (seller_id, name, commission_rate) ON mkt.sellers TO shop_app;   -- not payout_iban
GRANT INSERT ON mkt.orders TO shop_app;
GRANT UPDATE (status) ON mkt.orders TO shop_app;
GRANT UPDATE (price, stock, is_active) ON mkt.listings TO shop_app;

SET ROLE shop_app;
SELECT current_user;                                                        -- shop_app
SELECT seller_id, name FROM mkt.sellers ORDER BY seller_id LIMIT 1;         -- allowed
SELECT * FROM mkt.sellers;                                                  -- expected error: permission denied for table sellers
UPDATE mkt.orders SET status = 'delivered' WHERE order_id = 29950;          -- allowed: UPDATE 1
UPDATE mkt.orders SET amount = 0 WHERE order_id = 29950;                    -- expected error: permission denied for table orders
DELETE FROM mkt.orders WHERE order_id = 29950;                              -- expected error: permission denied for table orders
CREATE TABLE mkt.scratch (id int);                                          -- expected error: permission denied for schema mkt
RESET ROLE;

-- What the app can do, from the catalog (column privileges show in column_privileges):
SELECT table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privileges
FROM   information_schema.role_table_grants
WHERE  grantee = 'shop_app' AND table_schema = 'mkt'
GROUP  BY table_name
ORDER  BY table_name;

-- -----------------------------------------------------------------------------
-- 3.4 The analyst role: reporting views only, no personal or financial data
-- Reporting objects live in their own schema. The analyst has USAGE on mkt_reporting and nothing on
-- mkt: a view runs with its owner's privileges, so the analyst reads through it without any access to
-- the base tables. The view leaves out names, emails, phones and bank details; the city stays,
-- for regional reports.
-- -----------------------------------------------------------------------------
CREATE SCHEMA mkt_reporting;
GRANT USAGE ON SCHEMA mkt_reporting TO shop_analyst;

CREATE VIEW mkt_reporting.orders_report AS
SELECT o.order_id,
       o.created_at,
       s.name   AS seller,
       l.title  AS listing,
       c.city,
       o.qty,
       o.amount,
       o.status
FROM   mkt.orders o
JOIN   mkt.sellers   s USING (seller_id)
JOIN   mkt.listings  l USING (listing_id)
JOIN   mkt.customers c USING (customer_id);

GRANT SELECT ON mkt_reporting.orders_report TO shop_analyst;

SET ROLE shop_analyst;
SELECT COUNT(*), SUM(amount) FROM mkt_reporting.orders_report;   -- 30000 | 58075000.00
SELECT * FROM mkt.customers LIMIT 1;                             -- expected error: permission denied for schema mkt
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 3.5 Default privileges: secure by default for objects created later
-- (a) Every new reporting view is readable by analysts, without a GRANT per view.
-- (b) New functions are NOT executable by everyone. PostgreSQL grants EXECUTE on every new function
--     to PUBLIC. A per-schema default can only ADD privileges, so revoking from PUBLIC must be a
--     global default (for objects this role creates, in any schema).
-- -----------------------------------------------------------------------------
ALTER DEFAULT PRIVILEGES IN SCHEMA mkt_reporting GRANT SELECT ON TABLES TO shop_analyst;
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

CREATE VIEW mkt_reporting.seller_revenue AS
SELECT seller, date_trunc('month', created_at AT TIME ZONE 'UTC')::date AS month, SUM(amount) AS revenue
FROM   mkt_reporting.orders_report
WHERE  status = 'delivered'
GROUP  BY 1, 2;

SELECT has_table_privilege('shop_analyst', 'mkt_reporting.seller_revenue', 'SELECT');   -- true, no GRANT needed

SELECT defaclrole::regrole AS creator, defaclnamespace::regnamespace AS in_schema,
       defaclobjtype AS object_type, defaclacl AS grants
FROM   pg_default_acl;
-- learner | mkt_reporting | r | {shop_analyst=r/learner}
-- learner | -             | f | {learner=X/learner}       <- PUBLIC no longer gets EXECUTE

-- -----------------------------------------------------------------------------
-- 3.6 SQL injection in dynamic SQL
-- A search function for analysts. SECURITY DEFINER, so analysts can search listings without
-- SELECT on mkt. Building SQL by concatenating input makes the input part of the code.
-- -----------------------------------------------------------------------------
CREATE FUNCTION mkt_reporting.search_listings_unsafe(p_term text, p_sort text DEFAULT 'price')
RETURNS TABLE (listing_id integer, title text, price numeric)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    RETURN QUERY EXECUTE
        'SELECT listing_id, title, price FROM mkt.listings WHERE is_active AND title ILIKE ''%'
        || p_term || '%'' ORDER BY ' || p_sort;
END;
$$;
GRANT EXECUTE ON FUNCTION mkt_reporting.search_listings_unsafe(text, text) TO shop_analyst;

SET ROLE shop_analyst;
SELECT * FROM mkt_reporting.search_listings_unsafe('tea');           -- 2 rows, as intended
-- The attack: close the quote, UNION in anything the function's owner can read, comment out the rest.
SELECT * FROM mkt_reporting.search_listings_unsafe(
    $x$zzz' UNION ALL SELECT seller_id, name || ': ' || payout_iban, commission_rate FROM mkt.sellers --$x$);
-- 1 | Lotus Electronics: IN12LOTS0000000000000001 | 0.080      <- every seller's bank account
-- 2 | Chai and Co: IN34CHAI0000000000000002       | 0.120
-- 3 | Kitab Ghar: IN56KITB0000000000000003        | 0.150
RESET ROLE;

-- Worse, with EXECUTE (not RETURN QUERY EXECUTE), a second statement can be stacked on. The demo
-- redirects a seller's payouts, then puts the real account back:
CREATE FUNCTION mkt_reporting.rename_listing_unsafe(p_id integer, p_title text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    EXECUTE 'UPDATE mkt.listings SET title = ''' || p_title || ''' WHERE listing_id = ' || p_id;
END;
$$;
GRANT EXECUTE ON FUNCTION mkt_reporting.rename_listing_unsafe(integer, text) TO shop_analyst;

SET ROLE shop_analyst;
SELECT mkt_reporting.rename_listing_unsafe(1,
    $x$x' WHERE false; UPDATE mkt.sellers SET payout_iban = 'ATTACKER-IBAN' WHERE seller_id = 1; --$x$);
RESET ROLE;
SELECT seller_id, payout_iban FROM mkt.sellers WHERE seller_id = 1;     -- ATTACKER-IBAN
UPDATE mkt.sellers SET payout_iban = 'IN12LOTS0000000000000001' WHERE seller_id = 1;
DROP FUNCTION mkt_reporting.rename_listing_unsafe(integer, text);

-- The fix:
-- - values are never part of the SQL text: they are passed as parameters (USING $1);
-- - identifiers that must vary (the sort column) come from an allowlist, quoted with format('%I');
-- - LIKE wildcards in the search term are escaped, so '%' searches for a percent sign;
-- - EXECUTE is granted to the roles that need it, after revoking it from PUBLIC.
-- With no dynamic part at all, plain static SQL (RETURN QUERY SELECT ... WHERE title ILIKE ...) is
-- simpler still; dynamic SQL is here only because of the sort column.
CREATE FUNCTION mkt_reporting.search_listings(p_term text, p_sort text DEFAULT 'price')
RETURNS TABLE (listing_id integer, title text, price numeric)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    IF p_sort NOT IN ('price', 'title', 'listing_id') THEN
        RAISE EXCEPTION 'unsupported sort column: %', p_sort USING ERRCODE = '22023';
    END IF;
    RETURN QUERY EXECUTE format(
        'SELECT l.listing_id, l.title, l.price FROM mkt.listings l
         WHERE l.is_active AND l.title ILIKE $1 ORDER BY l.%I', p_sort)
    USING '%' || replace(replace(replace(p_term, '\', '\\'), '%', '\%'), '_', '\_') || '%';
END;
$$;
REVOKE EXECUTE ON FUNCTION mkt_reporting.search_listings(text, text) FROM PUBLIC;   -- (3.5 made this the default)
GRANT EXECUTE ON FUNCTION mkt_reporting.search_listings(text, text) TO shop_analyst;

SET ROLE shop_analyst;
SELECT * FROM mkt_reporting.search_listings('tea');                                -- the same 2 rows
SELECT * FROM mkt_reporting.search_listings(
    $x$zzz' UNION ALL SELECT seller_id, name || ': ' || payout_iban, commission_rate FROM mkt.sellers --$x$);
                                                                                   -- 0 rows: just an odd search term
SELECT * FROM mkt_reporting.search_listings('tea', 'price; DROP TABLE mkt.orders'); -- expected error: unsupported sort column
SELECT COUNT(*) FROM mkt_reporting.search_listings('%');                          -- 0: no title contains a '%'
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 3.7 Who can execute what
-- Both functions were created after 3.5's default, so only the roles granted EXECUTE can run them.
-- Without 3.5, proacl would be NULL (the built-in default: PUBLIC may execute) and shop_app, which
-- was never granted anything on it, could run search_listings_unsafe.
-- -----------------------------------------------------------------------------
SELECT p.oid::regprocedure AS function,
       p.prosecdef         AS security_definer,
       p.proconfig         AS settings,
       has_function_privilege('shop_app', p.oid, 'EXECUTE') AS app_can_execute,
       p.proacl            AS acl
FROM   pg_proc p
WHERE  p.pronamespace = 'mkt_reporting'::regnamespace
ORDER  BY 1;
-- search_listings_unsafe(text,text) | t | {search_path=pg_catalog, pg_temp} | f | {learner=X/learner,shop_analyst=X/learner}
-- search_listings(text,text)        | t | {search_path=pg_catalog, pg_temp} | f | {learner=X/learner,shop_analyst=X/learner}
-- Restricting EXECUTE limits who can attack, not whether the function is exploitable: shop_analyst
-- can still read every IBAN through the unsafe one. Only the rewrite fixes that.

DROP FUNCTION mkt_reporting.search_listings_unsafe(text, text);

-- The audit every database deserves: SECURITY DEFINER functions that anyone may call, or that do not
-- pin their search_path.
SELECT p.oid::regprocedure AS function,
       has_function_privilege('public', p.oid, 'EXECUTE') AS public_can_execute,
       p.proconfig IS NULL OR NOT EXISTS (SELECT 1 FROM unnest(p.proconfig) AS s(setting)
                                          WHERE s.setting LIKE 'search_path=%') AS search_path_not_pinned
FROM   pg_proc p
WHERE  p.prosecdef
  AND  p.pronamespace NOT IN ('pg_catalog'::regnamespace, 'information_schema'::regnamespace);

-- =============================================================================
-- Week 08 - Exercise 7: automated checks for schema "market"
-- Every check is an ASSERT: the script stops at the first failure and prints which one. It runs in a
-- single transaction that is rolled back, so it can be run any number of times without changing data.
--   Get-Content week-08-production-sql-and-architecture/solutions/exercise-07/checks.sql -Raw | docker exec -i sql-practice-db psql -v ON_ERROR_STOP=1 -U learner -d sql_practice
-- Expected: one "ok" line per check, then ROLLBACK.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = notice;
BEGIN;

-- Facts computed as the owner (who bypasses RLS), compared below with what each role can see.
CREATE TEMP TABLE expected ON COMMIT DROP AS
SELECT (SELECT COUNT(*) FROM market.orders WHERE seller_id = 2)   AS seller2_orders,
       (SELECT COUNT(*) FROM market.listings WHERE seller_id = 2) AS seller2_listings;
GRANT SELECT ON expected TO shop_app;

-- --- Structure ---------------------------------------------------------------
DO $$
BEGIN
    ASSERT (SELECT market.ensure_partitions(date '2024-01-01')) = 0,
           'ensure_partitions is not idempotent';
    ASSERT to_regclass(format('market.orders_%s',
                              to_char(date_trunc('month', now()) + interval '3 months', 'YYYY_MM'))) IS NOT NULL,
           'partition for three months ahead is missing';
    ASSERT NOT EXISTS (SELECT 1 FROM pg_inherits i JOIN pg_class c ON c.oid = i.inhrelid
                       WHERE i.inhparent = 'market.orders'::regclass
                         AND pg_get_expr(c.relpartbound, c.oid) = 'DEFAULT'),
           'unexpected default partition';
    RAISE NOTICE 'ok: partitions exist ahead of time, no default partition, maintenance is idempotent';
END $$;

-- --- Tenant isolation, as the application ------------------------------------
SET LOCAL ROLE shop_app;

DO $$
BEGIN
    ASSERT (SELECT COUNT(*) FROM market.orders) = 0, 'orders visible without a tenant';
    ASSERT (SELECT COUNT(*) FROM market.listings) = 0, 'listings visible without a tenant';
    RAISE NOTICE 'ok: no tenant set, no rows (fails closed)';
END $$;

SELECT set_config('app.seller_id', '2', true);

DO $$
BEGIN
    ASSERT (SELECT COUNT(*) FROM market.orders) = (SELECT seller2_orders FROM expected),
           'seller 2 does not see exactly its own orders';
    ASSERT NOT EXISTS (SELECT 1 FROM market.orders WHERE seller_id <> 2), 'another seller''s order is visible';
    ASSERT (SELECT COUNT(*) FROM market.listings) = (SELECT seller2_listings FROM expected),
           'seller 2 does not see exactly its own listings';
    RAISE NOTICE 'ok: seller 2 sees exactly its own orders and listings';
END $$;

DO $$
BEGIN
    BEGIN
        INSERT INTO market.orders (seller_id, customer_id, listing_id, qty, unit_price, status)
        VALUES (3, 1, 3, 1, 10, 'placed');
        ASSERT false, 'inserted an order for another seller';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;                                                     -- new row violates row-level security policy
    END;
    BEGIN
        PERFORM * FROM market.orders_2024_03 LIMIT 1;
        ASSERT false, 'a partition is readable directly, bypassing the parent''s policies';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;
    BEGIN
        PERFORM payout_iban FROM market.sellers LIMIT 1;
        ASSERT false, 'payout_iban is readable by the application';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;
    BEGIN
        PERFORM * FROM market.price_history LIMIT 1;
        ASSERT false, 'the audit table is readable by the application';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;
    RAISE NOTICE 'ok: cannot write other tenants'' rows, read partitions directly, payout data or the audit table';
END $$;

-- --- Idempotent order placement ----------------------------------------------
-- Listing 2 belongs to seller 2 (listings are assigned round-robin to the 20 sellers).
DO $$
DECLARE
    k      uuid := '00000000-0000-4000-8000-000000000001';
    first  market.order_result;
    again  market.order_result;
    stock_before integer;
BEGIN
    SELECT stock INTO stock_before FROM market.listings WHERE listing_id = 2;

    first := market.place_order(42, 2, 3, k);
    again := market.place_order(42, 2, 3, k);
    ASSERT first.outcome = 'created' AND NOT first.replayed, 'first call did not create an order';
    ASSERT again.order_id = first.order_id AND again.replayed, 'retry did not return the original order';
    ASSERT (SELECT COUNT(*) FROM market.orders WHERE order_id = first.order_id) = 1, 'duplicate order';
    ASSERT (SELECT stock FROM market.listings WHERE listing_id = 2) = stock_before - 3, 'stock decremented twice';

    BEGIN
        PERFORM market.place_order(42, 2, 5, k);                  -- same key, different quantity
        ASSERT false, 'a reused key with a different request was accepted';
    EXCEPTION WHEN unique_violation THEN
        NULL;
    END;
    BEGIN
        PERFORM market.place_order(42, 2, 0, gen_random_uuid());
        ASSERT false, 'quantity 0 was accepted';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;
    RAISE NOTICE 'ok: a retried request returns the original order; a reused key or a bad quantity is rejected';
END $$;

DO $$
DECLARE
    r market.order_result;
BEGIN
    UPDATE market.listings SET stock = 1 WHERE listing_id = 22;  -- seller 2's listing
    r := market.place_order(7, 22, 2, gen_random_uuid());
    ASSERT r.outcome = 'out_of_stock' AND r.order_id IS NULL, 'oversold listing 22';
    ASSERT (SELECT stock FROM market.listings WHERE listing_id = 22) = 1, 'stock changed on a failed order';

    r := market.place_order(7, 3, 1, gen_random_uuid());         -- listing 3 belongs to seller 3
    ASSERT r.outcome = 'out_of_stock' AND r.order_id IS NULL, 'sold another seller''s listing';
    RAISE NOTICE 'ok: cannot oversell, cannot sell another seller''s listing';
END $$;

-- --- Audit -------------------------------------------------------------------
UPDATE market.listings SET price = price + 10 WHERE listing_id = 2;
RESET ROLE;

DO $$
BEGIN
    ASSERT (SELECT COUNT(*) FROM market.price_history
            WHERE listing_id = 2 AND new_price = old_price + 10 AND seller_ctx = '2'
              AND changed_by = session_user) = 1,
           'price change was not audited with who and which tenant';
    RAISE NOTICE 'ok: price change audited (changed_by %, tenant 2), written by a SECURITY DEFINER trigger', session_user;
END $$;

-- --- Reporting role ----------------------------------------------------------
SET LOCAL ROLE shop_analyst;
DO $$
BEGIN
    ASSERT (SELECT COUNT(*) FROM market.fact_daily_sales) > 0, 'analyst cannot read the fact table';
    BEGIN
        PERFORM * FROM market.orders LIMIT 1;
        ASSERT false, 'analyst can read live orders';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;
    BEGIN
        PERFORM * FROM market.customers LIMIT 1;
        ASSERT false, 'analyst can read customer data';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;
    RAISE NOTICE 'ok: analyst reads the star schema only, not live orders or customers';
END $$;
RESET ROLE;

-- --- Consistency of the reporting copy ---------------------------------------
DO $$
BEGIN
    ASSERT (SELECT SUM(revenue) FROM market.fact_daily_sales WHERE date_key < date '2025-01-01')
         = (SELECT SUM(amount) FROM market.orders
            WHERE status IN ('placed', 'delivered') AND created_at < timestamptz '2025-01-01 00:00+00'),
           'fact_daily_sales disagrees with orders for 2024';
    RAISE NOTICE 'ok: the fact table matches the orders it was built from';
END $$;

ROLLBACK;

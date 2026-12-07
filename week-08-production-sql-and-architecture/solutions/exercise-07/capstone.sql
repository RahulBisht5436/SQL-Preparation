-- =============================================================================
-- Week 08 - Exercise 7: Capstone build script for schema "market"
-- A small but production-shaped marketplace database. Re-runnable: it drops and rebuilds "market".
-- Run it as the learner in one psql session:
--   Get-Content week-08-production-sql-and-architecture/solutions/exercise-07/capstone.sql -Raw | docker exec -i sql-practice-db psql -v ON_ERROR_STOP=1 -U learner -d sql_practice
-- Then run checks.sql (assertions) and the load test in solution.sql. The decisions are in adr.md.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

DROP SCHEMA IF EXISTS market CASCADE;
CREATE SCHEMA market;

-- -----------------------------------------------------------------------------
-- 1. Reference tables
-- -----------------------------------------------------------------------------
CREATE TABLE market.sellers (
    seller_id        integer       PRIMARY KEY,
    name             text          NOT NULL UNIQUE,
    commission_rate  numeric(4,3)  NOT NULL CHECK (commission_rate BETWEEN 0 AND 0.5),
    payout_iban      text          NOT NULL,                  -- never granted to the application
    joined_on        date          NOT NULL
);

CREATE TABLE market.customers (
    customer_id  bigint  PRIMARY KEY,
    full_name    text    NOT NULL,
    email        text    NOT NULL UNIQUE,
    city         text    NOT NULL
);

CREATE TABLE market.listings (
    listing_id  bigint         PRIMARY KEY,
    seller_id   integer        NOT NULL REFERENCES market.sellers,
    title       text           NOT NULL,
    price       numeric(10,2)  NOT NULL CHECK (price > 0),
    stock       integer        NOT NULL CHECK (stock >= 0),   -- the last line of defence against overselling
    is_active   boolean        NOT NULL DEFAULT true,
    updated_at  timestamptz    NOT NULL DEFAULT now()
);
CREATE INDEX listings_seller_idx ON market.listings (seller_id);

-- -----------------------------------------------------------------------------
-- 2. Orders: range-partitioned by month (ADR decision 1)
-- The primary key must contain the partition key, so global uniqueness of order_id comes from the
-- identity sequence, and idempotency lives in its own unpartitioned table (section 3).
-- -----------------------------------------------------------------------------
CREATE TABLE market.orders (
    order_id     bigint         GENERATED ALWAYS AS IDENTITY,
    seller_id    integer        NOT NULL REFERENCES market.sellers,
    customer_id  bigint         NOT NULL REFERENCES market.customers,
    listing_id   bigint         NOT NULL REFERENCES market.listings,
    qty          integer        NOT NULL CHECK (qty BETWEEN 1 AND 100),
    unit_price   numeric(10,2)  NOT NULL,
    amount       numeric(12,2)  GENERATED ALWAYS AS (qty * unit_price) STORED,
    status       text           NOT NULL CHECK (status IN ('placed', 'delivered', 'cancelled', 'refunded')),
    created_at   timestamptz    NOT NULL DEFAULT now(),
    PRIMARY KEY (order_id, created_at)
) PARTITION BY RANGE (created_at);

-- Creates any missing monthly partition from p_from to p_months_ahead months after the current month.
-- Idempotent: schedule it daily (cron, pg_cron). There is deliberately no default partition: a missing
-- month makes inserts fail loudly instead of silently filling a default (ADR decision 1).
CREATE FUNCTION market.ensure_partitions(p_from date, p_months_ahead integer DEFAULT 3)
RETURNS integer
LANGUAGE plpgsql
AS $$
DECLARE
    m        date;
    part     text;
    created  integer := 0;
BEGIN
    FOR m IN
        SELECT generate_series(date_trunc('month', p_from),
                               date_trunc('month', now() AT TIME ZONE 'UTC') + make_interval(months => p_months_ahead),
                               interval '1 month')::date
    LOOP
        part := 'orders_' || to_char(m, 'YYYY_MM');
        IF to_regclass(format('market.%I', part)) IS NULL THEN
            EXECUTE format('CREATE TABLE market.%I PARTITION OF market.orders FOR VALUES FROM (%L) TO (%L)',
                           part, m::timestamp AT TIME ZONE 'UTC',
                           (m + interval '1 month')::timestamp AT TIME ZONE 'UTC');
            created := created + 1;
        END IF;
    END LOOP;
    RETURN created;
END;
$$;

SELECT market.ensure_partitions(date '2024-01-01') AS partitions_created;

-- -----------------------------------------------------------------------------
-- 3. Idempotent order placement (ADR decision 3)
-- One row per (seller, client-supplied key). The primary key serialises concurrent retries of the
-- same request: the second INSERT waits for the first transaction, then finds the row.
-- -----------------------------------------------------------------------------
CREATE TABLE market.order_requests (
    seller_id        integer      NOT NULL REFERENCES market.sellers,
    idempotency_key  uuid         NOT NULL,
    customer_id      bigint       NOT NULL,
    listing_id       bigint       NOT NULL,
    qty              integer      NOT NULL,
    outcome          text         CHECK (outcome IN ('created', 'out_of_stock')),
    order_id         bigint,
    created_at       timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (seller_id, idempotency_key)
);

CREATE TYPE market.order_result AS (order_id bigint, outcome text, replayed boolean);

-- SECURITY INVOKER (the default): runs with the caller's privileges, so row-level security applies.
CREATE FUNCTION market.place_order(p_customer_id     bigint,
                                   p_listing_id      bigint,
                                   p_qty             integer,
                                   p_idempotency_key uuid)
RETURNS market.order_result
LANGUAGE plpgsql
AS $$
DECLARE
    v_seller  integer := NULLIF(current_setting('app.seller_id', true), '')::integer;
    v_now     timestamptz := now();
    v_price   numeric(10,2);
    v_req     market.order_requests;
    v_result  market.order_result;
BEGIN
    IF v_seller IS NULL THEN
        RAISE EXCEPTION 'app.seller_id is not set' USING ERRCODE = 'insufficient_privilege';
    END IF;
    IF p_idempotency_key IS NULL OR p_customer_id IS NULL OR p_listing_id IS NULL THEN
        RAISE EXCEPTION 'customer, listing and idempotency key are required' USING ERRCODE = 'null_value_not_allowed';
    END IF;
    IF p_qty IS NULL OR p_qty NOT BETWEEN 1 AND 100 THEN
        RAISE EXCEPTION 'quantity must be between 1 and 100, got %', p_qty USING ERRCODE = 'check_violation';
    END IF;

    INSERT INTO market.order_requests (seller_id, idempotency_key, customer_id, listing_id, qty, created_at)
    VALUES (v_seller, p_idempotency_key, p_customer_id, p_listing_id, p_qty, v_now)
    ON CONFLICT (seller_id, idempotency_key) DO NOTHING;

    IF NOT FOUND THEN
        -- A retry. Return the original outcome, but only for the same request.
        SELECT * INTO v_req
        FROM   market.order_requests
        WHERE  seller_id = v_seller AND idempotency_key = p_idempotency_key;

        IF (v_req.customer_id, v_req.listing_id, v_req.qty) IS DISTINCT FROM (p_customer_id, p_listing_id, p_qty) THEN
            RAISE EXCEPTION 'idempotency key % was already used for a different request', p_idempotency_key
                USING ERRCODE = 'unique_violation';
        END IF;
        v_result := (v_req.order_id, v_req.outcome, true);
        RETURN v_result;
    END IF;

    -- Atomic check-and-decrement (Week 07): no read-then-write race, no oversell.
    UPDATE market.listings
    SET    stock = stock - p_qty, updated_at = v_now
    WHERE  listing_id = p_listing_id
      AND  seller_id  = v_seller                 -- also enforced by RLS; explicit for the owner and for clarity
      AND  is_active
      AND  stock >= p_qty
    RETURNING price INTO v_price;

    IF NOT FOUND THEN
        v_result := (NULL, 'out_of_stock', false);
    ELSE
        INSERT INTO market.orders (seller_id, customer_id, listing_id, qty, unit_price, status, created_at)
        VALUES (v_seller, p_customer_id, p_listing_id, p_qty, v_price, 'placed', v_now)
        RETURNING order_id INTO v_result.order_id;
        v_result.outcome  := 'created';
        v_result.replayed := false;
    END IF;

    UPDATE market.order_requests
    SET    outcome = v_result.outcome, order_id = v_result.order_id
    WHERE  seller_id = v_seller AND idempotency_key = p_idempotency_key;

    RETURN v_result;
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. Audit of price changes (ADR decision 5)
-- Prices matter for disputes; stock changes on every order and is reconstructable from orders.
-- -----------------------------------------------------------------------------
CREATE TABLE market.price_history (
    change_id   bigint         GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    listing_id  bigint         NOT NULL,
    old_price   numeric(10,2)  NOT NULL,
    new_price   numeric(10,2)  NOT NULL,
    changed_by  text           NOT NULL,
    seller_ctx  text,
    changed_at  timestamptz    NOT NULL DEFAULT now()
);

-- SECURITY DEFINER so the application can write audit rows without any privilege on the audit table.
-- Pinned search_path: a definer function must not resolve names through the caller's path.
CREATE FUNCTION market.log_price_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    INSERT INTO market.price_history (listing_id, old_price, new_price, changed_by, seller_ctx)
    VALUES (NEW.listing_id, OLD.price, NEW.price, session_user,
            NULLIF(current_setting('app.seller_id', true), ''));
    RETURN NULL;
END;
$$;

CREATE TRIGGER listings_price_audit
    AFTER UPDATE OF price ON market.listings
    FOR EACH ROW
    WHEN (OLD.price IS DISTINCT FROM NEW.price)
    EXECUTE FUNCTION market.log_price_change();

-- -----------------------------------------------------------------------------
-- 5. Data: 20 sellers, 5,000 customers, 400 listings, 300,000 orders across 2024 (bulk backfill)
-- The backfill writes orders directly; live traffic goes through place_order.
-- -----------------------------------------------------------------------------
INSERT INTO market.sellers
SELECT s,
       'Seller ' || lpad(s::text, 2, '0'),
       0.050 + (s % 6) * 0.020,
       'IN' || lpad((s * 7)::text, 2, '0') || 'MKTX' || lpad(s::text, 16, '0'),
       date '2023-01-01' + s * 9
FROM   generate_series(1, 20) s;

INSERT INTO market.customers
SELECT c,
       'Customer ' || c,
       'customer' || c || '@example.com',
       (ARRAY['Mumbai', 'Delhi', 'Bengaluru', 'Pune', 'Chennai', 'Kolkata', 'Jaipur', 'Hyderabad'])[1 + c % 8]
FROM   generate_series(1, 5000) c;

INSERT INTO market.listings (listing_id, seller_id, title, price, stock, updated_at)
SELECT l,
       1 + (l - 1) % 20,
       'Item ' || l,
       100 + (l * 37) % 4900,
       1000,
       timestamptz '2024-01-01 00:00+00'
FROM   generate_series(1, 400) l;

INSERT INTO market.orders (seller_id, customer_id, listing_id, qty, unit_price, status, created_at)
SELECT l.seller_id,
       1 + (n::bigint * 7919) % 5000,
       l.listing_id,
       1 + n % 3,
       l.price,
       CASE WHEN n % 25 = 0 THEN 'cancelled' WHEN n % 40 = 1 THEN 'refunded' ELSE 'delivered' END,
       timestamptz '2024-01-01 00:00+00' + n * interval '105 seconds'
FROM   generate_series(1, 300000) n
JOIN   market.listings l ON l.listing_id = 1 + (n * 13) % 400;

-- Indexes after the bulk load (faster than maintaining them row by row). Both lead with the tenant.
CREATE INDEX orders_seller_created_idx   ON market.orders (seller_id, created_at) INCLUDE (amount, status);
CREATE INDEX orders_customer_created_idx ON market.orders (customer_id, created_at DESC);

-- -----------------------------------------------------------------------------
-- 6. Reporting: a small star schema (ADR decision 4)
-- fact_daily_sales is a materialized view refreshed CONCURRENTLY on a schedule; dashboards read it,
-- never the live orders table. It holds every seller: it is for internal analysts only.
-- -----------------------------------------------------------------------------
CREATE TABLE market.dim_date AS
SELECT d::date                               AS date_key,
       extract(year FROM d)::integer         AS year,
       extract(quarter FROM d)::integer      AS quarter,
       to_char(d, 'YYYY-MM')                 AS month,
       extract(isodow FROM d)::integer       AS iso_dow,
       to_char(d, 'Dy')                      AS day_name,
       extract(isodow FROM d) IN (6, 7)      AS is_weekend
FROM   generate_series(date '2024-01-01', date '2027-12-31', interval '1 day') d;
ALTER TABLE market.dim_date ADD PRIMARY KEY (date_key);

CREATE VIEW market.dim_seller AS
SELECT seller_id, name, commission_rate, joined_on FROM market.sellers;

CREATE MATERIALIZED VIEW market.fact_daily_sales AS
SELECT (o.created_at AT TIME ZONE 'UTC')::date  AS date_key,
       o.seller_id,
       o.listing_id,
       COUNT(*)                                 AS orders,
       SUM(o.qty)                               AS units,
       SUM(o.amount)                            AS revenue
FROM   market.orders o
WHERE  o.status IN ('placed', 'delivered')
GROUP  BY 1, 2, 3;
CREATE UNIQUE INDEX fact_daily_sales_key ON market.fact_daily_sales (date_key, seller_id, listing_id);

-- -----------------------------------------------------------------------------
-- 7. Row-level security (ADR decision 2)
-- Policies are on the partitioned parent. Partitions get no grants, so the application can only reach
-- rows through the parent, where the policies apply.
-- -----------------------------------------------------------------------------
ALTER TABLE market.listings       ENABLE ROW LEVEL SECURITY;
ALTER TABLE market.orders         ENABLE ROW LEVEL SECURITY;
ALTER TABLE market.order_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY seller_isolation ON market.listings
    USING      (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer)
    WITH CHECK (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);
CREATE POLICY seller_isolation ON market.orders
    USING      (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer)
    WITH CHECK (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);
CREATE POLICY seller_isolation ON market.order_requests
    USING      (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer)
    WITH CHECK (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);

-- -----------------------------------------------------------------------------
-- 8. Privileges: least privilege per role (ADR decision 2)
-- shop_app: the web application. shop_analyst: internal reporting. Neither owns anything.
-- -----------------------------------------------------------------------------
REVOKE ALL ON SCHEMA market FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA market FROM PUBLIC;

GRANT USAGE ON SCHEMA market TO shop_app, shop_analyst;

GRANT SELECT (seller_id, name, commission_rate)       ON market.sellers        TO shop_app;
GRANT SELECT (customer_id, full_name, city)           ON market.customers      TO shop_app;
GRANT SELECT, UPDATE (price, stock, is_active, updated_at) ON market.listings  TO shop_app;
GRANT SELECT, INSERT                                  ON market.orders         TO shop_app;
GRANT UPDATE (status)                                 ON market.orders         TO shop_app;
GRANT SELECT, INSERT, UPDATE (outcome, order_id)      ON market.order_requests TO shop_app;
GRANT EXECUTE ON FUNCTION market.place_order(bigint, bigint, integer, uuid)    TO shop_app;

GRANT SELECT ON market.dim_date, market.dim_seller, market.fact_daily_sales    TO shop_analyst;

ANALYZE market.sellers, market.customers, market.listings, market.orders, market.dim_date;
REFRESH MATERIALIZED VIEW market.fact_daily_sales;
ANALYZE market.fact_daily_sales;

SELECT 'market ready' AS status,
       (SELECT COUNT(*) FROM market.orders)                                             AS orders,
       (SELECT COUNT(*) FROM pg_inherits WHERE inhparent = 'market.orders'::regclass)   AS partitions,
       (SELECT SUM(revenue) FROM market.fact_daily_sales)                               AS reported_revenue;

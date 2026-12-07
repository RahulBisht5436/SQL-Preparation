-- =============================================================================
-- Week 08 - Exercise 2: Functions, procedures and triggers
-- Runs on mkt: rebuild it with setup.sql first, then run this file in one psql session as the
-- learner. Task 2.6 ends with a CALL that must run on its own (see the note there); psql sends each
-- statement separately, so running this file with psql works.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 2.1 A function for a business rule: what a seller is paid for a period
-- LANGUAGE sql, STABLE: it reads tables but changes nothing, and returns the same answer for the
-- same arguments within one statement. Half-open date range, like every query since Week 06.
-- -----------------------------------------------------------------------------
CREATE FUNCTION mkt.seller_payout(p_seller integer, p_from date, p_to date)
RETURNS numeric
LANGUAGE sql
STABLE
AS $$
    SELECT COALESCE(ROUND(SUM(o.amount * (1 - s.commission_rate)), 2), 0)
    FROM   mkt.orders o
    JOIN   mkt.sellers s ON s.seller_id = o.seller_id
    WHERE  o.seller_id = p_seller
      AND  o.status = 'delivered'
      AND  o.created_at >= p_from
      AND  o.created_at <  p_to
$$;

SELECT mkt.seller_payout(1, '2024-03-01', '2024-04-01');   -- 2319410.16 (2521098.00 less 8%)
SELECT mkt.seller_payout(9, '2024-03-01', '2024-04-01');   -- 0: unknown seller, not NULL

-- -----------------------------------------------------------------------------
-- 2.2 What a function costs per row
-- Measured on 30,000 orders (warm cache), the same total every time (52117225.00):
--   inline expression                                    8 - 12 ms
--   LANGUAGE sql function (inlined into the query)       8 - 9 ms
--   LANGUAGE plpgsql function                           14 ms
--   plpgsql function that looks up the rate per row     88 - 90 ms  (30,000 hidden queries)
-- -----------------------------------------------------------------------------
CREATE FUNCTION mkt.net_sql(p_amount numeric, p_rate numeric)
RETURNS numeric LANGUAGE sql IMMUTABLE
AS $$ SELECT ROUND(p_amount * (1 - p_rate), 2) $$;

CREATE FUNCTION mkt.net_plpgsql(p_amount numeric, p_rate numeric)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE
AS $$ BEGIN RETURN ROUND(p_amount * (1 - p_rate), 2); END $$;

CREATE FUNCTION mkt.rate_of(p_seller integer)
RETURNS numeric LANGUAGE plpgsql STABLE
AS $$ BEGIN RETURN (SELECT commission_rate FROM mkt.sellers WHERE seller_id = p_seller); END $$;

\timing on
SELECT SUM(ROUND(o.amount * (1 - s.commission_rate), 2))       FROM mkt.orders o JOIN mkt.sellers s USING (seller_id);
SELECT SUM(mkt.net_sql(o.amount, s.commission_rate))            FROM mkt.orders o JOIN mkt.sellers s USING (seller_id);
SELECT SUM(mkt.net_plpgsql(o.amount, s.commission_rate))        FROM mkt.orders o JOIN mkt.sellers s USING (seller_id);
SELECT SUM(mkt.net_plpgsql(o.amount, mkt.rate_of(o.seller_id))) FROM mkt.orders o;
\timing off

-- The SQL function disappears from the plan: the planner inlined its body.
EXPLAIN (VERBOSE, COSTS OFF) SELECT mkt.net_sql(o.amount, 0.1) FROM mkt.orders o LIMIT 1;
--   Output: round((amount * 0.9), 2)

-- -----------------------------------------------------------------------------
-- 2.3 An audit trail: who changed which listing, from what, to what
-- One generic trigger function for any table; the primary key column is the trigger argument.
-- SECURITY DEFINER: it runs as its owner, so roles that change listings need no privilege on
-- audit_log at all (and therefore cannot edit or delete the trail). A SECURITY DEFINER function
-- must pin its search_path, or a caller could make its unqualified names resolve to their objects.
-- -----------------------------------------------------------------------------
CREATE TABLE mkt.audit_log (
    audit_id    bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name  text         NOT NULL,
    operation   text         NOT NULL,
    row_pk      text         NOT NULL,
    old_row     jsonb,
    new_row     jsonb,
    changed_by  text         NOT NULL,
    changed_at  timestamptz  NOT NULL DEFAULT now(),
    txid        bigint       NOT NULL DEFAULT txid_current()
);
CREATE INDEX ON mkt.audit_log (table_name, row_pk);

CREATE FUNCTION mkt.audit_row()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_old jsonb;
    v_new jsonb;
BEGIN
    IF TG_OP <> 'INSERT' THEN v_old := to_jsonb(OLD); END IF;
    IF TG_OP <> 'DELETE' THEN v_new := to_jsonb(NEW); END IF;
    IF TG_OP = 'UPDATE' AND v_old = v_new THEN
        RETURN NULL;                                   -- nothing actually changed
    END IF;
    INSERT INTO mkt.audit_log (table_name, operation, row_pk, old_row, new_row, changed_by)
    VALUES (TG_TABLE_NAME, TG_OP, COALESCE(v_new, v_old) ->> TG_ARGV[0], v_old, v_new,
            -- inside a SECURITY DEFINER function current_user is the owner; session_user is who
            -- connected. The application's end user is not known to the database at all: pass it
            -- with SET LOCAL app.user_id = '...' and record current_setting('app.user_id', true).
            session_user);
    RETURN NULL;                                       -- AFTER trigger: return value is ignored
END;
$$;

CREATE TRIGGER listings_audit
AFTER INSERT OR UPDATE OR DELETE ON mkt.listings
FOR EACH ROW EXECUTE FUNCTION mkt.audit_row('listing_id');

UPDATE mkt.listings SET price = 1399.00 WHERE listing_id = 1;    -- audited
UPDATE mkt.listings SET price = price   WHERE listing_id = 1;    -- no change: not audited
INSERT INTO mkt.listings (listing_id, seller_id, title, price, stock)
VALUES (13, 2, 'Tulsi Green Tea 100g', 350.00, 40);               -- audited
DELETE FROM mkt.listings WHERE listing_id = 13;                   -- audited

SELECT audit_id, operation, row_pk,
       old_row ->> 'price' AS old_price,
       new_row ->> 'price' AS new_price,
       changed_by
FROM   mkt.audit_log
ORDER  BY audit_id;
-- 1 | UPDATE | 1  | 1499.00 | 1399.00 | learner
-- 2 | INSERT | 13 |         | 350.00  | learner
-- 3 | DELETE | 13 | 350.00  |         | learner

-- -----------------------------------------------------------------------------
-- 2.4 updated_at maintained by the database
-- BEFORE trigger: it changes the row before it is written, so no second write is needed.
-- -----------------------------------------------------------------------------
CREATE FUNCTION mkt.touch_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

CREATE TRIGGER listings_touch
BEFORE UPDATE ON mkt.listings
FOR EACH ROW
WHEN (OLD.* IS DISTINCT FROM NEW.*)
EXECUTE FUNCTION mkt.touch_updated_at();

SELECT updated_at FROM mkt.listings WHERE listing_id = 2;
UPDATE mkt.listings SET stock = stock - 1 WHERE listing_id = 2;
SELECT updated_at FROM mkt.listings WHERE listing_id = 2;          -- now()

-- -----------------------------------------------------------------------------
-- 2.5 What a row trigger costs a bulk update (30,000 orders, each run rolled back)
-- Measured (milliseconds, five runs each):
--   no trigger                                                      81 - 89
--   row trigger, nothing changed (the function runs, then skips)   about 270
--   row trigger, every row changed (30,000 audit rows)             468 - 518
--   statement trigger with transition tables (30,000 audit rows)   501 - 748
-- Auditing makes this bulk update about 6 times slower. Writing 30,000 JSON audit rows is most of
-- the cost, so the statement-level version is no faster here; it wins when the per-row work can be
-- collapsed into fewer rows (maintaining a summary, validating a batch).
-- -----------------------------------------------------------------------------
\timing on
BEGIN; UPDATE mkt.orders SET amount = amount + 0.01; ROLLBACK;

CREATE TRIGGER orders_audit
AFTER UPDATE ON mkt.orders
FOR EACH ROW EXECUTE FUNCTION mkt.audit_row('order_id');
BEGIN; UPDATE mkt.orders SET amount = amount + 0.01; ROLLBACK;
DROP TRIGGER orders_audit ON mkt.orders;

-- The statement-level version: one call per statement, with every old and new row as a table.
CREATE FUNCTION mkt.audit_orders_statement()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    INSERT INTO mkt.audit_log (table_name, operation, row_pk, old_row, new_row, changed_by)
    SELECT TG_TABLE_NAME, TG_OP, n.order_id::text, to_jsonb(o), to_jsonb(n), session_user
    FROM   new_rows n
    JOIN   old_rows o ON o.order_id = n.order_id
    WHERE  to_jsonb(o) <> to_jsonb(n);
    RETURN NULL;
END;
$$;

CREATE TRIGGER orders_audit_statement
AFTER UPDATE ON mkt.orders
REFERENCING OLD TABLE AS old_rows NEW TABLE AS new_rows
FOR EACH STATEMENT EXECUTE FUNCTION mkt.audit_orders_statement();
BEGIN; UPDATE mkt.orders SET amount = amount + 0.01; ROLLBACK;
\timing off
-- It stays on mkt.orders, auditing every order update, until you rebuild mkt.

-- -----------------------------------------------------------------------------
-- 2.6 A procedure that commits in batches
-- A function always runs inside its caller's transaction and cannot COMMIT. A procedure called at
-- the top level can, so a long archive job releases its locks and lets VACUUM work after each batch,
-- and a crash loses only the current batch.
-- Restrictions (each one produces "invalid transaction termination"):
--   - CALL inside an explicit BEGIN ... COMMIT block, or in a multi-statement string (the lab's Run
--     button sends the whole editor as one string: run this CALL from a terminal);
--   - a procedure with a SET clause (such as SET search_path) or SECURITY DEFINER. So every name
--     inside is schema-qualified instead.
-- -----------------------------------------------------------------------------
CREATE TABLE mkt.orders_archive (LIKE mkt.orders INCLUDING ALL);

CREATE PROCEDURE mkt.archive_orders(p_status text, p_before timestamptz, p_batch integer DEFAULT 500)
LANGUAGE plpgsql
AS $$
DECLARE
    v_moved integer;
    v_total integer := 0;
BEGIN
    LOOP
        WITH batch AS (
            DELETE FROM mkt.orders
            WHERE  order_id IN (SELECT order_id
                                FROM   mkt.orders
                                WHERE  status = p_status AND created_at < p_before
                                ORDER  BY order_id
                                LIMIT  p_batch
                                FOR UPDATE SKIP LOCKED)
            RETURNING *
        )
        INSERT INTO mkt.orders_archive SELECT * FROM batch;
        GET DIAGNOSTICS v_moved = ROW_COUNT;
        EXIT WHEN v_moved = 0;
        v_total := v_total + v_moved;
        COMMIT;
        RAISE NOTICE 'archived % rows so far', v_total;
    END LOOP;
END;
$$;

CALL mkt.archive_orders('cancelled', '2024-07-01');
-- NOTICE:  archived 500 rows so far
-- NOTICE:  archived 748 rows so far
SELECT (SELECT COUNT(*) FROM mkt.orders WHERE status = 'cancelled') AS cancelled_left,   -- 752
       (SELECT COUNT(*) FROM mkt.orders_archive)                    AS archived;         -- 748

-- Expected error: a function cannot commit.
-- CREATE FUNCTION mkt.try_commit() RETURNS void LANGUAGE plpgsql AS $$ BEGIN COMMIT; END $$;
-- SELECT mkt.try_commit();
--   ERROR:  invalid transaction termination

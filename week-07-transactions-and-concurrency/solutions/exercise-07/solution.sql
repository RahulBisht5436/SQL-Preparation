-- =============================================================================
-- Week 07 - Exercise 7: Mini-capstone, a checkout that cannot oversell
-- Part A runs on ShopSphere (auto-checked). Part B builds on txn: rebuild it with setup.sql, then
-- run this whole file once (it is re-runnable), then the stress test described in 7.4.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 7.1 First come, first served allocation of pending order lines
-- The running SUM per product, in order-date order, is the demand that must be met before (and
-- including) each line. Ties on order_date are broken by order_id so the order is deterministic.
-- Expected: 6 rows; only product 18 (order 26, stock 0) cannot be fulfilled.
-- -----------------------------------------------------------------------------
-- @check 7.1 columns=order_id,order_date,product_id,quantity,stock_qty,demand_so_far,can_fulfil order=order_date,order_id,product_id
SELECT o.order_id,
       o.order_date,
       oi.product_id,
       oi.quantity,
       p.stock_qty,
       SUM(oi.quantity) OVER w                AS demand_so_far,
       SUM(oi.quantity) OVER w <= p.stock_qty AS can_fulfil
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
JOIN   products p     ON p.product_id = oi.product_id
WHERE  o.status = 'pending'
WINDOW w AS (PARTITION BY oi.product_id ORDER BY o.order_date, o.order_id)
ORDER  BY o.order_date, o.order_id, oi.product_id;

-- -----------------------------------------------------------------------------
-- 7.2 Which pending orders can ship complete
-- Expected: 26 | 2 | false, 28 | 2 | true, 29 | 1 | true, 30 | 1 | true
-- -----------------------------------------------------------------------------
-- @check 7.2 columns=order_id,line_count,can_ship_complete order=order_id
WITH allocation AS (
    SELECT o.order_id,
           SUM(oi.quantity) OVER (PARTITION BY oi.product_id ORDER BY o.order_date, o.order_id)
               <= p.stock_qty AS can_fulfil
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    JOIN   products p     ON p.product_id = oi.product_id
    WHERE  o.status = 'pending'
)
SELECT order_id,
       COUNT(*)           AS line_count,
       bool_and(can_fulfil) AS can_ship_complete
FROM   allocation
GROUP  BY order_id
ORDER  BY order_id;


-- =============================================================================
-- Part B: the online checkout, in txn
-- =============================================================================
DROP FUNCTION IF EXISTS txn.checkout(text, integer, integer, integer);
DROP TABLE IF EXISTS txn.outbox, txn.shop_orders, txn.checkout_requests;

-- One row per idempotency key. The PRIMARY KEY is what makes concurrent duplicates safe: a second
-- INSERT of the same key waits for the first transaction, then sees the conflict.
CREATE TABLE txn.checkout_requests (
    idempotency_key  text         PRIMARY KEY CHECK (length(idempotency_key) BETWEEN 8 AND 100),
    account_id       integer      NOT NULL REFERENCES txn.accounts,
    product_id       integer      NOT NULL REFERENCES txn.products,
    qty              integer      NOT NULL CHECK (qty BETWEEN 1 AND 10),
    response         jsonb,
    created_at       timestamptz  NOT NULL DEFAULT now(),
    completed_at     timestamptz
);

CREATE TABLE txn.shop_orders (
    order_id         bigint         GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    idempotency_key  text           NOT NULL UNIQUE REFERENCES txn.checkout_requests,
    account_id       integer        NOT NULL REFERENCES txn.accounts,
    product_id       integer        NOT NULL REFERENCES txn.products,
    qty              integer        NOT NULL CHECK (qty > 0),
    total            numeric(12,2)  NOT NULL CHECK (total >= 0),
    created_at       timestamptz    NOT NULL DEFAULT now()
);
CREATE INDEX ON txn.shop_orders (account_id);
CREATE INDEX ON txn.shop_orders (product_id);

-- Events for other systems (payment capture, confirmation email), written in the SAME transaction
-- as the order, and published later by a relay (7.5).
CREATE TABLE txn.outbox (
    event_id      bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    topic         text         NOT NULL,
    payload       jsonb        NOT NULL,
    created_at    timestamptz  NOT NULL DEFAULT now(),
    published_at  timestamptz
);
CREATE INDEX outbox_unpublished_idx ON txn.outbox (event_id) WHERE published_at IS NULL;

-- -----------------------------------------------------------------------------
-- 7.3 The checkout function
-- - Idempotent: the first call with a key does the work and stores the response; later calls with
--   the same key return it (marked "replayed"); the same key with different arguments is an error.
-- - Cannot oversell: one conditional UPDATE reserves the stock (Exercise 4.2).
-- - Atomic: order, stock change, outbox event and stored response commit together or not at all.
-- - No deadlocks: it locks exactly one stock row, then inserts. A multi-product cart would lock its
--   product rows in ascending product_id first (Exercise 5.1).
-- - SET search_path pins name resolution, so a caller's search_path cannot redirect it.
-- -----------------------------------------------------------------------------
CREATE FUNCTION txn.checkout(p_key text, p_account integer, p_product integer, p_qty integer)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_existing  txn.checkout_requests;
    v_price     numeric(10,2);
    v_order_id  bigint;
    v_response  jsonb;
BEGIN
    INSERT INTO txn.checkout_requests (idempotency_key, account_id, product_id, qty)
    VALUES (p_key, p_account, p_product, p_qty)
    ON CONFLICT (idempotency_key) DO NOTHING;

    IF NOT FOUND THEN
        -- Seen before. If the first request was still running, the INSERT above waited for it to
        -- commit, so its response is visible to this (READ COMMITTED) statement.
        SELECT * INTO v_existing FROM txn.checkout_requests WHERE idempotency_key = p_key;
        IF (v_existing.account_id, v_existing.product_id, v_existing.qty)
           IS DISTINCT FROM (p_account, p_product, p_qty) THEN
            RAISE EXCEPTION 'idempotency key % was already used for a different request', p_key
                USING ERRCODE = '22023';
        END IF;
        RETURN v_existing.response || jsonb_build_object('replayed', true);
    END IF;

    UPDATE txn.products
    SET    stock_qty = stock_qty - p_qty
    WHERE  product_id = p_product
      AND  stock_qty >= p_qty
    RETURNING unit_price INTO v_price;

    IF FOUND THEN
        INSERT INTO txn.shop_orders (idempotency_key, account_id, product_id, qty, total)
        VALUES (p_key, p_account, p_product, p_qty, v_price * p_qty)
        RETURNING order_id INTO v_order_id;

        INSERT INTO txn.outbox (topic, payload)
        VALUES ('order.placed',
                jsonb_build_object('order_id', v_order_id, 'account_id', p_account,
                                   'product_id', p_product, 'qty', p_qty, 'total', v_price * p_qty));

        v_response := jsonb_build_object('status', 'confirmed', 'order_id', v_order_id);
    ELSE
        v_response := jsonb_build_object('status', 'rejected', 'reason', 'out_of_stock');
    END IF;

    UPDATE txn.checkout_requests
    SET    response = v_response, completed_at = now()
    WHERE  idempotency_key = p_key;

    RETURN v_response || jsonb_build_object('replayed', false);
END;
$$;

-- Try it by hand:
UPDATE txn.products SET stock_qty = 10 WHERE product_id = 13;
SELECT txn.checkout('manual-0001', 1, 13, 2);   -- {"status": "confirmed", "order_id": 1, "replayed": false}
SELECT txn.checkout('manual-0001', 1, 13, 2);   -- same answer, "replayed": true; stock unchanged
SELECT stock_qty FROM txn.products WHERE product_id = 13;   -- 8

-- -----------------------------------------------------------------------------
-- 7.4 The stress test: reset, then run load/checkout-stress.sql with 20 clients x 5 calls
-- -----------------------------------------------------------------------------
TRUNCATE txn.outbox, txn.shop_orders, txn.checkout_requests;
UPDATE txn.products SET stock_qty = 10 WHERE product_id = 13;
--   PowerShell:
--   Get-Content week-07-transactions-and-concurrency/load/checkout-stress.sql -Raw |
--       docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 20 -j 4 -t 5 -f -
--   bash:
--   docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 20 -j 4 -t 5 -f - \
--       < week-07-transactions-and-concurrency/load/checkout-stress.sql
-- Then verify. One run (100 calls, 0 failed): stock 0, orders 10, events 10, distinct_keys 30,
-- confirmed 10, rejected 20, unfinished 0, keys_with_two_orders 0. The keys are random, so
-- distinct_keys (and therefore rejected) can be a little lower; everything else must match.
SELECT (SELECT stock_qty FROM txn.products WHERE product_id = 13)                        AS stock,
       (SELECT COUNT(*) FROM txn.shop_orders)                                            AS orders,
       (SELECT COUNT(*) FROM txn.outbox)                                                 AS events,
       (SELECT COUNT(*) FROM txn.checkout_requests)                                      AS distinct_keys,
       (SELECT COUNT(*) FROM txn.checkout_requests WHERE response->>'status' = 'confirmed') AS confirmed,
       (SELECT COUNT(*) FROM txn.checkout_requests WHERE response->>'status' = 'rejected')  AS rejected,
       (SELECT COUNT(*) FROM txn.checkout_requests WHERE response IS NULL)                AS unfinished,
       (SELECT COUNT(*) FROM (SELECT idempotency_key FROM txn.shop_orders
                              GROUP BY idempotency_key HAVING COUNT(*) > 1) AS d)        AS keys_with_two_orders;

-- A retried request gets the stored answer and changes nothing (any key from the run works):
--   SELECT txn.checkout('stress-1', 2, 13, 1);   -- {"status": ..., "replayed": true}
-- The same key with a different quantity:
--   SELECT txn.checkout('stress-1', 2, 13, 2);
--   ERROR:  idempotency key stress-1 was already used for a different request

-- -----------------------------------------------------------------------------
-- 7.5 The outbox relay
-- One relay pass, in one short transaction: lock a batch nobody else holds, publish it, mark it.
-- If the relay crashes after publishing but before COMMIT, the batch is published again next time:
-- delivery is at least once, so consumers deduplicate on event_id.
-- Run this block again after the stress test: it publishes the 10 order.placed events.
-- -----------------------------------------------------------------------------
BEGIN;
SELECT event_id, topic, payload
FROM   txn.outbox
WHERE  published_at IS NULL
ORDER  BY event_id
LIMIT  100
FOR UPDATE SKIP LOCKED;
-- ... the relay sends these rows to the broker (Kafka, SQS, RabbitMQ) and waits for the acks ...
UPDATE txn.outbox
SET    published_at = now()
WHERE  published_at IS NULL
  AND  event_id IN (SELECT event_id FROM txn.outbox
                    WHERE published_at IS NULL
                    ORDER BY event_id LIMIT 100
                    FOR UPDATE SKIP LOCKED);
COMMIT;
-- (A relay written in application code keeps the ids it selected and runs
--  UPDATE ... WHERE event_id = ANY(:ids); the SQL above repeats the selection only so this file
--  runs on its own. Inside one transaction it returns the same rows, because this transaction
--  already holds their locks and SKIP LOCKED never skips your own.)

SELECT COUNT(*) FILTER (WHERE published_at IS NULL)     AS unpublished,
       COUNT(*) FILTER (WHERE published_at IS NOT NULL) AS published
FROM   txn.outbox;

-- On the consumer side, deduplication is one more idempotency table:
--   INSERT INTO processed_events (event_id) VALUES (:event_id) ON CONFLICT DO NOTHING;
--   -- 0 rows inserted: already handled, acknowledge and skip.

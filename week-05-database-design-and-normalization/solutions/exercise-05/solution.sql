-- Week 05 - Exercise 5 - Extend ShopSphere
-- 5.1 and 5.2 are auto-checked queries that justify the design. 5.3-5.6 add tables to the public
-- schema (Reset database removes them again). Run Exercise 3 first for the testing helpers and
-- Exercise 4 for btree_gist, then run this whole file as the learner. It is idempotent.

-- 5.1 Who may write a "verified purchase" review? Every distinct customer and product from a delivered
--     order. Shipped orders are excluded: the customer has not received the product yet.
-- @check 5.1 columns=customer_id,product_id
SELECT DISTINCT o.customer_id, oi.product_id
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
WHERE  o.status = 'delivered'
ORDER  BY o.customer_id, oi.product_id;

-- 5.2 Why prices need history: products sold at more than one price. A single products.unit_price
--     column cannot say what anything cost last year.
-- @check 5.2 columns=product_id,prices_charged,lowest_price,highest_price
SELECT product_id,
       COUNT(DISTINCT unit_price)  AS prices_charged,
       MIN(unit_price)             AS lowest_price,
       MAX(unit_price)             AS highest_price
FROM   order_items
GROUP  BY product_id
HAVING COUNT(DISTINCT unit_price) > 1
ORDER  BY product_id;

-- -----------------------------------------------------------------------------
-- 5.3-5.6 The extension (not auto-checked: the tests at the end must print "ok")
-- -----------------------------------------------------------------------------
DROP TABLE IF EXISTS product_reviews, wishlist_items, product_prices, product_variants, currencies CASCADE;

-- 5.3 Variants. Every product gets at least one variant (its "default"), so prices, stock and order
--     lines can all point at a variant. The attributes that differ between variants (size, colour)
--     vary by category, so they live in a JSONB object, kept honest by CHECK constraints.
CREATE TABLE product_variants (
    variant_id  INTEGER      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id  INTEGER      NOT NULL REFERENCES products ON DELETE CASCADE,
    sku         VARCHAR(30)  NOT NULL UNIQUE,
    attributes  JSONB        NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(attributes) = 'object'),
    stock_qty   INTEGER      NOT NULL DEFAULT 0 CHECK (stock_qty >= 0),
    is_default  BOOLEAN      NOT NULL DEFAULT FALSE,
    UNIQUE (product_id, attributes)
);
CREATE UNIQUE INDEX product_variants_one_default ON product_variants (product_id) WHERE is_default;

-- Backfill: each existing product becomes its own default variant, carrying its stock.
INSERT INTO product_variants (product_id, sku, stock_qty, is_default)
SELECT product_id, 'P' || LPAD(product_id::text, 4, '0') || '-STD', stock_qty, TRUE
FROM   products;

INSERT INTO product_variants (product_id, sku, attributes, stock_qty) VALUES
    (17, 'P0017-BLU', '{"colour": "blue"}',  60),
    (17, 'P0017-RED', '{"colour": "red"}',   40);

-- 5.4 Multi-currency, effective-dated prices. A lookup table (not a CHECK list) because currencies
--     carry data of their own. Ranges are half-open [from, to): an open upper bound means "current".
--     The exclusion constraint makes overlapping prices for the same variant and currency impossible.
CREATE TABLE currencies (
    code         CHAR(3)   PRIMARY KEY CHECK (code ~ '^[A-Z]{3}$'),
    minor_units  SMALLINT  NOT NULL CHECK (minor_units BETWEEN 0 AND 3)
);
INSERT INTO currencies VALUES ('USD', 2), ('EUR', 2), ('INR', 2), ('JPY', 0);

CREATE TABLE product_prices (
    variant_id    INTEGER        NOT NULL REFERENCES product_variants ON DELETE CASCADE,
    currency      CHAR(3)        NOT NULL REFERENCES currencies,
    amount        NUMERIC(12,2)  NOT NULL CHECK (amount >= 0),
    valid_during  DATERANGE      NOT NULL CHECK (NOT isempty(valid_during)),
    EXCLUDE USING gist (variant_id WITH =, currency WITH =, valid_during WITH &&)
);
CREATE INDEX ON product_prices (currency);

INSERT INTO product_prices (variant_id, currency, amount, valid_during)
SELECT v.variant_id, 'USD', p.unit_price, DATERANGE('2023-01-01', NULL)
FROM   product_variants v
JOIN   products p ON p.product_id = v.product_id;

-- A price change is "close the current range, open a new one", in one transaction.
UPDATE product_prices
SET    valid_during = DATERANGE(LOWER(valid_during), '2025-01-01')
WHERE  variant_id = (SELECT variant_id FROM product_variants WHERE sku = 'P0001-STD')
  AND  currency = 'USD' AND UPPER_INF(valid_during);
INSERT INTO product_prices (variant_id, currency, amount, valid_during)
SELECT variant_id, 'USD', 1199.00, DATERANGE('2025-01-01', NULL)
FROM   product_variants WHERE sku = 'P0001-STD';

-- 5.5 Reviews: one per customer per product (the primary key), rating 1 to 5. Verified purchase is
--     derived, not stored, so it can never go stale (see the view below and the explanation).
CREATE TABLE product_reviews (
    customer_id  INTEGER      NOT NULL REFERENCES customers ON DELETE CASCADE,
    product_id   INTEGER      NOT NULL REFERENCES products  ON DELETE CASCADE,
    rating       SMALLINT     NOT NULL CHECK (rating BETWEEN 1 AND 5),
    body         TEXT         CHECK (char_length(body) <= 5000),
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT now(),
    PRIMARY KEY (customer_id, product_id)
);
CREATE INDEX ON product_reviews (product_id);

CREATE OR REPLACE VIEW product_reviews_verified AS
SELECT r.*,
       EXISTS (SELECT 1
               FROM   orders o
               JOIN   order_items oi ON oi.order_id = o.order_id
               WHERE  o.customer_id = r.customer_id
                 AND  oi.product_id = r.product_id
                 AND  o.status = 'delivered') AS verified_purchase
FROM   product_reviews r;

INSERT INTO product_reviews (customer_id, product_id, rating, body) VALUES
    (1, 1, 5, 'Fast and light.'),
    (3, 1, 2, 'Never bought it, just angry.');

-- 5.6 Wishlists: a pure junction table between customers and variants (the colour matters).
CREATE TABLE wishlist_items (
    customer_id  INTEGER      NOT NULL REFERENCES customers        ON DELETE CASCADE,
    variant_id   INTEGER      NOT NULL REFERENCES product_variants ON DELETE CASCADE,
    added_at     TIMESTAMPTZ  NOT NULL DEFAULT now(),
    PRIMARY KEY (customer_id, variant_id)
);
CREATE INDEX ON wishlist_items (variant_id);

-- The price of every variant of product 1 in USD on two dates: one row each, never two.
SELECT v.sku, d.on_date, pp.amount
FROM   product_variants v
CROSS  JOIN (VALUES (DATE '2024-06-01'), (DATE '2025-06-01')) AS d (on_date)
JOIN   product_prices pp ON pp.variant_id = v.variant_id
                        AND pp.currency = 'USD'
                        AND pp.valid_during @> d.on_date
WHERE  v.product_id = 1
ORDER  BY d.on_date;

SELECT customer_id, product_id, rating, verified_purchase FROM product_reviews_verified ORDER BY customer_id;

-- Acceptance tests ---------------------------------------------------------------------------------
SELECT testing.expect_error(
    $q$INSERT INTO product_variants (product_id, sku, is_default) VALUES (1, 'P0001-ALT', TRUE)$q$,
    '23505', '5.3 one default variant per product')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO product_variants (product_id, sku, attributes) VALUES (17, 'P0017-BLU2', '{"colour": "blue"}')$q$,
    '23505', '5.3 no two variants of a product with identical attributes')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO product_variants (product_id, sku, attributes) VALUES (17, 'P0017-X', '["blue"]')$q$,
    '23514', '5.3 attributes must be a JSON object')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO product_prices (variant_id, currency, amount, valid_during)
       SELECT variant_id, 'USD', 999, DATERANGE('2024-12-01', '2025-02-01') FROM product_variants WHERE sku = 'P0001-STD'$q$,
    '23P01', '5.4 overlapping prices for the same variant and currency are rejected')
UNION ALL
SELECT testing.expect_success(
    $q$INSERT INTO product_prices (variant_id, currency, amount, valid_during)
       SELECT variant_id, 'INR', 99999, DATERANGE('2024-12-01', NULL) FROM product_variants WHERE sku = 'P0001-STD'$q$,
    '5.4 the same dates in another currency are fine')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO product_prices (variant_id, currency, amount, valid_during)
       SELECT variant_id, 'GBP', 10, DATERANGE('2024-01-01', NULL) FROM product_variants WHERE sku = 'P0001-STD'$q$,
    '23503', '5.4 unknown currencies are rejected')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO product_reviews (customer_id, product_id, rating) VALUES (1, 1, 4)$q$,
    '23505', '5.5 one review per customer per product')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO product_reviews (customer_id, product_id, rating) VALUES (2, 1, 6)$q$,
    '23514', '5.5 ratings are 1 to 5');

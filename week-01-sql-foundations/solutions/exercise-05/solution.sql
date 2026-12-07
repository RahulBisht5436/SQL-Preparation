-- Week 01 - Exercise 5 - Changing data safely (DDL, DML, transactions)
-- Statements marked "EXPECTED ERROR" fail on purpose. Run this file without ON_ERROR_STOP.
-- Reset the database afterwards if you like: "Reset database" in the SQL Lab, or lab.ps1 reset / lab.sh reset

-- 5.1 Create the table
DROP TABLE IF EXISTS product_reviews;

CREATE TABLE product_reviews (
    review_id    BIGINT       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id   INTEGER      NOT NULL REFERENCES products (product_id),
    customer_id  INTEGER      NOT NULL REFERENCES customers (customer_id),
    rating       SMALLINT     NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_text  TEXT,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_review_per_customer UNIQUE (product_id, customer_id)
);

-- 5.2 Insert four reviews in one statement and get the generated ids back
INSERT INTO product_reviews (product_id, customer_id, rating, review_text)
VALUES (1,  1, 5, 'Light, fast, great battery'),
       (4,  2, 4, NULL),
       (11, 6, 2, 'Stopped working after a month'),
       (16, 1, 1, 'Too advanced for me')
RETURNING review_id, product_id, rating, created_at;

-- 5.3 Each of these violates a different constraint
INSERT INTO product_reviews (product_id, customer_id, rating) VALUES (1, 3, 6);    -- EXPECTED ERROR: check constraint
INSERT INTO product_reviews (product_id, customer_id, rating) VALUES (999, 3, 4);  -- EXPECTED ERROR: foreign key
INSERT INTO product_reviews (product_id, customer_id, rating) VALUES (1, 1, 3);    -- EXPECTED ERROR: unique
INSERT INTO product_reviews (product_id, customer_id) VALUES (1, 3);               -- EXPECTED ERROR: not-null
INSERT INTO product_reviews (review_id, product_id, customer_id, rating)
VALUES (100, 1, 3, 4);                                                             -- EXPECTED ERROR: identity is ALWAYS

-- 5.4 A price change, checked and then rolled back
SELECT COUNT(*) AS rows_to_change FROM products WHERE category_id = 4;            -- 4: check the blast radius first

BEGIN;
UPDATE products
SET    unit_price = ROUND(unit_price * 1.10, 2)
WHERE  category_id = 4
RETURNING product_id, name, unit_price;                                            -- 4 rows, new prices
ROLLBACK;

SELECT product_id, name, unit_price FROM products WHERE category_id = 4 ORDER BY product_id;  -- original prices

-- 5.5 Update one review, then delete low ratings (preview first)
UPDATE product_reviews
SET    review_text = 'Solid phone, average camera'
WHERE  product_id = 4 AND customer_id = 2;

SELECT review_id, product_id, rating FROM product_reviews WHERE rating < 3;        -- preview: 2 rows

DELETE FROM product_reviews
WHERE  rating < 3
RETURNING review_id, rating;

SELECT * FROM product_reviews ORDER BY review_id;                                  -- 2 rows remain

-- 5.6 Clean up
DROP TABLE product_reviews;

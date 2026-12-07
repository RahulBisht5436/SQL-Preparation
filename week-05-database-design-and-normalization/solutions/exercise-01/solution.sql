-- Week 05 - Exercise 1 - Spot the anomalies
-- legacy_orders stores one wide row per order line, so every fact about a customer, a product, a sales
-- rep and an order header is copied onto each line. Nothing forces the copies to agree. Each query
-- tests one functional dependency, "X -> Y" (one X has exactly one Y), and returns the X values that
-- break it: GROUP BY the determinant, HAVING COUNT(DISTINCT dependent) > 1.

-- 1.1 customer -> name, city. Expected: anita.d (two names) and priya.n (two cities).
--     COUNT(DISTINCT ...) ignores NULLs, so a customer whose city is sometimes NULL would not show up
--     here; add COUNT(*) FILTER (WHERE customer_city IS NULL) when that matters.
-- @check 1.1 columns=customer_email,name_versions,city_versions
SELECT LOWER(customer_email)          AS customer_email,
       COUNT(DISTINCT customer_name)  AS name_versions,
       COUNT(DISTINCT customer_city)  AS city_versions
FROM   legacy_orders
GROUP  BY LOWER(customer_email)
HAVING COUNT(DISTINCT customer_name) > 1
    OR COUNT(DISTINCT customer_city) > 1
ORDER  BY customer_email;

-- 1.2 One customer, two spellings of the same email. The old system compared emails case-sensitively,
--     so Ravi.K@ and ravi.k@ became two "different" customers. Expected: ravi.k@example.com, 2.
-- @check 1.2 columns=customer_email,spellings
SELECT LOWER(customer_email)           AS customer_email,
       COUNT(DISTINCT customer_email)  AS spellings
FROM   legacy_orders
GROUP  BY LOWER(customer_email)
HAVING COUNT(DISTINCT customer_email) > 1;

-- 1.3 product_sku -> product_name, category. Expected: SKU-103 (two categories), SKU-104 (two names).
-- @check 1.3 columns=product_sku,name_versions,category_versions
SELECT product_sku,
       COUNT(DISTINCT product_name)  AS name_versions,
       COUNT(DISTINCT category)      AS category_versions
FROM   legacy_orders
GROUP  BY product_sku
HAVING COUNT(DISTINCT product_name) > 1
    OR COUNT(DISTINCT category) > 1
ORDER  BY product_sku;

-- 1.4 sales_rep -> rep_office. Expected: Kiran, recorded in both 'Delhi' and 'New Delhi'.
--     Online orders (sales_rep NULL) form one NULL group with no office; HAVING drops it.
-- @check 1.4 columns=sales_rep,office_versions
SELECT sales_rep,
       COUNT(DISTINCT rep_office) AS office_versions
FROM   legacy_orders
GROUP  BY sales_rep
HAVING COUNT(DISTINCT rep_office) > 1;

-- 1.5 order_ref -> order_date, customer. The header is repeated on every line of the order.
--     Expected: L-1005, whose second line was keyed in a day late.
-- @check 1.5 columns=order_ref,date_versions,customer_versions
SELECT order_ref,
       COUNT(DISTINCT order_date)             AS date_versions,
       COUNT(DISTINCT LOWER(customer_email))  AS customer_versions
FROM   legacy_orders
GROUP  BY order_ref
HAVING COUNT(DISTINCT order_date) > 1
    OR COUNT(DISTINCT LOWER(customer_email)) > 1;

-- 1.6 A 1NF violation: customer_phones packs several values into one column. Expected: priya.n, ravi.k.
-- @check 1.6 columns=customer_email
SELECT DISTINCT LOWER(customer_email) AS customer_email
FROM   legacy_orders
WHERE  customer_phones LIKE '%;%'
ORDER  BY customer_email;

-- 1.7 The delete anomaly: customers who exist only because of a single order. Deleting (or archiving)
--     that order would erase everything we know about them. Expected: 4 customers.
-- @check 1.7 columns=customer_email,order_ref
SELECT LOWER(customer_email) AS customer_email,
       MIN(order_ref)        AS order_ref
FROM   legacy_orders
GROUP  BY LOWER(customer_email)
HAVING COUNT(DISTINCT order_ref) = 1
ORDER  BY customer_email;

-- Not an anomaly: product_sku -> unit_price does NOT hold, and must not. The line price is the price
-- at the time of sale (a fact about the order line), so it differs between orders on purpose.
SELECT product_sku,
       COUNT(DISTINCT unit_price)            AS prices_charged,
       MIN(unit_price) AS lowest, MAX(unit_price) AS highest
FROM   legacy_orders
GROUP  BY product_sku
ORDER  BY product_sku;

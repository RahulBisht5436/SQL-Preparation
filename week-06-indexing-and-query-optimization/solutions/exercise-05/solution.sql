-- Week 06 - Exercise 5 - Pagination: OFFSET versus keyset
-- 5.1-5.3 are auto-checked on ShopSphere (public): the order list, newest first, 5 per page.
-- The sort key is (order_date DESC, order_id DESC). order_id is the tie-breaker: without a unique last
-- column, two orders with the same timestamp could swap places between requests, and a row could be
-- shown twice or never.
-- Part B (not auto-checked) measures both techniques on perf.orders.

-- -----------------------------------------------------------------------------
-- Part A: keyset pagination on ShopSphere
-- -----------------------------------------------------------------------------

-- 5.1 Page 1: the 5 newest orders. 30, 29, 28, 27, 26.
--     The application remembers the LAST row's sort key: (2024-09-02 11:45, 26).
-- @check 5.1 columns=order_id,order_date order=order_id
SELECT order_id, order_date, customer_id, status
FROM   orders
ORDER  BY order_date DESC, order_id DESC
LIMIT  5;

-- 5.2 The next page: the 5 orders that come after order 26 in that order. 25, 24, 23, 22, 21.
--     A row-value comparison (a, b) < (x, y) means "a < x, or a = x and b < y": exactly "comes after"
--     when every sort column is DESC. It is one index range condition, so the database seeks straight
--     to the position instead of reading and discarding the earlier pages.
-- @check 5.2 columns=order_id,order_date order=order_id
SELECT order_id, order_date, customer_id, status
FROM   orders
WHERE  (order_date, order_id) < (TIMESTAMP '2024-09-02 11:45', 26)
ORDER  BY order_date DESC, order_id DESC
LIMIT  5;

-- 5.3 The previous page: you are on the page that starts with order 15 (2024-01-08 11:11). Show the
--     page before it, still newest first. 20, 19, 18, 17, 16.
--     Flip the comparison and the sort to read the 5 rows just "before" the first row, then flip the
--     result back for display.
-- @check 5.3 columns=order_id,order_date order=order_id
SELECT order_id, order_date, customer_id, status
FROM  (SELECT order_id, order_date, customer_id, status
       FROM   orders
       WHERE  (order_date, order_id) > (TIMESTAMP '2024-01-08 11:11', 15)
       ORDER  BY order_date ASC, order_id ASC
       LIMIT  5) AS previous_page
ORDER  BY order_date DESC, order_id DESC;

-- 5.4 The supporting index (not auto-checked): it must match the sort key, column for column.
--     On 30 rows the planner will still read the table; on perf (Part B) it matters.
--     CREATE INDEX orders_date_id_idx ON orders (order_date DESC, order_id DESC);
--     A B-tree can be read backwards, so (order_date, order_id) works too. Mixed directions such as
--     (order_date DESC, order_id ASC) cannot use a single row comparison: the keyset condition would
--     have to be written out as  order_date < $1 OR (order_date = $1 AND order_id > $2).

-- -----------------------------------------------------------------------------
-- Part B: deep pages on perf.orders (not auto-checked)
-- Newest orders first by order_id, which the primary key serves (scanned backwards).
-- -----------------------------------------------------------------------------

-- OFFSET: the database reads, and throws away, every row before the page. Page 1 is cheap...
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status FROM perf.orders ORDER BY order_id DESC LIMIT 20 OFFSET 0;

-- ...page 10,001 reads 200,020 index entries and heap rows to return 20.
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status FROM perf.orders ORDER BY order_id DESC LIMIT 20 OFFSET 200000;

-- Keyset: the same page, given the last order_id of the previous page (800001). Same cost as page 1,
-- for any page.
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, status FROM perf.orders
WHERE  order_id < 800001
ORDER  BY order_id DESC
LIMIT  20;

-- The two return the same rows:
SELECT (SELECT array_agg(order_id) FROM (SELECT order_id FROM perf.orders ORDER BY order_id DESC
                                         LIMIT 20 OFFSET 200000) AS o)
     = (SELECT array_agg(order_id) FROM (SELECT order_id FROM perf.orders WHERE order_id < 800001
                                         ORDER BY order_id DESC LIMIT 20) AS k) AS same_rows;

-- OFFSET is also inconsistent under writes: a new order inserted while a user pages shifts every
-- later row down by one, so the next page repeats a row. Keyset is anchored to a value, not a
-- position. What keyset cannot do is "jump to page 500": offer next/previous (or a date filter).

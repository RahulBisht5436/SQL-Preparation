-- Week 02 - Exercise 5 - The fan-out trap

-- 5.1 The BROKEN query: items and payments joined together
SELECT o.order_id,
       SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS items_total,
       SUM(p.amount)                                        AS paid_total
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
LEFT   JOIN payments p ON p.order_id = o.order_id
WHERE  o.order_id IN (1, 3, 13)
GROUP  BY o.order_id
ORDER  BY o.order_id;
-- order 3 shows items 4026 (true: 2013) and paid 6039 (true: 2013)

-- 5.2 Diagnose: look at the rows BEFORE aggregation. Order 3 has 3 items x 2 payments = 6 rows.
SELECT o.order_id, oi.product_id, p.payment_id, p.amount
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
LEFT   JOIN payments p ON p.order_id = o.order_id
WHERE  o.order_id = 3
ORDER  BY oi.product_id, p.payment_id;

-- 5.3 FIX: aggregate each child table to one row per order first, then join.
-- @check 5.3 columns=order_id,items_total,paid_total,balance : 30 rows; order 3 shows 2013.00 / 2013.00 / 0.00
SELECT o.order_id,
       o.status,
       i.items_total,
       COALESCE(pay.paid_total, 0)                    AS paid_total,
       i.items_total - COALESCE(pay.paid_total, 0)    AS balance
FROM   orders o
JOIN  (SELECT order_id,
              ROUND(SUM(quantity * unit_price * (1 - discount)), 2) AS items_total
       FROM   order_items
       GROUP  BY order_id) AS i   ON i.order_id = o.order_id
LEFT  JOIN
      (SELECT order_id,
              SUM(amount) AS paid_total
       FROM   payments
       GROUP  BY order_id) AS pay ON pay.order_id = o.order_id
ORDER  BY o.order_id;

-- 5.4 Use the fixed shape to find every order whose payments do not match its value
-- @check 5.4 columns=order_id : 7 rows: 2 cancelled, 2 returned (refunded) and 3 unpaid pending orders
SELECT o.order_id,
       o.status,
       i.items_total,
       COALESCE(pay.paid_total, 0) AS paid_total
FROM   orders o
JOIN  (SELECT order_id, ROUND(SUM(quantity * unit_price * (1 - discount)), 2) AS items_total
       FROM order_items GROUP BY order_id) AS i ON i.order_id = o.order_id
LEFT  JOIN (SELECT order_id, SUM(amount) AS paid_total
            FROM payments GROUP BY order_id) AS pay ON pay.order_id = o.order_id
WHERE  i.items_total <> COALESCE(pay.paid_total, 0)
ORDER  BY o.order_id;

-- 5.5 Why COUNT(DISTINCT) is not a fix: it repairs counts but not sums.
SELECT o.order_id,
       COUNT(DISTINCT oi.product_id) AS item_lines,   -- correct: 3
       COUNT(DISTINCT p.payment_id)  AS payments,     -- correct: 2
       SUM(DISTINCT p.amount)        AS paid_total    -- happens to be correct here, but would be wrong
FROM   orders o                                       -- if two payments had the same amount
JOIN   order_items oi ON oi.order_id = o.order_id
LEFT   JOIN payments p ON p.order_id = o.order_id
WHERE  o.order_id = 3
GROUP  BY o.order_id;

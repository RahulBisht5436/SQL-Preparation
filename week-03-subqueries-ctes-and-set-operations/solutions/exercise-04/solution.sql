-- Week 03 - Exercise 4 - Refactor with CTEs

-- 4.1 Orders worth more than the average order (any status). The CTE is defined once and used twice.
-- @check 4.1 columns=order_id,order_value order=order_value
WITH order_totals AS (
    SELECT order_id,
           ROUND(SUM(quantity * unit_price * (1 - discount)), 2) AS order_value
    FROM   order_items
    GROUP  BY order_id
)
SELECT order_id, order_value
FROM   order_totals
WHERE  order_value > (SELECT AVG(order_value) FROM order_totals)
ORDER  BY order_value DESC;

-- 4.2 The Week 02 customer summary (Exercise 6.3) rewritten as a pipeline of named steps.
--     Same result: 20 rows, Amit Kumar first with 4 orders and 3534.05.
-- @check 4.2 columns=customer,country,orders,completed_revenue,net_paid order=completed_revenue
WITH order_values AS (            -- step 1: one row per order, its value
    SELECT order_id,
           ROUND(SUM(quantity * unit_price * (1 - discount)), 2) AS items_total
    FROM   order_items
    GROUP  BY order_id
),
order_payments AS (               -- step 2: one row per order, net paid (refunds are negative)
    SELECT order_id, SUM(amount) AS paid_total
    FROM   payments
    GROUP  BY order_id
),
customer_totals AS (              -- step 3: one row per customer who ordered
    SELECT o.customer_id,
           COUNT(*)                                                               AS orders,
           SUM(v.items_total) FILTER (WHERE o.status IN ('delivered', 'shipped')) AS completed_revenue,
           SUM(p.paid_total)                                                      AS net_paid
    FROM   orders o
    LEFT   JOIN order_values   v ON v.order_id = o.order_id
    LEFT   JOIN order_payments p ON p.order_id = o.order_id
    GROUP  BY o.customer_id
)
SELECT c.customer_id,                                     -- step 4: every customer
       c.first_name || ' ' || c.last_name   AS customer,
       c.country,
       COALESCE(t.orders, 0)                AS orders,
       COALESCE(t.completed_revenue, 0)     AS completed_revenue,
       COALESCE(t.net_paid, 0)              AS net_paid
FROM   customers c
LEFT   JOIN customer_totals t ON t.customer_id = c.customer_id
ORDER  BY completed_revenue DESC, c.customer_id;

-- 4.3 Each category's share of completed revenue
-- @check 4.3 columns=category,revenue,pct_of_total order=revenue
WITH category_revenue AS (
    SELECT COALESCE(cat.name, 'Uncategorised')                  AS category,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS revenue
    FROM   order_items oi
    JOIN   orders     o   ON o.order_id = oi.order_id
    JOIN   products   p   ON p.product_id = oi.product_id
    LEFT   JOIN categories cat ON cat.category_id = p.category_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY COALESCE(cat.name, 'Uncategorised')
)
SELECT category,
       ROUND(revenue, 2)                                                    AS revenue,
       ROUND(100 * revenue / (SELECT SUM(revenue) FROM category_revenue), 1) AS pct_of_total
FROM   category_revenue
ORDER  BY revenue DESC;

-- 4.4 Customers whose completed revenue is above the average of customers who have completed revenue
-- @check 4.4 columns=customer_id,revenue order=revenue
WITH customer_revenue AS (
    SELECT o.customer_id,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS revenue
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.customer_id
)
SELECT c.customer_id,
       c.first_name || ' ' || c.last_name AS customer,
       ROUND(cr.revenue, 2)               AS revenue
FROM   customer_revenue cr
JOIN   customers c ON c.customer_id = cr.customer_id
WHERE  cr.revenue > (SELECT AVG(revenue) FROM customer_revenue)
ORDER  BY revenue DESC;

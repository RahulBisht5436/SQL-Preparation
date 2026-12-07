-- Week 02 - Exercise 6 - Mini-capstone: business reports

-- 6.1 2024 sales-rep leaderboard: every Sales employee, including reps with no 2024 sales.
--     Revenue = delivered or shipped orders. Commission = revenue * commission_pct (NULL means 0).
-- @check 6.1 columns=orders,revenue,commission order=revenue
SELECT e.employee_id,
       e.first_name || ' ' || e.last_name                          AS sales_rep,
       COUNT(DISTINCT o.order_id)                                  AS orders,
       COALESCE(ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2), 0) AS revenue,
       COALESCE(ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount))
                      * COALESCE(e.commission_pct, 0), 2), 0)      AS commission
FROM   employees e
LEFT   JOIN orders o
       ON  o.employee_id = e.employee_id
       AND o.status IN ('delivered', 'shipped')
       AND o.order_date >= '2024-01-01'
       AND o.order_date <  '2025-01-01'
LEFT   JOIN order_items oi ON oi.order_id = o.order_id
WHERE  e.department_id = (SELECT department_id FROM departments WHERE name = 'Sales')
GROUP  BY e.employee_id, e.first_name, e.last_name, e.commission_pct
ORDER  BY revenue DESC, e.employee_id;
-- COUNT(DISTINCT o.order_id) is correct here: joining items multiplies order rows (one per line),
-- and we are counting orders, not summing an order-level amount.

-- 6.2 Revenue by category, showing the parent category, all time, completed orders only.
--     Includes the uncategorised product.
-- @check 6.2 order=revenue
SELECT COALESCE(parent.name, child.name, 'Uncategorised')      AS top_category,
       COALESCE(child.name, 'Uncategorised')                    AS category,
       COUNT(DISTINCT oi.order_id)                              AS orders,
       SUM(oi.quantity)                                         AS units,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS revenue
FROM   order_items oi
JOIN   orders     o      ON o.order_id = oi.order_id
JOIN   products   p      ON p.product_id = oi.product_id
LEFT   JOIN categories child  ON child.category_id = p.category_id
LEFT   JOIN categories parent ON parent.category_id = child.parent_category_id
WHERE  o.status IN ('delivered', 'shipped')
GROUP  BY 1, 2
ORDER  BY revenue DESC;

-- 6.3 Customer summary: every customer, completed revenue, and net amount paid (refunds included).
--     Two one-to-many children (orders->items, orders->payments): pre-aggregate to avoid fan-out.
-- @check 6.3 columns=customer,country,orders,completed_revenue,net_paid order=completed_revenue
SELECT c.customer_id,
       c.first_name || ' ' || c.last_name             AS customer,
       c.country,
       COUNT(o.order_id)                              AS orders,
       COALESCE(SUM(i.items_total) FILTER (WHERE o.status IN ('delivered', 'shipped')), 0) AS completed_revenue,
       COALESCE(SUM(pay.paid_total), 0)               AS net_paid
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
LEFT   JOIN (SELECT order_id, ROUND(SUM(quantity * unit_price * (1 - discount)), 2) AS items_total
             FROM order_items GROUP BY order_id) AS i   ON i.order_id = o.order_id
LEFT   JOIN (SELECT order_id, SUM(amount) AS paid_total
             FROM payments GROUP BY order_id)    AS pay ON pay.order_id = o.order_id
GROUP  BY c.customer_id, c.first_name, c.last_name, c.country
ORDER  BY completed_revenue DESC, c.customer_id;

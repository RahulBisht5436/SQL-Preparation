-- Week 02 - Exercise 4 - Self joins, cross joins, non-equi joins and multi-table joins

-- 4.1 Every employee with their manager's name (the CEO has none, so LEFT JOIN)
-- @check 4.1 columns=employee_id,manager
SELECT e.employee_id,
       e.first_name || ' ' || e.last_name AS employee,
       e.job_title,
       m.first_name || ' ' || m.last_name AS manager
FROM   employees e
LEFT   JOIN employees m ON m.employee_id = e.manager_id
ORDER  BY e.employee_id;

-- 4.2 Employees who earn more than their manager
-- @check 4.2
SELECT e.first_name AS employee,
       e.salary     AS employee_salary,
       m.first_name AS manager,
       m.salary     AS manager_salary
FROM   employees e
JOIN   employees m ON m.employee_id = e.manager_id
WHERE  e.salary > m.salary;

-- 4.3 Managers and their number of direct reports
-- @check 4.3 columns=employee_id,direct_reports order=direct_reports
SELECT m.employee_id,
       m.first_name || ' ' || m.last_name AS manager,
       COUNT(*)                           AS direct_reports
FROM   employees m
JOIN   employees e ON e.manager_id = m.employee_id
GROUP  BY m.employee_id, m.first_name, m.last_name
ORDER  BY direct_reports DESC, m.employee_id;

-- 4.4 Who referred whom
-- @check 4.4
SELECT c.first_name || ' ' || c.last_name AS customer,
       r.first_name || ' ' || r.last_name AS referred_by
FROM   customers c
JOIN   customers r ON r.customer_id = c.referred_by_customer_id
ORDER  BY referred_by, customer;

-- 4.5 Payments collected for every method x year combination, including zero.
--     CROSS JOIN builds the full grid; LEFT JOIN attaches the facts.
-- @check 4.5
SELECT m.method,
       y.year,
       COALESCE(SUM(p.amount), 0) AS collected
FROM   (VALUES ('card'), ('upi'), ('netbanking'), ('wallet'), ('cod')) AS m (method)
CROSS  JOIN (VALUES (2023), (2024)) AS y (year)
LEFT   JOIN payments p
       ON  p.method = m.method
       AND p.paid_at >= MAKE_DATE(y.year, 1, 1)
       AND p.paid_at <  MAKE_DATE(y.year + 1, 1, 1)
       AND p.amount > 0
GROUP  BY m.method, y.year
ORDER  BY m.method, y.year;

-- 4.6 Non-equi join: put every product into a price band defined by a small lookup table
-- @check 4.6 columns=name,band
SELECT p.name,
       p.unit_price,
       b.band
FROM   products p
JOIN   (VALUES ('budget',       0.00,   99.99),
               ('mid-range',  100.00,  999.99),
               ('premium',   1000.00, 99999.99)) AS b (band, min_price, max_price)
       ON p.unit_price BETWEEN b.min_price AND b.max_price
ORDER  BY p.unit_price DESC, p.product_id;

-- 4.7 Full line-level report for 2024 completed orders: six tables
-- @check 4.7
SELECT o.order_id,
       o.order_date::date                                       AS order_day,
       c.first_name || ' ' || c.last_name                       AS customer,
       COALESCE(e.first_name || ' ' || e.last_name, 'Online')   AS sales_rep,
       p.name                                                   AS product,
       COALESCE(cat.name, 'Uncategorised')                      AS category,
       ROUND(oi.quantity * oi.unit_price * (1 - oi.discount), 2) AS line_revenue
FROM   orders o
JOIN   customers   c   ON c.customer_id = o.customer_id
LEFT   JOIN employees e ON e.employee_id = o.employee_id        -- online orders have no rep
JOIN   order_items oi  ON oi.order_id = o.order_id
JOIN   products    p   ON p.product_id = oi.product_id
LEFT   JOIN categories cat ON cat.category_id = p.category_id   -- one product has no category
WHERE  o.status IN ('delivered', 'shipped')
  AND  o.order_date >= '2024-01-01'
  AND  o.order_date <  '2025-01-01'
ORDER  BY o.order_id, line_revenue DESC;

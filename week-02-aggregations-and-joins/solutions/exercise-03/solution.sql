-- Week 02 - Exercise 3 - INNER and OUTER joins

-- 3.1 Every order with the customer's name
-- @check 3.1 columns=order_id,customer,status
SELECT o.order_id,
       o.order_date,
       c.first_name || ' ' || c.last_name AS customer,
       o.status
FROM   orders    o
JOIN   customers c ON c.customer_id = o.customer_id
ORDER  BY o.order_id;

-- 3.2 The lines of order 13 with product names and line revenue
-- @check 3.2 columns=product,quantity,unit_price,discount,line_revenue
SELECT oi.order_id,
       p.name                                                   AS product,
       oi.quantity,
       oi.unit_price,
       oi.discount,
       ROUND(oi.quantity * oi.unit_price * (1 - oi.discount), 2) AS line_revenue
FROM   order_items oi
JOIN   products    p ON p.product_id = oi.product_id
WHERE  oi.order_id = 13
ORDER  BY line_revenue DESC;

-- 3.3 Every customer with their number of orders, including zero
-- @check 3.3 columns=customer_id,orders
SELECT c.customer_id,
       c.first_name || ' ' || c.last_name AS customer,
       COUNT(o.order_id)                  AS orders      -- NOT COUNT(*): that would give 1 for customers with no orders
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
GROUP  BY c.customer_id, c.first_name, c.last_name
ORDER  BY orders DESC, c.customer_id;

-- 3.4 Customers who have never ordered (anti-join)
-- @check 3.4 columns=customer_id
SELECT c.customer_id, c.first_name, c.last_name, c.signup_date
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
WHERE  o.order_id IS NULL
ORDER  BY c.customer_id;

-- 3.5 Products that have never been ordered
-- @check 3.5
SELECT p.product_id, p.name
FROM   products p
LEFT   JOIN order_items oi ON oi.product_id = p.product_id
WHERE  oi.product_id IS NULL;

-- 3.6 Every department with its headcount, including empty departments
-- @check 3.6 columns=name,headcount
SELECT d.department_id,
       d.name,
       COUNT(e.employee_id) AS headcount
FROM   departments d
LEFT   JOIN employees e ON e.department_id = d.department_id
GROUP  BY d.department_id, d.name
ORDER  BY d.department_id;

-- 3.7 Every customer with their DELIVERED orders; customers without one still appear.
--     The status filter must be in ON. In WHERE it would turn the LEFT JOIN into an INNER JOIN.
-- @check 3.7 columns=customer_id,order_id
SELECT c.customer_id,
       c.first_name,
       o.order_id,
       o.status
FROM   customers c
LEFT   JOIN orders o
       ON  o.customer_id = c.customer_id
       AND o.status = 'delivered'
ORDER  BY c.customer_id, o.order_id;

-- The WRONG version, for comparison (drops every customer without a delivered order):
-- SELECT ... FROM customers c LEFT JOIN orders o ON o.customer_id = c.customer_id
-- WHERE o.status = 'delivered';

-- 3.8 FULL OUTER JOIN: employees without a department and departments without employees
-- @check 3.8 columns=employee_id,department_id
SELECT e.employee_id,
       e.first_name,
       d.department_id,
       d.name AS department
FROM   employees   e
FULL   JOIN departments d ON d.department_id = e.department_id
WHERE  e.employee_id IS NULL
   OR  d.department_id IS NULL;

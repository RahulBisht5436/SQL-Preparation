-- Week 03 - Exercise 1 - Subqueries as values and lists

-- 1.1 Employees earning more than the company average salary
--     The scalar subquery runs once and returns a single value (101125.00).
-- @check 1.1 columns=employee_id
SELECT employee_id, first_name, last_name, salary
FROM   employees
WHERE  salary > (SELECT AVG(salary) FROM employees)
ORDER  BY salary DESC;

-- 1.2 Every product with its distance from the average list price
-- @check 1.2 columns=product_id,diff_from_avg
SELECT product_id,
       name,
       unit_price,
       ROUND(unit_price - (SELECT AVG(unit_price) FROM products), 2) AS diff_from_avg
FROM   products
ORDER  BY diff_from_avg DESC;

-- 1.3 Products priced above every Accessories product
-- @check 1.3 columns=product_id
SELECT product_id, name, unit_price
FROM   products
WHERE  unit_price > ALL (SELECT unit_price FROM products WHERE category_id = 4)
ORDER  BY unit_price DESC;
-- Equivalent and more common: WHERE unit_price > (SELECT MAX(unit_price) FROM products WHERE category_id = 4)
-- Careful: > ALL over an EMPTY list is TRUE for every row, while > (SELECT MAX(...)) over no rows is NULL.

-- 1.4 Customers who have placed at least one order (any status)
-- @check 1.4 columns=customer_id
SELECT customer_id, first_name, last_name
FROM   customers
WHERE  customer_id IN (SELECT customer_id FROM orders)
ORDER  BY customer_id;

-- 1.5 Orders placed by customers who live in India
-- @check 1.5 columns=order_id
SELECT order_id, customer_id, order_date, status
FROM   orders
WHERE  customer_id IN (SELECT customer_id FROM customers WHERE country = 'India')
ORDER  BY order_id;

-- 1.6 The most recent order. Comparing with MAX keeps every order if two share the same timestamp,
--     which ORDER BY ... LIMIT 1 would silently hide.
-- @check 1.6 columns=order_id
SELECT order_id, customer_id, order_date
FROM   orders
WHERE  order_date = (SELECT MAX(order_date) FROM orders);

-- 1.7 Average order value (any status). Aggregate to one row per order first (derived table),
--     then average. AVG over order_items would give the average LINE value instead.
-- @check 1.7 columns=avg_order_value
SELECT ROUND(AVG(order_value), 2) AS avg_order_value,
       COUNT(*)                   AS orders
FROM  (SELECT order_id,
              SUM(quantity * unit_price * (1 - discount)) AS order_value
       FROM   order_items
       GROUP  BY order_id) AS per_order;

-- Week 03 - Exercise 6 - Set operations

-- 6.1 Customers who ordered in both 2023 and 2024 (any status)
-- @check 6.1 columns=customer_id
SELECT customer_id FROM orders WHERE order_date >= '2023-01-01' AND order_date < '2024-01-01'
INTERSECT
SELECT customer_id FROM orders WHERE order_date >= '2024-01-01' AND order_date < '2025-01-01'
ORDER  BY customer_id;

-- 6.2 Churned customers: ordered in 2023 but not in 2024
-- @check 6.2 columns=customer_id
SELECT customer_id FROM orders WHERE order_date >= '2023-01-01' AND order_date < '2024-01-01'
EXCEPT
SELECT customer_id FROM orders WHERE order_date >= '2024-01-01' AND order_date < '2025-01-01'
ORDER  BY customer_id;

-- 6.3 New customers in 2024: ordered in 2024 but never in 2023
-- @check 6.3 columns=customer_id
SELECT customer_id FROM orders WHERE order_date >= '2024-01-01' AND order_date < '2025-01-01'
EXCEPT
SELECT customer_id FROM orders WHERE order_date >= '2023-01-01' AND order_date < '2024-01-01'
ORDER  BY customer_id;

-- 6.4 One contact list of everyone: employees and customers. UNION ALL, because nobody is in both
--     and we do not want the cost of a duplicate-removing sort. Column names come from the first SELECT.
-- @check 6.4 columns=name,email,kind
SELECT first_name || ' ' || last_name AS name, LOWER(email) AS email, 'employee' AS kind FROM employees
UNION ALL
SELECT first_name || ' ' || last_name,          LOWER(email),          'customer'        FROM customers
ORDER  BY kind, name;

-- 6.5 Every city where ShopSphere has a customer or a department office (no NULLs, no duplicates)
-- @check 6.5
SELECT city FROM customers   WHERE city IS NOT NULL
UNION
SELECT location FROM departments WHERE location IS NOT NULL
ORDER  BY city;

-- 6.6 Orders that have items but no payment at all
-- @check 6.6 columns=order_id
SELECT order_id FROM order_items
EXCEPT
SELECT order_id FROM payments
ORDER  BY order_id;

-- 6.7 Reconciliation: (product, price) pairs charged on order lines that are not the product's current list price
-- @check 6.7 columns=product_id,unit_price
SELECT product_id, unit_price FROM order_items
EXCEPT
SELECT product_id, unit_price FROM products
ORDER  BY product_id;

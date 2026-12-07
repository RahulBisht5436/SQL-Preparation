-- Week 03 - Exercise 3 - The NOT IN trap

-- The BROKEN query from the exercise: returns 0 rows.
-- customers.referred_by_customer_id contains NULLs, so for every customer
--   customer_id NOT IN (1, 2, 3, 5, 6, 13, NULL, ...)
-- becomes  ... AND customer_id <> NULL  ->  UNKNOWN, and WHERE keeps only TRUE.
SELECT customer_id, first_name
FROM   customers
WHERE  customer_id NOT IN (SELECT referred_by_customer_id FROM customers);

-- 3.1 Customers who have never referred anyone: NOT EXISTS (NULL-safe by construction)
-- @check 3.1 columns=customer_id
SELECT c.customer_id, c.first_name, c.last_name
FROM   customers c
WHERE  NOT EXISTS (SELECT 1 FROM customers r WHERE r.referred_by_customer_id = c.customer_id)
ORDER  BY c.customer_id;

-- 3.2 The same with NOT IN, made safe by removing NULLs from the list
-- @check 3.2 columns=customer_id
SELECT customer_id, first_name, last_name
FROM   customers
WHERE  customer_id NOT IN (SELECT referred_by_customer_id
                           FROM   customers
                           WHERE  referred_by_customer_id IS NOT NULL)
ORDER  BY customer_id;

-- 3.3 The same as a LEFT JOIN anti-join
-- @check 3.3 columns=customer_id
SELECT c.customer_id, c.first_name, c.last_name
FROM   customers c
LEFT   JOIN customers r ON r.referred_by_customer_id = c.customer_id
WHERE  r.customer_id IS NULL
ORDER  BY c.customer_id;

-- 3.4 Employees who manage nobody. manager_id is NULL for the CEO, so NOT IN would return 0 rows.
-- @check 3.4 columns=employee_id
SELECT e.employee_id, e.first_name, e.job_title
FROM   employees e
WHERE  NOT EXISTS (SELECT 1 FROM employees r WHERE r.manager_id = e.employee_id)
ORDER  BY e.employee_id;

-- 3.5 Departments with no employees. employees.department_id is NULL for Tanvi: same trap.
-- @check 3.5 columns=name
SELECT d.department_id, d.name
FROM   departments d
WHERE  NOT EXISTS (SELECT 1 FROM employees e WHERE e.department_id = d.department_id);

-- 3.6 Products never sold in a cancelled or returned order.
--     NOT IN is SAFE here: order_items.product_id is NOT NULL, so the list can never contain NULL.
-- @check 3.6 columns=product_id
SELECT product_id, name
FROM   products
WHERE  product_id NOT IN (SELECT oi.product_id
                          FROM   order_items oi
                          JOIN   orders o ON o.order_id = oi.order_id
                          WHERE  o.status IN ('cancelled', 'returned'))
ORDER  BY product_id;

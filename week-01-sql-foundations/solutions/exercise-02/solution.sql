-- Week 01 - Exercise 2 - Filtering rows with WHERE

-- 2.1 Engineering (department 2) employees earning more than 90,000 (3 rows)
-- @check 2.1
SELECT employee_id, first_name, last_name, salary
FROM   employees
WHERE  department_id = 2
  AND  salary > 90000
ORDER  BY salary DESC;

-- 2.2 Orders that are shipped or delivered (22 rows)
-- @check 2.2
SELECT order_id, customer_id, order_date, status
FROM   orders
WHERE  status IN ('shipped', 'delivered')
ORDER  BY order_id;

-- 2.3 Products priced from 100 to 500 inclusive (6 rows). BETWEEN is inclusive on both ends.
-- @check 2.3
SELECT product_id, name, unit_price
FROM   products
WHERE  unit_price BETWEEN 100 AND 500
ORDER  BY unit_price;

-- 2.4 Gmail customers, case-insensitive (15 rows, including Neha.Gupta@Gmail.com)
-- @check 2.4
SELECT customer_id, first_name, last_name, email
FROM   customers
WHERE  email ILIKE '%@gmail.com'
ORDER  BY customer_id;
-- Portable alternative that works in every database:
--   WHERE LOWER(email) LIKE '%@gmail.com'

-- 2.5 Orders placed in calendar year 2024 (16 rows). Half-open range: includes order 30
--     placed at 2024-12-31 23:30, which BETWEEN '2024-01-01' AND '2024-12-31' would miss.
-- @check 2.5
SELECT order_id, order_date, status
FROM   orders
WHERE  order_date >= '2024-01-01'
  AND  order_date <  '2025-01-01'
ORDER  BY order_date;

-- 2.6 Indian customers who live in Mumbai or Delhi (3 rows). Parentheses are required.
-- @check 2.6
SELECT customer_id, first_name, last_name, city, country
FROM   customers
WHERE  country = 'India'
  AND  city IN ('Mumbai', 'Delhi')
ORDER  BY customer_id;

-- 2.7 Engineers of any kind hired on or after 2020-01-01 (4 rows)
-- @check 2.7
SELECT employee_id, first_name, last_name, job_title, hire_date
FROM   employees
WHERE  job_title LIKE '%Engineer%'
  AND  hire_date >= '2020-01-01'
ORDER  BY hire_date;

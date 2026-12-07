-- Week 01 - Exercise 6 - Debug six broken queries (fixed versions)
-- The broken originals are in ../../exercises/README.md. Root causes are in explanation.md.

-- A. Alias used in WHERE. Repeat the expression (3 rows).
-- @check 6.A
SELECT first_name, salary * 12 AS annual_salary
FROM   employees
WHERE  salary * 12 > 1500000;

-- B. Double quotes mean identifier, not string (3 rows)
-- @check 6.B
SELECT customer_id, first_name, city
FROM   customers
WHERE  country = 'UK';

-- C. "= NULL" is never true (12 rows)
-- @check 6.C
SELECT employee_id, first_name, job_title
FROM   employees
WHERE  commission_pct IS NULL;

-- D. AND binds tighter than OR (2 rows; the broken version returns 4)
-- @check 6.D
SELECT customer_id, first_name, city, country
FROM   customers
WHERE  country = 'India'
  AND  (city = 'Mumbai' OR city = 'London');

-- E. Integer division (20 rows; the broken version shows 0 for all but one product)
-- @check 6.E
SELECT name,
       stock_qty,
       ROUND(stock_qty * 100.0 / 300, 1) AS pct_of_capacity
FROM   products
ORDER  BY pct_of_capacity DESC, product_id;

-- F. BETWEEN on a timestamp misses the last day (2 rows; the broken version returns 1)
-- @check 6.F
SELECT order_id, order_date
FROM   orders
WHERE  order_date >= '2024-12-01'
  AND  order_date <  '2025-01-01'
ORDER  BY order_date;

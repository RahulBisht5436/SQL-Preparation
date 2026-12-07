-- Week 01 - Exercise 4 - Sorting, CASE and built-in functions

-- 4.1 Top 5 highest-paid employees; ties broken by employee_id so the result is deterministic
-- @check 4.1 order=salary
SELECT employee_id, first_name, last_name, salary
FROM   employees
ORDER  BY salary DESC, employee_id
LIMIT  5;

-- 4.2 Products by category, uncategorised products first, then most expensive first (20 rows)
-- @check 4.2 order=category_id,unit_price
SELECT product_id, name, category_id, unit_price
FROM   products
ORDER  BY category_id NULLS FIRST, unit_price DESC, product_id;

-- 4.3 Price band for every product (20 rows: 2 premium, 10 mid-range, 8 budget)
-- @check 4.3
SELECT product_id,
       name,
       unit_price,
       CASE
           WHEN unit_price >= 1000 THEN 'premium'
           WHEN unit_price >= 100  THEN 'mid-range'
           ELSE 'budget'
       END AS price_band
FROM   products
ORDER  BY unit_price DESC, product_id;

-- 4.4 Normalised email and email domain (20 rows; domains are all lower-case)
-- @check 4.4 order=email_domain
SELECT customer_id,
       UPPER(last_name) || ', ' || first_name   AS display_name,
       LOWER(email)                             AS email_normalised,
       SPLIT_PART(LOWER(email), '@', 2)         AS email_domain
FROM   customers
ORDER  BY email_domain, customer_id;

-- 4.5 Date parts of each order (30 rows)
-- @check 4.5
SELECT order_id,
       order_date::date                     AS order_day,
       EXTRACT(YEAR FROM order_date)        AS order_year,
       EXTRACT(MONTH FROM order_date)       AS order_month,
       TO_CHAR(order_date, 'FMDay')         AS weekday,
       DATE_TRUNC('month', order_date)::date AS month_start
FROM   orders
ORDER  BY order_date;

-- 4.6 Completed years of service as of 2025-01-01 (a fixed date keeps the answer reproducible)
-- @check 4.6 order=years_of_service
SELECT employee_id,
       first_name,
       hire_date,
       EXTRACT(YEAR FROM AGE(DATE '2025-01-01', hire_date))::int AS years_of_service
FROM   employees
ORDER  BY years_of_service DESC, employee_id;

-- 4.7 Page 2 of the catalogue, 5 products per page, sorted by name
-- @check 4.7 order=name
SELECT product_id, name, unit_price
FROM   products
ORDER  BY name, product_id
LIMIT  5 OFFSET 5;

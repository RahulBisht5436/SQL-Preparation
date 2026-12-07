-- Week 01 - Exercise 1 - First queries: choosing columns
-- Run: psql -U postgres -d sql_practice -f solution.sql

-- 1.1 Everything in departments (6 rows). SELECT * is fine for exploration.
-- @check 1.1
SELECT *
FROM   departments;

-- 1.2 Selected employee columns (16 rows)
-- @check 1.2
SELECT first_name,
       last_name,
       job_title,
       salary
FROM   employees;

-- 1.3 Computed columns with aliases (16 rows)
-- @check 1.3
SELECT first_name || ' ' || last_name AS full_name,
       job_title,
       salary                         AS annual_salary,
       ROUND(salary / 12, 2)          AS monthly_salary
FROM   employees;

-- 1.4 Unique countries (5 rows)
-- @check 1.4
SELECT DISTINCT country
FROM   customers
ORDER  BY country;

-- 1.5 Unique (country, city) pairs (18 rows). DISTINCT applies to the whole row,
--     and the NULL cities collapse into one group per country.
-- @check 1.5 order=country,city
SELECT DISTINCT country, city
FROM   customers
ORDER  BY country, city;

-- 1.6 Product margin and margin percentage (20 rows)
-- @check 1.6 order=margin_pct
SELECT name,
       unit_price,
       unit_cost,
       unit_price - unit_cost                                    AS margin,
       ROUND((unit_price - unit_cost) / unit_price * 100, 1)     AS margin_pct
FROM   products
ORDER  BY margin_pct DESC, product_id;

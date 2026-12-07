-- Week 02 - Exercise 2 - GROUP BY and HAVING

-- 2.1 Headcount and average salary per department id, including the NULL group
-- @check 2.1
SELECT department_id,
       COUNT(*)              AS headcount,
       ROUND(AVG(salary), 2) AS avg_salary
FROM   employees
GROUP  BY department_id
ORDER  BY department_id NULLS LAST;

-- 2.2 Customers per country, largest first
-- @check 2.2 order=customers
SELECT country,
       COUNT(*) AS customers
FROM   customers
GROUP  BY country
ORDER  BY customers DESC, country;

-- 2.3 Order value per order, only orders worth more than 1,000 (any status)
-- @check 2.3 order=order_value
SELECT order_id,
       ROUND(SUM(quantity * unit_price * (1 - discount)), 2) AS order_value
FROM   order_items
GROUP  BY order_id
HAVING SUM(quantity * unit_price * (1 - discount)) > 1000
ORDER  BY order_value DESC;

-- 2.4 Monthly order counts in 2024 (half-open range, then group by month)
-- @check 2.4
SELECT DATE_TRUNC('month', order_date)::date AS month,
       COUNT(*)                              AS orders,
       COUNT(*) FILTER (WHERE status IN ('delivered', 'shipped')) AS completed_orders
FROM   orders
WHERE  order_date >= '2024-01-01'
  AND  order_date <  '2025-01-01'
GROUP  BY DATE_TRUNC('month', order_date)
ORDER  BY month;

-- 2.5 Customers who placed more than 2 orders (any status)
-- @check 2.5
SELECT customer_id,
       COUNT(*) AS orders
FROM   orders
GROUP  BY customer_id
HAVING COUNT(*) > 2
ORDER  BY orders DESC, customer_id;

-- 2.6 Payment methods: number of payments and total collected, excluding refunds
-- @check 2.6 order=collected
SELECT method,
       COUNT(*)    AS payments,
       SUM(amount) AS collected
FROM   payments
WHERE  amount > 0                 -- row filter: belongs in WHERE, not HAVING
GROUP  BY method
ORDER  BY collected DESC;

-- 2.7 Salaries shared by more than one employee
-- @check 2.7 columns=salary
SELECT salary,
       COUNT(*)                                          AS employees,
       STRING_AGG(first_name, ', ' ORDER BY first_name)  AS who
FROM   employees
GROUP  BY salary
HAVING COUNT(*) > 1;

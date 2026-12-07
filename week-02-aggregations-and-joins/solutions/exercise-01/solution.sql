-- Week 02 - Exercise 1 - Aggregate functions

-- 1.1 Three different counts on one table
-- @check 1.1
SELECT COUNT(*)                AS customers,           -- 20: rows
       COUNT(city)             AS customers_with_city, -- 18: non-NULL values
       COUNT(DISTINCT country) AS countries            -- 5:  distinct non-NULL values
FROM   customers;

-- 1.2 Salary statistics
-- @check 1.2
SELECT SUM(salary)            AS total_payroll,
       ROUND(AVG(salary), 2)  AS avg_salary,
       MIN(salary)            AS min_salary,
       MAX(salary)            AS max_salary,
       MAX(salary) - MIN(salary) AS salary_range
FROM   employees;

-- 1.3 Order activity
-- @check 1.3
SELECT COUNT(*)                    AS orders,
       COUNT(DISTINCT customer_id) AS ordering_customers,
       MIN(order_date)             AS first_order,
       MAX(order_date)             AS last_order
FROM   orders;

-- 1.4 Total revenue from delivered and shipped orders
-- @check 1.4
SELECT ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS revenue
FROM   order_items oi
WHERE  oi.order_id IN (SELECT order_id FROM orders WHERE status IN ('delivered', 'shipped'));
-- Joins (Exercise 3) are the more common way to write this; IN with a subquery is previewed here
-- and covered properly in Week 03.

-- 1.5 Order counts by status, pivoted into one row with FILTER
-- @check 1.5 columns=pending,shipped,delivered,cancelled,returned
SELECT COUNT(*) FILTER (WHERE status = 'pending')   AS pending,
       COUNT(*) FILTER (WHERE status = 'shipped')   AS shipped,
       COUNT(*) FILTER (WHERE status = 'delivered') AS delivered,
       COUNT(*) FILTER (WHERE status = 'cancelled') AS cancelled,
       COUNT(*) FILTER (WHERE status = 'returned')  AS returned,
       COUNT(*)                                     AS total
FROM   orders;

-- Portable version (MySQL, SQL Server, Oracle have no FILTER clause)
SELECT SUM(CASE WHEN status = 'pending' THEN 1 ELSE 0 END) AS pending,
       SUM(CASE WHEN status = 'shipped' THEN 1 ELSE 0 END) AS shipped
FROM   orders;

-- 1.6 Two different "average commission" answers
-- @check 1.6
SELECT ROUND(AVG(commission_pct), 4)              AS avg_of_those_with_commission,  -- 4 values
       ROUND(AVG(COALESCE(commission_pct, 0)), 4) AS avg_across_all_employees       -- 16 values
FROM   employees;

-- 1.7 Aggregates over zero rows: COUNT gives 0, SUM gives NULL
-- @check 1.7
SELECT COUNT(*)                      AS orders_in_2030,
       SUM(oi.quantity)              AS units_sum,
       COALESCE(SUM(oi.quantity), 0) AS units_sum_safe
FROM   order_items oi
WHERE  oi.order_id IN (SELECT order_id FROM orders WHERE order_date >= '2030-01-01');

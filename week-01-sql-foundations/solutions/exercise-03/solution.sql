-- Week 01 - Exercise 3 - NULL and three-valued logic

-- 3.1 Customers with no city recorded (2 rows)
-- @check 3.1
SELECT customer_id, first_name, last_name, country
FROM   customers
WHERE  city IS NULL;

-- 3.2 Employees not assigned to any department (1 row)
-- @check 3.2
SELECT employee_id, first_name, last_name, job_title
FROM   employees
WHERE  department_id IS NULL;

-- 3.3 Customers NOT in Mumbai, including those whose city is unknown (18 rows)
--     The naive  WHERE city <> 'Mumbai'  returns only 16: the two NULL cities evaluate to UNKNOWN.
-- @check 3.3
SELECT customer_id, first_name, city
FROM   customers
WHERE  city <> 'Mumbai' OR city IS NULL
ORDER  BY customer_id;

-- Equivalent null-safe form (standard SQL, supported by PostgreSQL):
SELECT customer_id, first_name, city
FROM   customers
WHERE  city IS DISTINCT FROM 'Mumbai'
ORDER  BY customer_id;

-- 3.4 Display city, replacing NULL with 'Unknown' (20 rows)
-- @check 3.4
SELECT customer_id,
       first_name,
       COALESCE(city, 'Unknown') AS city
FROM   customers
ORDER  BY customer_id;

-- 3.5 Total compensation, treating a missing commission as zero (16 rows)
--     Without COALESCE, salary * (1 + NULL) is NULL for 12 employees.
-- @check 3.5 order=total_comp
SELECT employee_id,
       first_name,
       salary,
       commission_pct,
       salary * (1 + COALESCE(commission_pct, 0)) AS total_comp
FROM   employees
ORDER  BY total_comp DESC, employee_id;

-- 3.6 Predict, then run. Each returns a different count.
SELECT COUNT(*) FROM employees WHERE commission_pct <> 0.10;                         -- 2
SELECT COUNT(*) FROM employees WHERE NOT (commission_pct = 0.10);                    -- 2
SELECT COUNT(*) FROM employees WHERE commission_pct IS DISTINCT FROM 0.10;           -- 14

-- 3.7 Online orders, i.e. orders with no sales rep (9 rows)
-- @check 3.7
SELECT order_id, customer_id, order_date, status
FROM   orders
WHERE  employee_id IS NULL
ORDER  BY order_id;

-- 3.8 NULLIF: average line value per unit, never dividing by zero.
--     quantity is never 0 in this data, but production code must not assume it.
-- @check 3.8
SELECT order_id,
       product_id,
       quantity * unit_price                          AS line_value,
       quantity * unit_price / NULLIF(quantity, 0)    AS value_per_unit
FROM   order_items
WHERE  order_id = 3;

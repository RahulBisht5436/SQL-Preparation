-- Week 04 - Exercise 5 - Classic interview puzzles

-- 5.1 The third-highest distinct salary in the company
-- @check 5.1 columns=salary
WITH ranked AS (
    SELECT salary, DENSE_RANK() OVER (ORDER BY salary DESC) AS salary_rank
    FROM   employees
)
SELECT DISTINCT salary
FROM   ranked
WHERE  salary_rank = 3;
-- Without window functions: SELECT DISTINCT salary FROM employees ORDER BY salary DESC OFFSET 2 LIMIT 1;

-- 5.2 Deduplication pattern: keep exactly one row per customer, their latest order
-- @check 5.2 columns=customer_id,order_id
WITH ranked AS (
    SELECT order_id, customer_id, order_date, status,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date DESC, order_id DESC) AS rn
    FROM   orders
)
SELECT customer_id, order_id, order_date, status
FROM   ranked
WHERE  rn = 1
ORDER  BY customer_id;
-- The same pattern deletes duplicates in place:
--   DELETE FROM t WHERE id IN (SELECT id FROM (SELECT id, ROW_NUMBER() OVER (PARTITION BY key ORDER BY id) rn FROM t) x WHERE rn > 1);

-- 5.3 Gaps and islands: runs of consecutive orders (by order_id) with the same status.
--     The difference of two row numbers is constant within a run and changes when the run breaks.
-- @check 5.3 columns=status,first_order_id,last_order_id,orders order=first_order_id
WITH numbered AS (
    SELECT order_id, status,
           ROW_NUMBER() OVER (ORDER BY order_id)
         - ROW_NUMBER() OVER (PARTITION BY status ORDER BY order_id) AS island
    FROM   orders
)
SELECT status,
       MIN(order_id) AS first_order_id,
       MAX(order_id) AS last_order_id,
       COUNT(*)      AS orders
FROM   numbered
GROUP  BY status, island
ORDER  BY first_order_id;

-- 5.4 The longest quiet period: the largest number of days between two consecutive orders (company-wide)
-- @check 5.4 columns=previous_order_id,order_id,gap_days
WITH gaps AS (
    SELECT LAG(order_id) OVER (ORDER BY order_date)                          AS previous_order_id,
           order_id,
           order_date::date - LAG(order_date::date) OVER (ORDER BY order_date) AS gap_days
    FROM   orders
)
SELECT previous_order_id, order_id, gap_days
FROM   gaps
WHERE  gap_days = (SELECT MAX(gap_days) FROM gaps);

-- 5.5 Median and average value of completed orders. PERCENTILE_CONT is an ordered-set aggregate.
-- @check 5.5 columns=median_order_value,avg_order_value
WITH order_values AS (
    SELECT o.order_id,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS order_value
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.order_id
)
SELECT ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY order_value)::numeric, 2) AS median_order_value,
       ROUND(AVG(order_value), 2)                                                  AS avg_order_value
FROM   order_values;

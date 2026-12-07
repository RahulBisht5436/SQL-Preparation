-- Week 04 - Exercise 3 - Comparing rows: LAG, LEAD, FIRST_VALUE, LAST_VALUE

-- 3.1 Every order with the date of the same customer's previous order and the days in between
-- @check 3.1 columns=order_id,previous_order_date,days_since_previous
SELECT order_id,
       customer_id,
       order_date::date                                                         AS order_day,
       LAG(order_date::date) OVER (PARTITION BY customer_id ORDER BY order_date) AS previous_order_date,
       order_date::date
         - LAG(order_date::date) OVER (PARTITION BY customer_id ORDER BY order_date) AS days_since_previous
FROM   orders
ORDER  BY customer_id, order_date;

-- 3.2 Monthly completed revenue for 2023-2024 with the previous month and the change.
--     Build the full calendar first: LAG over months that have no row would compare with the wrong month.
-- @check 3.2 columns=month,revenue,prev_revenue,change order=month
WITH months AS (
    SELECT generate_series(DATE '2023-01-01', DATE '2024-12-01', INTERVAL '1 month')::date AS month
),
monthly AS (
    SELECT DATE_TRUNC('month', o.order_date)::date               AS month,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount))  AS revenue
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY 1
),
filled AS (
    SELECT m.month, COALESCE(ROUND(r.revenue, 2), 0) AS revenue
    FROM   months m
    LEFT   JOIN monthly r ON r.month = m.month
)
SELECT month,
       revenue,
       LAG(revenue) OVER (ORDER BY month)           AS prev_revenue,
       revenue - LAG(revenue) OVER (ORDER BY month) AS change
FROM   filled
ORDER  BY month;

-- 3.3 Every order with the id of the same customer's next order (NULL for their latest)
-- @check 3.3 columns=order_id,next_order_id
SELECT order_id,
       customer_id,
       LEAD(order_id) OVER (PARTITION BY customer_id ORDER BY order_date) AS next_order_id
FROM   orders
ORDER  BY customer_id, order_date;

-- 3.4 Every employee, in hiring order, with the previous hire's name and the salary difference
-- @check 3.4 columns=employee_id,previous_hire,salary_change
SELECT employee_id,
       first_name,
       hire_date,
       salary,
       LAG(first_name) OVER (ORDER BY hire_date)          AS previous_hire,
       salary - LAG(salary) OVER (ORDER BY hire_date)     AS salary_change
FROM   employees
ORDER  BY hire_date;

-- 3.5 Each customer's first and latest order id.
--     LAST_VALUE needs an explicit frame: with ORDER BY, the default frame ends at the CURRENT ROW,
--     so LAST_VALUE would simply return the current row.
-- @check 3.5 columns=customer_id,first_order_id,last_order_id
SELECT DISTINCT
       customer_id,
       FIRST_VALUE(order_id) OVER w AS first_order_id,
       LAST_VALUE(order_id)  OVER w AS last_order_id
FROM   orders
WINDOW w AS (PARTITION BY customer_id ORDER BY order_date
             ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
ORDER  BY customer_id;

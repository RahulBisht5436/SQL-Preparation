-- Week 04 - Exercise 4 - Running totals, moving averages and frames

-- 4.1 Running total of completed revenue, order by order. The last row equals total revenue (18738.25).
-- @check 4.1 columns=order_id,order_value,running_total order=running_total
WITH order_values AS (
    SELECT o.order_id,
           o.order_date,
           ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS order_value
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.order_id, o.order_date
)
SELECT order_id,
       order_date,
       order_value,
       SUM(order_value) OVER (ORDER BY order_date) AS running_total
FROM   order_values
ORDER  BY order_date;

-- 4.2 Each customer's running total of completed revenue (resets for every customer)
-- @check 4.2 columns=order_id,customer_running_total
WITH order_values AS (
    SELECT o.order_id, o.customer_id, o.order_date,
           ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS order_value
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.order_id, o.customer_id, o.order_date
)
SELECT customer_id,
       order_id,
       order_value,
       SUM(order_value) OVER (PARTITION BY customer_id ORDER BY order_date) AS customer_running_total
FROM   order_values
ORDER  BY customer_id, order_date;

-- 4.3 Three-month moving average of monthly completed revenue, 2023-2024, empty months counted as 0.
--     ROWS BETWEEN 2 PRECEDING AND CURRENT ROW = this month and the two before it (fewer at the start).
-- @check 4.3 columns=month,revenue,moving_avg_3m order=month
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
       ROUND(AVG(revenue) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS moving_avg_3m
FROM   filled
ORDER  BY month;

-- 4.4 ROWS vs RANGE. Running payroll in salary order (lowest first):
--     ROWS adds one row at a time (ties broken by employee_id); RANGE (the default) adds all peers with the
--     same salary at once, so Divya and Rahul (48,000 each) both show the total including BOTH of them.
-- @check 4.4 columns=employee_id,running_rows,running_range
SELECT employee_id,
       first_name,
       salary,
       SUM(salary) OVER (ORDER BY salary, employee_id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_rows,
       SUM(salary) OVER (ORDER BY salary)                                                             AS running_range
FROM   employees
ORDER  BY salary, employee_id;

-- 4.5 Pareto: products by completed revenue (highest first, ties by product name) with the cumulative
--     percentage of total revenue.
-- @check 4.5 columns=product,revenue,cumulative_pct order=cumulative_pct
WITH product_revenue AS (
    SELECT p.name AS product,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS revenue
    FROM   order_items oi
    JOIN   orders   o ON o.order_id = oi.order_id
    JOIN   products p ON p.product_id = oi.product_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY p.name
)
SELECT product,
       ROUND(revenue, 2) AS revenue,
       ROUND(100 * SUM(revenue) OVER (ORDER BY revenue DESC, product ROWS UNBOUNDED PRECEDING)
                 / SUM(revenue) OVER (), 1) AS cumulative_pct
FROM   product_revenue
ORDER  BY revenue DESC, product;

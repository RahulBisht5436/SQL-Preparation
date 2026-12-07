-- Week 04 - Exercise 2 - Ranking

-- 2.1 The three ranking functions side by side. Divya and Rahul share 48,000:
--     ROW_NUMBER still gives them different numbers (15 and 16, broken by employee_id); RANK and DENSE_RANK
--     give both 15. A 17th, lower-paid employee would get RANK 17 (16 is skipped) but DENSE_RANK 16.
-- @check 2.1 columns=employee_id,rn,rnk,dense_rnk order=rn
SELECT employee_id,
       first_name,
       salary,
       ROW_NUMBER() OVER (ORDER BY salary DESC, employee_id) AS rn,
       RANK()       OVER (ORDER BY salary DESC)              AS rnk,
       DENSE_RANK() OVER (ORDER BY salary DESC)              AS dense_rnk
FROM   employees
ORDER  BY rn;

-- 2.2 The highest-paid employee in each department (ties kept), employees without a department excluded.
--     A window function cannot appear in WHERE (it is computed after WHERE), so rank in a CTE and filter outside.
-- @check 2.2 columns=employee_id
WITH ranked AS (
    SELECT e.employee_id, e.first_name, d.name AS department, e.salary,
           RANK() OVER (PARTITION BY e.department_id ORDER BY e.salary DESC) AS salary_rank
    FROM   employees e
    JOIN   departments d ON d.department_id = e.department_id
)
SELECT employee_id, first_name, department, salary
FROM   ranked
WHERE  salary_rank = 1
ORDER  BY department;

-- 2.3 The top 2 products by completed revenue in each category (Uncategorised included)
-- @check 2.3 columns=category,product,revenue
WITH product_revenue AS (
    SELECT COALESCE(cat.name, 'Uncategorised')                           AS category,
           p.name                                                        AS product,
           ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS revenue
    FROM   order_items oi
    JOIN   orders   o ON o.order_id = oi.order_id
    JOIN   products p ON p.product_id = oi.product_id
    LEFT   JOIN categories cat ON cat.category_id = p.category_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY COALESCE(cat.name, 'Uncategorised'), p.name
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY category ORDER BY revenue DESC, product) AS rn
    FROM   product_revenue
)
SELECT category, product, revenue
FROM   ranked
WHERE  rn <= 2
ORDER  BY category, revenue DESC;

-- 2.4 The second-highest distinct salary in each department (departments with only one salary have none)
-- @check 2.4 columns=department_id,salary
WITH distinct_salaries AS (
    SELECT DISTINCT department_id, salary
    FROM   employees
    WHERE  department_id IS NOT NULL
),
ranked AS (
    SELECT department_id, salary,
           DENSE_RANK() OVER (PARTITION BY department_id ORDER BY salary DESC) AS salary_rank
    FROM   distinct_salaries
)
SELECT department_id, salary
FROM   ranked
WHERE  salary_rank = 2
ORDER  BY department_id;

-- 2.5 Salary quartiles: NTILE(4) over salary, highest first, ties broken by employee_id
-- @check 2.5 columns=employee_id,quartile
SELECT employee_id,
       first_name,
       salary,
       NTILE(4) OVER (ORDER BY salary DESC, employee_id) AS quartile
FROM   employees
ORDER  BY quartile, salary DESC, employee_id;

-- 2.6 Customers ranked by lifetime completed revenue (DENSE_RANK; customers without completed revenue excluded)
-- @check 2.6 columns=customer_id,revenue,revenue_rank order=revenue_rank
WITH customer_revenue AS (
    SELECT o.customer_id,
           ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS revenue
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.customer_id
)
SELECT customer_id,
       revenue,
       DENSE_RANK() OVER (ORDER BY revenue DESC) AS revenue_rank
FROM   customer_revenue
ORDER  BY revenue_rank, customer_id;

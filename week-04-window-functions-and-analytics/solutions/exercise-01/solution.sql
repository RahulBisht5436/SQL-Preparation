-- Week 04 - Exercise 1 - Aggregates that keep detail

-- 1.1 Every employee next to their department's average salary, and the difference.
--     PARTITION BY treats NULL as one partition, so Tanvi (no department) is compared with herself.
-- @check 1.1 columns=employee_id,dept_avg,diff_from_dept_avg
SELECT employee_id,
       first_name,
       department_id,
       salary,
       ROUND(AVG(salary) OVER (PARTITION BY department_id), 2)          AS dept_avg,
       ROUND(salary - AVG(salary) OVER (PARTITION BY department_id), 2) AS diff_from_dept_avg
FROM   employees
ORDER  BY department_id NULLS LAST, salary DESC;

-- 1.2 Each employee's share of their department's payroll (percent, 1 decimal)
-- @check 1.2 columns=employee_id,pct_of_dept
SELECT employee_id,
       first_name,
       department_id,
       salary,
       ROUND(100 * salary / SUM(salary) OVER (PARTITION BY department_id), 1) AS pct_of_dept
FROM   employees
ORDER  BY department_id NULLS LAST, pct_of_dept DESC;

-- 1.3 Every order line with its order's total and the line's share of that total
-- @check 1.3 columns=order_id,product_id,line_revenue,order_total,pct_of_order
SELECT order_id,
       product_id,
       ROUND(quantity * unit_price * (1 - discount), 2)                                    AS line_revenue,
       ROUND(SUM(quantity * unit_price * (1 - discount)) OVER (PARTITION BY order_id), 2) AS order_total,
       ROUND(100 * quantity * unit_price * (1 - discount)
                 / SUM(quantity * unit_price * (1 - discount)) OVER (PARTITION BY order_id), 1) AS pct_of_order
FROM   order_items
ORDER  BY order_id, line_revenue DESC;

-- 1.4 Every product with the number of products in its category and the category's average price
-- @check 1.4 columns=product_id,products_in_category,category_avg_price
SELECT product_id,
       name,
       category_id,
       unit_price,
       COUNT(*)        OVER (PARTITION BY category_id)          AS products_in_category,
       ROUND(AVG(unit_price) OVER (PARTITION BY category_id), 2) AS category_avg_price
FROM   products
ORDER  BY category_id NULLS LAST, unit_price DESC;

-- 1.5 Each employee's share of the whole company payroll. OVER () = one window over every row.
-- @check 1.5 columns=employee_id,pct_of_payroll order=pct_of_payroll
SELECT employee_id,
       first_name,
       salary,
       SUM(salary) OVER ()                               AS company_payroll,
       ROUND(100 * salary / SUM(salary) OVER (), 2)      AS pct_of_payroll
FROM   employees
ORDER  BY pct_of_payroll DESC, employee_id;

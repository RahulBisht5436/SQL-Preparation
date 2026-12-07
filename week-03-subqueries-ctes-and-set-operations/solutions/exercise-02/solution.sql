-- Week 03 - Exercise 2 - Correlated subqueries, EXISTS and LATERAL

-- 2.1 Employees who earn more than the average of their OWN department (correlated subquery)
--     Tanvi has no department: e2.department_id = NULL is never true, so her average is NULL and she drops out.
-- @check 2.1 columns=employee_id
SELECT e.employee_id, e.first_name, e.department_id, e.salary
FROM   employees e
WHERE  e.salary > (SELECT AVG(e2.salary)
                   FROM   employees e2
                   WHERE  e2.department_id = e.department_id)
ORDER  BY e.department_id, e.salary DESC;

-- 2.2 Each customer's most recent order
-- @check 2.2 columns=customer_id,order_id
SELECT o.customer_id, o.order_id, o.order_date, o.status
FROM   orders o
WHERE  o.order_date = (SELECT MAX(o2.order_date)
                       FROM   orders o2
                       WHERE  o2.customer_id = o.customer_id)
ORDER  BY o.customer_id;

-- 2.3 Customers with at least one delivered order (semi-join with EXISTS)
-- @check 2.3 columns=customer_id
SELECT c.customer_id, c.first_name, c.last_name
FROM   customers c
WHERE  EXISTS (SELECT 1
               FROM   orders o
               WHERE  o.customer_id = c.customer_id
                 AND  o.status = 'delivered')
ORDER  BY c.customer_id;

-- 2.4 Products that have never been ordered (anti-join with NOT EXISTS)
-- @check 2.4 columns=product_id
SELECT p.product_id, p.name
FROM   products p
WHERE  NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.product_id = p.product_id);

-- 2.5 Every employee with the number of people who report directly to them (0 included)
--     A scalar subquery in SELECT returns COUNT = 0 for non-managers; a join + GROUP BY would need a LEFT JOIN.
-- @check 2.5 columns=employee_id,direct_reports
SELECT e.employee_id,
       e.first_name,
       (SELECT COUNT(*) FROM employees r WHERE r.manager_id = e.employee_id) AS direct_reports
FROM   employees e
ORDER  BY direct_reports DESC, e.employee_id;

-- 2.6 Relational division: customers who have bought (any status) from EVERY sub-category of Electronics.
--     Read it as a double negative: there is no Electronics sub-category this customer has NOT bought from.
-- @check 2.6 columns=customer_id
SELECT c.customer_id, c.first_name, c.last_name
FROM   customers c
WHERE  NOT EXISTS (
         SELECT 1
         FROM   categories cat
         WHERE  cat.parent_category_id = (SELECT category_id FROM categories WHERE name = 'Electronics')
           AND  NOT EXISTS (
                  SELECT 1
                  FROM   orders o
                  JOIN   order_items oi ON oi.order_id = o.order_id
                  JOIN   products p     ON p.product_id = oi.product_id
                  WHERE  o.customer_id = c.customer_id
                    AND  p.category_id = cat.category_id));

-- Alternative with counting: customers whose number of distinct Electronics sub-categories bought
-- equals the number of Electronics sub-categories.
--   SELECT o.customer_id FROM orders o JOIN order_items oi USING (order_id) JOIN products p USING (product_id)
--   JOIN categories cat ON cat.category_id = p.category_id AND cat.parent_category_id = 1
--   GROUP BY o.customer_id
--   HAVING COUNT(DISTINCT p.category_id) = (SELECT COUNT(*) FROM categories WHERE parent_category_id = 1);

-- 2.7 The two most expensive products in every category (top-N per group with LATERAL).
--     CROSS JOIN LATERAL drops categories with no products (Toys); LEFT JOIN LATERAL ... ON TRUE would keep them.
-- @check 2.7 columns=category,product
SELECT c.name AS category,
       p.name AS product,
       p.unit_price
FROM   categories c
CROSS  JOIN LATERAL (SELECT name, unit_price
                     FROM   products
                     WHERE  products.category_id = c.category_id
                     ORDER  BY unit_price DESC, product_id
                     LIMIT  2) AS p
ORDER  BY c.name, p.unit_price DESC;

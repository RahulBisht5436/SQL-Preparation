-- Week 03 - Exercise 5 - Recursive CTEs

-- 5.1 Warm-up: the numbers 1 to 10
-- @check 5.1
WITH RECURSIVE numbers (n) AS (
    SELECT 1                          -- anchor: the first row
    UNION ALL
    SELECT n + 1 FROM numbers         -- recursive member: built from the previous iteration's rows
    WHERE  n < 10                     -- termination: no new rows, recursion stops
)
SELECT n FROM numbers;

-- 5.2 The whole org chart: level (CEO = 1) and the path from the CEO, e.g. "Aarav > Priya > Rohan"
--     first_name is VARCHAR(50); cast the anchor to TEXT so the recursive member's longer strings fit the column type.
-- @check 5.2 columns=employee_id,level,path order=path
WITH RECURSIVE org AS (
    SELECT employee_id, first_name, manager_id,
           1                 AS level,
           first_name::text  AS path
    FROM   employees
    WHERE  manager_id IS NULL
    UNION ALL
    SELECT e.employee_id, e.first_name, e.manager_id,
           o.level + 1,
           o.path || ' > ' || e.first_name
    FROM   employees e
    JOIN   org o ON e.manager_id = o.employee_id
)
SELECT employee_id, first_name, level, path
FROM   org
ORDER  BY path;

-- 5.3 Everyone who reports to Priya (employee 2), directly or indirectly, not including Priya
-- @check 5.3 columns=employee_id
WITH RECURSIVE team AS (
    SELECT employee_id, first_name, manager_id
    FROM   employees
    WHERE  manager_id = 2
    UNION ALL
    SELECT e.employee_id, e.first_name, e.manager_id
    FROM   employees e
    JOIN   team t ON e.manager_id = t.employee_id
)
SELECT employee_id, first_name, manager_id
FROM   team
ORDER  BY employee_id;

-- 5.4 Vikram's (employee 5) reporting chain upwards to the CEO. steps_up: 0 = Vikram, 1 = his manager, ...
-- @check 5.4 columns=employee_id,steps_up order=steps_up
WITH RECURSIVE chain AS (
    SELECT employee_id, first_name, job_title, manager_id, 0 AS steps_up
    FROM   employees
    WHERE  employee_id = 5
    UNION ALL
    SELECT m.employee_id, m.first_name, m.job_title, m.manager_id, c.steps_up + 1
    FROM   employees m
    JOIN   chain c ON m.employee_id = c.manager_id
)
SELECT employee_id, first_name, job_title, steps_up
FROM   chain
ORDER  BY steps_up;

-- 5.5 Every category with its full path, e.g. "Electronics > Computers"
-- @check 5.5 columns=category_id,path
WITH RECURSIVE tree AS (
    SELECT category_id, name, name::text AS path, 1 AS depth
    FROM   categories
    WHERE  parent_category_id IS NULL
    UNION ALL
    SELECT c.category_id, c.name, t.path || ' > ' || c.name, t.depth + 1
    FROM   categories c
    JOIN   tree t ON c.parent_category_id = t.category_id
)
SELECT category_id, path, depth
FROM   tree
ORDER  BY path;

-- 5.6 Total team size of every manager: direct AND indirect reports.
--     Build every (manager, subordinate) pair by walking up from each employee, then count per manager.
-- @check 5.6 columns=employee_id,team_size order=team_size
WITH RECURSIVE reports_to AS (
    SELECT manager_id AS boss_id, employee_id
    FROM   employees
    WHERE  manager_id IS NOT NULL
    UNION ALL
    SELECT e.manager_id, r.employee_id
    FROM   reports_to r
    JOIN   employees e ON e.employee_id = r.boss_id
    WHERE  e.manager_id IS NOT NULL
)
SELECT b.employee_id,
       b.first_name,
       COUNT(*) AS team_size
FROM   reports_to r
JOIN   employees b ON b.employee_id = r.boss_id
GROUP  BY b.employee_id, b.first_name
ORDER  BY team_size DESC, b.employee_id;

-- 5.7 Completed revenue for every month of 2024, including months with none.
--     A recursive CTE builds the calendar; generate_series(DATE '2024-01-01', DATE '2024-12-01', INTERVAL '1 month')
--     is the idiomatic PostgreSQL shortcut.
-- @check 5.7 columns=month,revenue order=month
WITH RECURSIVE months AS (
    SELECT DATE '2024-01-01' AS month
    UNION ALL
    SELECT (month + INTERVAL '1 month')::date
    FROM   months
    WHERE  month < DATE '2024-12-01'
),
monthly_revenue AS (
    SELECT DATE_TRUNC('month', o.order_date)::date               AS month,
           SUM(oi.quantity * oi.unit_price * (1 - oi.discount))  AS revenue
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
      AND  o.order_date >= '2024-01-01'
      AND  o.order_date <  '2025-01-01'
    GROUP  BY DATE_TRUNC('month', o.order_date)
)
SELECT m.month,
       COALESCE(ROUND(r.revenue, 2), 0) AS revenue
FROM   months m
LEFT   JOIN monthly_revenue r ON r.month = m.month
ORDER  BY m.month;

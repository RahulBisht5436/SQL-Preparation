-- Week 03 - Exercise 7 - Mini-capstone: first and second orders (cohort basics)
-- All orders count here, whatever their status: the question is about customer behaviour, not revenue.

-- 7.1 Every customer who has ordered: first order date, second order date (NULL if none), days between.
--     LATERAL runs a small "top-N" query per customer. LEFT JOIN LATERAL ... ON TRUE keeps one-order customers.
-- @check 7.1 columns=customer_id,first_order,second_order,days_to_second
SELECT c.customer_id,
       c.first_name || ' ' || c.last_name           AS customer,
       f.order_date::date                           AS first_order,
       s.order_date::date                           AS second_order,
       s.order_date::date - f.order_date::date      AS days_to_second
FROM   customers c
CROSS  JOIN LATERAL (SELECT order_date FROM orders o
                     WHERE  o.customer_id = c.customer_id
                     ORDER  BY order_date LIMIT 1) AS f
LEFT   JOIN LATERAL (SELECT order_date FROM orders o
                     WHERE  o.customer_id = c.customer_id
                     ORDER  BY order_date OFFSET 1 LIMIT 1) AS s ON TRUE
ORDER  BY c.customer_id;

-- 7.2 Cohorts by the quarter of each customer's first order: size, repeat customers, repeat rate.
-- @check 7.2 columns=cohort,customers,repeat_customers,repeat_pct order=cohort
WITH firsts AS (
    SELECT customer_id,
           MIN(order_date) AS first_order_at,
           COUNT(*)        AS orders
    FROM   orders
    GROUP  BY customer_id
)
SELECT TO_CHAR(first_order_at, 'YYYY-"Q"Q')                         AS cohort,
       COUNT(*)                                                    AS customers,
       COUNT(*) FILTER (WHERE orders > 1)                          AS repeat_customers,
       ROUND(100.0 * COUNT(*) FILTER (WHERE orders > 1) / COUNT(*), 1) AS repeat_pct
FROM   firsts
GROUP  BY TO_CHAR(first_order_at, 'YYYY-"Q"Q')
ORDER  BY cohort;

-- 7.3 Average and fastest time to a second order, over customers who have one
-- @check 7.3 columns=repeat_customers,avg_days_to_second,min_days_to_second
WITH milestones AS (
    SELECT c.customer_id,
           (SELECT MIN(order_date) FROM orders o WHERE o.customer_id = c.customer_id) AS first_at,
           (SELECT order_date FROM orders o WHERE o.customer_id = c.customer_id
            ORDER  BY order_date OFFSET 1 LIMIT 1)                                   AS second_at
    FROM   customers c
)
SELECT COUNT(*)                                                AS repeat_customers,
       ROUND(AVG(second_at::date - first_at::date), 1)         AS avg_days_to_second,
       MIN(second_at::date - first_at::date)                   AS min_days_to_second
FROM   milestones
WHERE  second_at IS NOT NULL;

-- Week 04 - Exercise 6 - Pivots and subtotals

-- 6.1 Pivot: completed revenue per top-level category, one column per year, plus the total.
--     Conditional aggregation is the portable pivot (crosstab needs the tablefunc extension).
-- @check 6.1 columns=top_category,revenue_2023,revenue_2024,total order=total
SELECT COALESCE(parent.name, child.name, 'Uncategorised') AS top_category,
       COALESCE(ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount))
                      FILTER (WHERE o.order_date <  '2024-01-01'), 2), 0) AS revenue_2023,
       COALESCE(ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount))
                      FILTER (WHERE o.order_date >= '2024-01-01'), 2), 0) AS revenue_2024,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS total
FROM   order_items oi
JOIN   orders   o ON o.order_id = oi.order_id
JOIN   products p ON p.product_id = oi.product_id
LEFT   JOIN categories child  ON child.category_id  = p.category_id
LEFT   JOIN categories parent ON parent.category_id = child.parent_category_id
WHERE  o.status IN ('delivered', 'shipped')
GROUP  BY 1
ORDER  BY total DESC;
-- Without COALESCE, a year with no revenue (Uncategorised in 2023) shows NULL: SUM over zero rows is NULL.

-- 6.2 ROLLUP: completed revenue per month, with a subtotal row per year and a grand total.
--     Subtotal rows have month = NULL; the grand total has year = NULL and month = NULL.
-- @check 6.2 columns=year,month,revenue
SELECT EXTRACT(YEAR  FROM o.order_date)::int                          AS year,
       EXTRACT(MONTH FROM o.order_date)::int                          AS month,
       ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS revenue
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
WHERE  o.status IN ('delivered', 'shipped')
GROUP  BY ROLLUP (EXTRACT(YEAR FROM o.order_date)::int, EXTRACT(MONTH FROM o.order_date)::int)
ORDER  BY year NULLS LAST, month NULLS LAST;

-- 6.3 GROUPING SETS: order counts by country and by status in ONE result, plus a grand total,
--     with GROUPING() telling the subtotal rows apart from real NULLs.
-- @check 6.3 columns=dimension,value,orders
SELECT CASE
           WHEN GROUPING(c.country) = 0 THEN 'country'
           WHEN GROUPING(o.status)  = 0 THEN 'status'
           ELSE 'total'
       END                                   AS dimension,
       COALESCE(c.country, o.status, 'all')  AS value,
       COUNT(*)                              AS orders
FROM   orders o
JOIN   customers c ON c.customer_id = o.customer_id
GROUP  BY GROUPING SETS ((c.country), (o.status), ())
ORDER  BY dimension, orders DESC, value;

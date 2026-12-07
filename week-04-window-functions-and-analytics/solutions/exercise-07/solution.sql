-- Week 04 - Exercise 7 - Mini-capstone: RFM segmentation
-- Only completed (delivered or shipped) orders count. "Today" is fixed at 2025-01-01 so results never drift.
-- Scores are 1 to 3 (3 is best) from NTILE(3); ties are broken by customer_id so the result is deterministic.

-- 7.1 Recency, frequency, monetary value and their scores, per customer with completed orders
-- @check 7.1 columns=customer_id,recency_days,frequency,monetary,r_score,f_score,m_score
WITH rfm AS (
    SELECT o.customer_id,
           DATE '2025-01-01' - MAX(o.order_date)::date                    AS recency_days,
           COUNT(DISTINCT o.order_id)                                     AS frequency,
           ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS monetary
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.customer_id
)
SELECT customer_id,
       recency_days,
       frequency,
       monetary,
       NTILE(3) OVER (ORDER BY recency_days DESC, customer_id) AS r_score,   -- most recent -> 3
       NTILE(3) OVER (ORDER BY frequency, customer_id)         AS f_score,   -- most orders -> 3
       NTILE(3) OVER (ORDER BY monetary, customer_id)          AS m_score    -- most revenue -> 3
FROM   rfm
ORDER  BY customer_id;

-- 7.2 Segments from the scores, and how many customers fall in each.
--     Champion: r = 3 and m = 3.  Loyal: f = 3 (and not a Champion).  At risk: r = 1 and m >= 2.  Otherwise: Other.
-- @check 7.2 columns=segment,customers
WITH rfm AS (
    SELECT o.customer_id,
           DATE '2025-01-01' - MAX(o.order_date)::date                    AS recency_days,
           COUNT(DISTINCT o.order_id)                                     AS frequency,
           ROUND(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 2) AS monetary
    FROM   orders o
    JOIN   order_items oi ON oi.order_id = o.order_id
    WHERE  o.status IN ('delivered', 'shipped')
    GROUP  BY o.customer_id
),
scored AS (
    SELECT customer_id,
           NTILE(3) OVER (ORDER BY recency_days DESC, customer_id) AS r_score,
           NTILE(3) OVER (ORDER BY frequency, customer_id)         AS f_score,
           NTILE(3) OVER (ORDER BY monetary, customer_id)          AS m_score
    FROM   rfm
),
segmented AS (
    SELECT customer_id,
           CASE
               WHEN r_score = 3 AND m_score = 3 THEN 'Champion'
               WHEN f_score = 3                 THEN 'Loyal'
               WHEN r_score = 1 AND m_score >= 2 THEN 'At risk'
               ELSE 'Other'
           END AS segment
    FROM   scored
)
SELECT segment, COUNT(*) AS customers
FROM   segmented
GROUP  BY segment
ORDER  BY customers DESC, segment;

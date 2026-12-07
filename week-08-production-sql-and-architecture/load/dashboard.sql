-- Week 08, Exercise 6: a mixed read workload on mkt, run by pgbench.
-- Each transaction is one page view: a seller's 30-day dashboard, a customer's order history and a
-- seller's listings. Values are random so pg_stat_statements groups many calls per query.
\set seller random(1, 3)
\set customer random(1, 8)
\set day random(0, 330)

SELECT COUNT(*) AS orders, SUM(amount) AS revenue
FROM   mkt.orders
WHERE  seller_id = :seller
  AND  created_at >= timestamptz '2024-01-01 00:00+00' + :day * interval '1 day'
  AND  created_at <  timestamptz '2024-01-01 00:00+00' + (:day + 30) * interval '1 day';

SELECT order_id, amount, status, created_at
FROM   mkt.orders
WHERE  customer_id = :customer
ORDER  BY created_at DESC
LIMIT  20;

SELECT listing_id, title, price, stock
FROM   mkt.listings
WHERE  seller_id = :seller AND is_active
ORDER  BY title;

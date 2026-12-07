# Exercise 7 - Explanation

The business question: **do customers come back, and how quickly?** It is one of the most common
questions in product analytics, and answering it well needs every tool from this week.

## 7.1: first and second order with two `LATERAL` joins

```sql
FROM customers c
CROSS JOIN LATERAL (SELECT order_date FROM orders o WHERE o.customer_id = c.customer_id
                    ORDER BY order_date LIMIT 1) AS f
LEFT  JOIN LATERAL (SELECT order_date FROM orders o WHERE o.customer_id = c.customer_id
                    ORDER BY order_date OFFSET 1 LIMIT 1) AS s ON TRUE
```

- The **first** `LATERAL` is a `CROSS JOIN` on purpose: customers with no orders produce no first
  order, so they drop out. That is what the task asks for (17 customers who have ordered).
- The **second** must be `LEFT JOIN LATERAL ... ON TRUE`. With a `CROSS JOIN`, the 8 customers who
  ordered only once would disappear, because their "second order" subquery returns no row. `ON TRUE` is
  needed because `LEFT JOIN` syntax requires a join condition; the real condition is inside the subquery.
- `OFFSET 1 LIMIT 1` means "skip one row, take the next": the second order.
- `second_order - first_order` on two `date` values is an integer number of days. On `timestamp` values
  it would be an `interval`, which is why both sides are cast to `date`.

## 7.2: cohorts by quarter of first order

```sql
WITH firsts AS (
    SELECT customer_id, MIN(order_date) AS first_order_at, COUNT(*) AS orders
    FROM orders GROUP BY customer_id
)
SELECT TO_CHAR(first_order_at, 'YYYY-"Q"Q') AS cohort,
       COUNT(*)                                  AS customers,
       COUNT(*) FILTER (WHERE orders > 1)        AS repeat_customers,
       ROUND(100.0 * COUNT(*) FILTER (WHERE orders > 1) / COUNT(*), 1) AS repeat_pct
FROM firsts GROUP BY 1 ORDER BY cohort;
```

- In the `TO_CHAR` pattern, `"Q"` is a literal letter Q and the bare `Q` is the quarter number.
- `100.0 *` forces numeric division. `100 * 3 / 4` in integers is 75, but `100 * 1 / 3` is 33, not 33.3.
- The `YYYY-"Q"Q` labels sort correctly as text, so `ORDER BY cohort` is chronological.

### The trap: right-censoring

Every 2023 cohort except Q3 has a 100% repeat rate; every 2024 cohort has 0%. That does not mean
customers acquired in 2024 are worse. The data ends on 2024-12-31, and the repeat customers in this
dataset took between 53 and 428 days to return. A customer acquired in October 2024 has had at most
three months to come back.

The fix is to compare cohorts **over the same window**, for example "repeat within 180 days of the first
order", and to exclude cohorts that have not had 180 days yet:

```sql
COUNT(*) FILTER (WHERE second_order_at < first_order_at + INTERVAL '180 days') AS repeat_180d
...
WHERE first_order_at < DATE '2025-01-01' - INTERVAL '180 days'
```

Being able to spot and explain this is a strong signal in analytics interviews.

## 7.3: summary statistics

9 customers came back, on average after 287.6 days, the fastest after 53 days (Amit Kumar). The
solution computes the first and second order dates in a CTE called `milestones` with two scalar
subqueries, then filters `WHERE second_at IS NOT NULL` before aggregating. Without the filter `COUNT(*)`
would count all 20 customers, while `AVG` and `MIN` would quietly ignore the NULLs: two different
denominators in one result row.

## How the pieces fit

```mermaid
graph LR
    A["orders"] --> B["LATERAL: first and second order<br/>per customer (7.1)"]
    A --> C["CTE: first order + count<br/>per customer"]
    C --> D["GROUP BY cohort quarter<br/>FILTER for repeats (7.2)"]
    B --> E["Aggregate over repeat customers (7.3)"]
```

In Week 04 you will rewrite 7.1 with `ROW_NUMBER()` and `LEAD()`, which reads the orders table once
instead of twice per customer.

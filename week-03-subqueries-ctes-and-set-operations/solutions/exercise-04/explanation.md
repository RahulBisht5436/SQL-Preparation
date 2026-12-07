# Exercise 4 - Explanation

A CTE (`WITH name AS (...)`) is a named subquery that exists for one statement. It adds no new power
compared with derived tables. What it adds is **structure**: you can name each step, read the query top
to bottom, reuse a step, and test each step on its own.

## 4.1: define once, use twice

```sql
WITH order_totals AS (
    SELECT order_id, ROUND(SUM(quantity * unit_price * (1 - discount)), 2) AS order_value
    FROM   order_items GROUP BY order_id
)
SELECT order_id, order_value
FROM   order_totals
WHERE  order_value > (SELECT AVG(order_value) FROM order_totals)
ORDER  BY order_value DESC;
```

Without the CTE, the order-value calculation would be written twice (once in `FROM`, once inside the
`WHERE` subquery), and the two copies could drift apart. 13 orders are above the average of 791.60.
Orders 17 and 27 tie at 899.00; the lab accepts either order between them.

## 4.2: the Week 02 report as a pipeline

```mermaid
graph LR
    A["order_values<br/>1 row per order"] --> C["customer_totals<br/>1 row per customer who ordered"]
    B["order_payments<br/>1 row per order"] --> C
    C --> D["final SELECT<br/>1 row per customer (LEFT JOIN)"]
```

Each CTE has a comment stating its grain. That one habit prevents most fan-out bugs: when two inputs to
a join are both "one row per order", joining them on `order_id` cannot multiply rows.

The result is identical to Week 02 Exercise 6.3 (Michael Davis's net paid of 4494.30 includes the
prepayment for pending order 29). If you ever refactor a report, **reconcile the old and new versions**
before trusting the new one, for example:

```sql
(SELECT ... old query ...) EXCEPT (SELECT ... new query ...);   -- should return 0 rows, both ways round
```

## 4.3: percentage of total

`ROUND(100 * revenue / (SELECT SUM(revenue) FROM category_revenue), 1)`

The CTE is referenced twice: once as the row source and once for the grand total. The percentages are
computed from **unrounded** revenue, then rounded, so they are as accurate as possible (they add up to
100.0 within rounding). Week 04 does the same with `SUM(revenue) OVER ()`.

## 4.4: compare with an aggregate of an aggregate

You cannot write `AVG(SUM(...))` in one level. The CTE computes one revenue per customer, and the
subquery averages those values (1338.45 over 14 customers with completed revenue). Customers with no
completed revenue are not in the CTE, so they do not drag the average down. Whether that is correct is a
**business** decision; say so explicitly when you present the number.

## Are CTEs slower? (PostgreSQL specifics)

- **Before PostgreSQL 12**, every CTE was an *optimisation fence*: it was computed in full and stored,
  and filters from the outer query were not pushed into it.
- **Since PostgreSQL 12**, a non-recursive, side-effect-free CTE that is referenced **once** is inlined
  like a subquery. A CTE referenced **more than once** (4.1, 4.3, 4.4) is still materialised by default,
  which is usually what you want: compute once, read twice.
- You can override the default with `WITH x AS MATERIALIZED (...)` or `AS NOT MATERIALIZED (...)`.

Other databases differ (SQL Server always inlines; MySQL 8 may do either). Check `EXPLAIN` rather than
assuming.

## Common mistakes

- Putting `ORDER BY` inside a CTE and expecting the final result to keep that order. Only the outermost
  `ORDER BY` guarantees order.
- Writing a ten-CTE chain where each step is trivial. Name steps that mean something to the business.
- Forgetting that a CTE only exists for the single statement that follows it.

# Exercise 5 - Explanation

This is the most important exercise of the week. The bug it contains is common in production reporting,
and unlike a syntax error it gives no signal at all.

## The method

```mermaid
graph LR
    A["1. Notice a number is wrong<br/>(compare with a known value)"] --> B["2. Remove the aggregation<br/>look at the raw rows"]
    B --> C["3. Count rows per key<br/>find which join multiplies"]
    C --> D["4. Fix the grain<br/>pre-aggregate children"]
    D --> E["5. Reconcile again<br/>against the known value"]
```

## Tasks 1 and 2: symptom and diagnosis

| Order | Items | Payments | Joined rows | Items total (reported / true) | Paid total (reported / true) |
| --- | ---: | ---: | ---: | --- | --- |
| 1 | 2 | 1 | 2 | 1349 / 1349 | **2698** / 1349 |
| 3 | 3 | 2 | 6 | **4026** / 2013 | **6039** / 2013 |
| 13 | 3 | 2 | 6 | **4312.20** / 2156.10 | **6468.30** / 2156.10 |

The raw rows for order 3 show every item paired with every payment:

```
product 2 x payment 3     product 2 x payment 4
product 7 x payment 3     product 7 x payment 4
product 8 x payment 3     product 8 x payment 4
```

**Root cause in one sentence**: `order_items` and `payments` are both one-to-many from `orders` and
independent of each other, so joining both multiplies them (items × payments rows per order). Every item
value is summed once per payment and every payment once per item.

Notice order 1: it has only one payment, so its items total is correct, but its payment total is still
doubled because it has two items. **A fan-out can corrupt one column and leave another looking right**,
which makes spot-checking a single column dangerously reassuring.

## Task 3: the fix

```sql
SELECT o.order_id, o.status, i.items_total,
       COALESCE(pay.paid_total, 0)                 AS paid_total,
       i.items_total - COALESCE(pay.paid_total, 0) AS balance
FROM   orders o
JOIN  (SELECT order_id, ROUND(SUM(...), 2) AS items_total
       FROM order_items GROUP BY order_id) AS i   ON i.order_id = o.order_id
LEFT  JOIN
      (SELECT order_id, SUM(amount) AS paid_total
       FROM payments GROUP BY order_id)    AS pay ON pay.order_id = o.order_id
```

Each derived table is **at the grain of the parent**: one row per order. Joining one-row-per-order inputs
to `orders` cannot multiply rows. This is the general fix: **aggregate every child table to the grain you
are reporting at, then join.**

Details that matter:

- `LEFT JOIN` for payments, because some orders have none.
- `COALESCE(..., 0)` so unpaid orders show 0, not NULL, and the balance arithmetic works.
- Refunds are negative rows in `payments`, so `SUM(amount)` is automatically the *net* paid amount.
- The same shape written with CTEs (Week 03) is easier to read:

```sql
WITH item_totals AS (SELECT order_id, SUM(...) AS items_total FROM order_items GROUP BY order_id),
     pay_totals  AS (SELECT order_id, SUM(amount) AS paid_total FROM payments GROUP BY order_id)
SELECT ... FROM orders o JOIN item_totals i USING (order_id) LEFT JOIN pay_totals p USING (order_id);
```

An alternative is **correlated scalar subqueries** in the `SELECT` list:
`(SELECT SUM(amount) FROM payments p WHERE p.order_id = o.order_id) AS paid_total`. This is also correct,
and for a handful of rows it is fine. For large reports the derived-table version usually performs better,
because each child table is aggregated in a single pass.

## Task 4: reconciliation

The 7 mismatches are all explainable:

| Orders | Status | Why value and payments differ |
| --- | --- | --- |
| 5, 17 | cancelled | Never paid |
| 7, 19 | returned | Paid, then fully refunded: net paid is 0 |
| 26, 28, 30 | pending | Not yet paid (order 30 is cash on delivery) |

Pending order 29 *was* prepaid, so it reconciles. A reconciliation query like this, run daily, is a real
finance control. Any row outside these known categories is an incident worth investigating.

## Task 5: why `DISTINCT` is not a fix

- `COUNT(DISTINCT oi.product_id)` and `COUNT(DISTINCT p.payment_id)` **are** correct, because they count
  unique keys and duplicates of a key are exactly what fan-out produces.
- `SUM(DISTINCT p.amount)` sums distinct **amounts**, not distinct payments. It gives the right answer for
  order 3 only because its two payments (1000.00 and 1013.00) have different amounts. A customer paying
  500.00 twice would be counted as having paid 500.00. The bug has not been fixed, just made rarer and
  harder to spot.
- `SUM(DISTINCT line_value)` has the same flaw: two order lines with the same value (two products at the
  same price) would collapse into one.

**The senior rule**: `DISTINCT` is never a fix for a join that returns too many rows. Find the join that
changes the grain and fix that.

# Exercise 4 - Explanation

## 4.1: self join with LEFT

```sql
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id
```

Read `e` as "the employee" and `m` as "their manager." It is the same table playing two roles. An `INNER
JOIN` would drop the CEO, who has no manager. Always ask: "is there a row at the top (or bottom) of the
hierarchy that has no partner?"

## 4.2: comparing a row with its related row

```sql
JOIN employees m ON m.employee_id = e.manager_id
WHERE e.salary > m.salary
```

Once the self join puts employee and manager side by side in one row, comparing them is an ordinary
`WHERE` condition. This "line up related rows, then compare columns" technique is the core idea behind self
joins. An inner join is right here, because the CEO has no manager to compare against.

Arjun earning more than his manager Meera is the kind of finding HR would want to review. Self joins are
common in compliance and audit queries: approvers approving their own requests, transfers between accounts
with the same owner, and so on.

## 4.3: aggregating over a self join

Seven employees manage someone. The query joins managers to their reports and counts. Notice that it only
counts **direct** reports. "How many people are in Aarav's entire organisation?" needs recursion through
every level: Week 03, recursive CTEs.

## 4.4: a second self-referencing relationship

`customers.referred_by_customer_id` is the same shape as `employees.manager_id`. Self-referencing foreign
keys model any tree or chain: org charts, category trees, comment threads, referral chains, bill of
materials.

## 4.5: CROSS JOIN to build a grid

```sql
FROM (VALUES ('card'), ...) AS m (method)
CROSS JOIN (VALUES (2023), (2024)) AS y (year)
LEFT JOIN payments p ON p.method = m.method AND p.paid_at >= ... AND p.amount > 0
```

The pattern has three steps:

1. **Build every combination** you want to report on (5 methods × 2 years = 10 rows).
2. **`LEFT JOIN` the facts** onto the grid. All conditions on the facts (year range, excluding refunds)
   go in `ON`, so that empty combinations survive.
3. **`COALESCE(SUM(...), 0)`** turns empty combinations into zero.

Without the grid, `wallet / 2024` would simply be missing from the output, and a chart built on it would
silently skip that bar. In a real system the method list would come from a lookup table, not hard-coded
`VALUES`, so that new methods appear automatically.

`MAKE_DATE(y.year, 1, 1)` builds a date from parts (PostgreSQL). It keeps the year boundaries half-open and
index-friendly.

## 4.6: non-equi join

```sql
JOIN (VALUES ('budget', 0.00, 99.99), ...) AS b (band, min_price, max_price)
  ON p.unit_price BETWEEN b.min_price AND b.max_price
```

Compared with the `CASE` expression in Week 01 Exercise 4.3, the rules now live in **data** rather than
in query logic. Changing a threshold means changing a row, not editing every query. That matters as soon
as the rule is used in more than one place.

Two risks with range joins:

- **Gaps**: a price of 99.995 would match no band. With `NUMERIC(10,2)` that cannot happen, but with other
  types it can. Half-open ranges (`>= min AND < max`) avoid gaps entirely.
- **Overlaps**: if two bands overlapped, a product would match both and appear twice. Production range
  tables usually have an exclusion constraint or a test that prevents overlaps.

## 4.7: which joins must be LEFT?

```sql
JOIN       customers   c   -- NOT NULL foreign key: inner is safe
LEFT JOIN  employees   e   -- employee_id is NULL for online orders
JOIN       order_items oi  -- every order has items
JOIN       products    p   -- NOT NULL foreign key
LEFT JOIN  categories  cat -- category_id is NULL for Smart Watch Fit
```

With every join `INNER`, you get **7 rows instead of 17**. The online orders and the uncategorised product
vanish, and 2024 revenue is understated by more than half. No error is raised.

The rule of thumb: **look at the nullability of each foreign key column.** `NOT NULL` with a foreign key
means an inner join is safe. Nullable means you must decide, consciously, whether rows without a partner
belong in the result.

`COALESCE(e.first_name || ' ' || e.last_name, 'Online')` works because `||` with a NULL operand returns
NULL, which `COALESCE` then replaces. Here the NULL-propagating behaviour of `||` is exactly what you want.

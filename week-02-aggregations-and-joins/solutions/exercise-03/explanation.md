# Exercise 3 - Explanation

## 3.1 and 3.2: inner joins

Every order has a valid customer (the foreign key is `NOT NULL`), so `INNER JOIN` keeps all 30 orders.
Every order line has a valid product, so the same applies in 3.2.

**When is an inner join safe?** When the join column is `NOT NULL` and has a foreign key constraint. Then
every row is guaranteed a partner and nothing can be dropped. When the column is nullable
(`orders.employee_id`, `products.category_id`), an inner join *will* drop rows. That is the point of
Exercise 4.7.

## 3.3: counting with a LEFT JOIN

```sql
SELECT c.customer_id, ..., COUNT(o.order_id) AS orders
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
GROUP  BY c.customer_id, c.first_name, c.last_name
```

- `LEFT JOIN` keeps the three customers with no orders.
- `COUNT(o.order_id)` gives them 0. With `COUNT(*)` they would show 1, because the NULL-extended row is
  still a row.
- `GROUP BY` includes the name columns. In PostgreSQL, `GROUP BY c.customer_id` alone would also work,
  because the primary key functionally determines the names. Listing them is portable.

## 3.4 and 3.5: anti-joins

```sql
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL
```

Test a column that **cannot** be NULL in a real match: the right table's primary key or the join column
itself. If you tested a nullable column like `o.employee_id`, online orders would be misreported as "no
order."

Notice who never ordered: three customers who signed up in 2024. A good analyst asks the follow-up question,
"is this a recent-signup effect or an activation problem?", which is a natural next query.

## 3.6: preserving empty groups

`departments LEFT JOIN employees` with `COUNT(e.employee_id)` shows Legal with 0. Compare with Exercise 2.1,
which grouped `employees` directly: Legal could not appear there, because Legal has no employee rows to
group. **To report on things that might have no activity, start from the table that lists all of them.**

## 3.7: ON vs WHERE in a LEFT JOIN

Correct (26 rows):

```sql
LEFT JOIN orders o ON o.customer_id = c.customer_id
                  AND o.status = 'delivered'
```

Wrong (19 rows):

```sql
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.status = 'delivered'
```

Walk through Pooja (customer 10), whose only order is shipped, not delivered:

| Step | Correct version | Wrong version |
| --- | --- | --- |
| Join | No order matches `customer_id = 10 AND status = 'delivered'`, so one NULL-extended row | Her shipped order matches, so one row with `status = 'shipped'` |
| Filter | No `WHERE`, so the row stays | `'shipped' = 'delivered'` is FALSE, so the row is removed |
| Result | Pooja appears with NULLs | Pooja is gone |

And for customer 18, who has no orders at all, the wrong version produces a NULL-extended row and then
removes it because `NULL = 'delivered'` is UNKNOWN.

26 = 19 delivered orders + 7 customers with no delivered order.

## 3.8: FULL OUTER JOIN for reconciliation

```sql
FROM employees e
FULL JOIN departments d ON d.department_id = e.department_id
WHERE e.employee_id IS NULL OR d.department_id IS NULL
```

This "show me everything that does not match on either side" pattern is how you **reconcile two
datasets**: system A versus system B, yesterday's export versus today's, source versus warehouse. It is one
of the most useful queries in data engineering.

MySQL does not support `FULL OUTER JOIN`. The emulation is a `LEFT JOIN` combined with `UNION ALL` and a
reversed anti-join:

```sql
SELECT ... FROM employees e LEFT JOIN departments d ON ...
UNION ALL
SELECT ... FROM departments d LEFT JOIN employees e ON ... WHERE e.employee_id IS NULL;
```

# Exercise 6 - Explanation

Each report contains a trap. Recognising the trap before writing the query is the skill being practised.

## 6.1 Sales-rep leaderboard

**Traps**: reps with no sales must appear; filters on orders must not remove them; joining items changes
the grain; NULL commission.

```sql
FROM   employees e
LEFT   JOIN orders o
       ON  o.employee_id = e.employee_id
       AND o.status IN ('delivered', 'shipped')
       AND o.order_date >= '2024-01-01'
       AND o.order_date <  '2025-01-01'
LEFT   JOIN order_items oi ON oi.order_id = o.order_id
WHERE  e.department_id = (SELECT department_id FROM departments WHERE name = 'Sales')
```

Decisions, one by one:

- **Start from `employees`**, because every Sales employee must appear. The driving table is the entity
  you are reporting *on*.
- **Status and date conditions are in `ON`.** In `WHERE` they would remove Karan and Rahul (Exercise 3.7
  again).
- **The department filter is in `WHERE`**, because it is a condition on the preserved (left) table. This
  is the other half of the ON-versus-WHERE rule.
- **The department is looked up by name** with a scalar subquery rather than hard-coding `3`. Ids differ
  between environments; names are what the requirement states. (In production you would more likely join
  to `departments` or use a stable code column.)
- **Grain**: after joining items, one row is one order line. `SUM` of line revenue is correct. Counting
  orders needs `COUNT(DISTINCT o.order_id)`, a legitimate use of `DISTINCT` because it counts a unique key.
- **Commission**: `SUM(...) * COALESCE(e.commission_pct, 0)`. Because `commission_pct` is constant within
  each employee's group, it can multiply the sum. It must also appear in `GROUP BY` (or be wrapped in an
  aggregate such as `MAX`).

**Verify**: 2,252.05 + 710.20 + 228.00 = 3,190.25 sold by reps in 2024. Online 2024 completed orders
(15, 18, 21, 24, 27) add up to 2,937.30. Together, 6,127.55, which is exactly the sum of 2024 completed
revenue from Interview Question 9's monthly query. Every split of revenue should reconcile like this.

## 6.2 Revenue by category

**Traps**: the uncategorised product (an inner join to `categories` drops it); products assigned directly
to a top-level category (Portable Projector is in Electronics, which has no parent); and the hierarchy
needs a second self join.

```sql
LEFT JOIN categories child  ON child.category_id  = p.category_id
LEFT JOIN categories parent ON parent.category_id = child.parent_category_id
...
COALESCE(parent.name, child.name, 'Uncategorised') AS top_category
```

- If the product's category has a parent, the parent is the top category.
- If it has no parent, the category itself is top-level.
- If the product has no category, both are NULL and the label is `Uncategorised`.

**Verify**: the revenue column adds up to 18,738.25, the total from Exercise 1.4. If your total is
388.05 short, you dropped the Smart Watch with an inner join.

This only works because the category tree is exactly two levels deep. For a tree of unknown depth you need
a recursive CTE (Week 03). A design that silently assumes a fixed depth is a common source of future bugs.

## 6.3 Customer summary

**Traps**: two independent one-to-many children (fan-out); customers with no orders; refunds; and a number
that *looks* like a bug but is not.

```sql
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
LEFT JOIN (SELECT order_id, SUM(...) AS items_total FROM order_items GROUP BY order_id) i   ON ...
LEFT JOIN (SELECT order_id, SUM(amount) AS paid_total FROM payments GROUP BY order_id)  pay ON ...
```

- Both children are pre-aggregated to one row per order, so joining them to `orders` keeps the grain at one
  row per order. Then grouping by customer is safe.
- `FILTER (WHERE o.status IN (...))` restricts revenue to completed orders while still counting every
  order in `COUNT(o.order_id)`. Conditional aggregation lets one query compute metrics with different
  filters.

**The "looks like a bug" row**: Michael Davis has paid 4,494.30 against 2,156.10 of completed revenue.
His order 29 (2,338.20) is **pending but prepaid**, so the payment counts while the revenue does not yet.
2,156.10 + 2,338.20 = 4,494.30. That is not an error, but it is exactly the kind of row a finance user
will ask about. A good report either adds a "pending value" column or documents the definition. Learning to
tell "surprising" apart from "wrong" before raising an alarm is a senior skill.

Similarly, Lakshmi shows `0` revenue and `0.00` paid: her only order was returned and refunded, so her
payments net to zero. Sanjay and James show plain `0` because they have no payments at all (cancelled and
pending). The `0.00` versus `0` difference comes from `SUM` of real rows versus `COALESCE(NULL, 0)`. It is
cosmetic, but it shows the two cases follow different paths through the query.

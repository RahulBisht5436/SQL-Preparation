# Week 02 Conceptual Practice

Answer each question before revealing the answer. Part B questions use the ShopSphere data; predict the
result, then run the query to check.

---

## Part A - Concept checks

**A1.** What is the difference between `COUNT(*)`, `COUNT(city)` and `COUNT(DISTINCT city)` on `customers`?

<details><summary>Answer</summary>

`COUNT(*)` counts rows (20). `COUNT(city)` counts non-NULL cities (18). `COUNT(DISTINCT city)` counts
distinct non-NULL cities (16). Mumbai and London each appear twice.
</details>

**A2.** What does `SUM` return over zero rows? What does `COUNT(*)` return? Why does the difference matter?

<details><summary>Answer</summary>

`SUM` returns NULL; `COUNT(*)` returns 0. Code that displays or adds up totals can break on NULL, for
example a dashboard showing a blank, or `total + NULL` turning into NULL in a later calculation. Use
`COALESCE(SUM(x), 0)` when zero is the correct business answer.
</details>

**A3.** Why is `SELECT department_id, first_name, COUNT(*) FROM employees GROUP BY department_id` an error?

<details><summary>Answer</summary>

Each group (department) contains several employees, so there is no single `first_name` to display. The
query is ambiguous. Either add `first_name` to `GROUP BY` (making each employee their own group), or
aggregate it (`STRING_AGG(first_name, ', ')`, `MIN(first_name)`).
</details>

**A4.** Can you write `WHERE COUNT(*) > 2`? Why or why not?

<details><summary>Answer</summary>

No. `WHERE` is evaluated before `GROUP BY`, so no groups or counts exist yet. Use `HAVING COUNT(*) > 2`.
</details>

**A5.** Define a join in terms of the Cartesian product.

<details><summary>Answer</summary>

A join is the Cartesian product of the two inputs (every row of A paired with every row of B), filtered
to the pairs that satisfy the join condition. An outer join then adds back unmatched rows from the
preserved side, padded with NULLs. Physically the database does not build the full product; it uses
nested-loop, hash or merge algorithms that produce the same result.
</details>

**A6.** Why does `LEFT JOIN orders o ON ... WHERE o.status = 'delivered'` behave like an inner join?

<details><summary>Answer</summary>

Customers without a delivered order get a NULL-extended row from the `LEFT JOIN`. The `WHERE` clause then
evaluates `NULL = 'delivered'`, which is UNKNOWN, and discards the row. Moving the condition into the
`ON` clause makes it part of the matching rule instead of a filter on the result.
</details>

**A7.** In a `LEFT JOIN` from `customers` to `orders`, why is `COUNT(*)` wrong for "orders per customer"?

<details><summary>Answer</summary>

A customer with no orders still produces one row (with NULL order columns), and `COUNT(*)` counts that row,
so it reports 1. `COUNT(o.order_id)` ignores the NULL and reports 0.
</details>

**A8.** What is the "grain" of a query, and why should you state it before aggregating?

<details><summary>Answer</summary>

The grain is what one row represents, for example "one order line" or "one customer per month." After a
one-to-many join, the grain becomes the "many" side, and columns from the "one" side repeat. If you sum a
column that repeats, you over-count. Stating the grain forces you to notice.
</details>

**A9.** An order has 4 items and 3 payments. If you join orders, items and payments together, how many rows
does that order produce, and by how much are `SUM(item_value)` and `SUM(payment_amount)` inflated?

<details><summary>Answer</summary>

4 × 3 = 12 rows. Each item appears 3 times, so the item total is tripled. Each payment appears 4 times, so
the payment total is quadrupled. The multipliers are the row counts of the *other* child table.
</details>

**A10.** When is a `CROSS JOIN` the correct tool?

<details><summary>Answer</summary>

When you genuinely need every combination, most often to build a complete grid (every product × every
month, every store × every day) onto which you `LEFT JOIN` the actual data, so that missing combinations
show as zero instead of disappearing. Also for small parameter tables and test-data generation.
</details>

**A11.** Name the three physical join algorithms and when the planner typically chooses each.

<details><summary>Answer</summary>

- **Nested loop**: small outer input with an index on the inner join column; also the only option for
  some non-equi joins.
- **Hash join**: larger inputs with an equality condition and no helpful ordering; needs memory for the
  hash table.
- **Merge join**: both inputs already sorted on the join key (for example through indexes), or very large
  inputs where sorting is worthwhile.
</details>

**A12.** Why should foreign key columns usually be indexed in PostgreSQL?

<details><summary>Answer</summary>

PostgreSQL indexes primary keys and unique constraints automatically, but not foreign keys. Without an
index, joins from parent to child can't use an index lookup, and deleting or updating a parent row has to
scan the whole child table to check for references. This is a common cause of slow deletes and lock
contention.
</details>

---

## Part B - Predict the output

**B1.** How many rows?

```sql
SELECT c.customer_id, o.order_id
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id;
```

<details><summary>Answer</summary>

**33**. 30 orders (each matched to its customer) plus 3 customers with no orders, each producing one
NULL-extended row.
</details>

**B2.** What does this return for customer 18 (who has no orders)?

```sql
SELECT c.customer_id, COUNT(*) AS a, COUNT(o.order_id) AS b
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
WHERE  c.customer_id = 18
GROUP  BY c.customer_id;
```

<details><summary>Answer</summary>

`a = 1`, `b = 0`.
</details>

**B3.** How many rows?

```sql
SELECT e.first_name, d.name
FROM   employees e
JOIN   departments d ON d.department_id = e.department_id;
```

<details><summary>Answer</summary>

**15**. Tanvi has no department, so the inner join drops her. Legal has no employees, so it does not appear
either.
</details>

**B4.** How many rows?

```sql
SELECT * FROM departments CROSS JOIN categories;
```

<details><summary>Answer</summary>

**48** (6 × 8).
</details>

**B5.** What does this return?

```sql
SELECT COUNT(*), COUNT(employee_id), COUNT(DISTINCT employee_id)
FROM   orders;
```

<details><summary>Answer</summary>

`30`, `21`, `4`. There are 30 orders; 21 have a sales rep (the other 9 are online orders with a NULL
`employee_id`); and 4 distinct reps (employees 8, 9, 10 and 11) appear. If you predicted 5, you assumed
every Sales employee made a sale. Karan, the head of sales, never sold anything directly.
</details>

**B6.** Is this query correct for "number of orders and total revenue per customer"? If not, what is
wrong?

```sql
SELECT o.customer_id,
       COUNT(*)                                  AS orders,
       SUM(oi.quantity * oi.unit_price)          AS revenue
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
GROUP  BY o.customer_id;
```

<details><summary>Answer</summary>

`revenue` is correct (if you ignore discounts and status): each order line is counted once. `orders` is
**wrong**: after joining items, one row is one *order line*, so `COUNT(*)` counts lines, not orders. Use
`COUNT(DISTINCT o.order_id)`. Here `COUNT(DISTINCT ...)` is a legitimate fix, because you are counting a
unique key at a finer grain, not summing a repeated amount. (The query also ignores `discount` and includes
cancelled orders, so it does not match this course's definition of revenue.)
</details>

**B7.** What does `AVG` return here, and why?

```sql
SELECT AVG(x) FROM (VALUES (10), (NULL), (20)) AS t (x);
```

<details><summary>Answer</summary>

`15`. The NULL is ignored entirely: (10 + 20) / 2. It is *not* (10 + 0 + 20) / 3 = 10.
</details>

---

## Part C - True or false

**C1.** For inner joins, putting a filter in `ON` or in `WHERE` gives the same result.

<details><summary>Answer</summary>

**True.** For inner joins they are logically equivalent. It matters only for outer joins. Convention: join
conditions in `ON`, filters in `WHERE`.
</details>

**C2.** `HAVING` can only contain aggregate functions.

<details><summary>Answer</summary>

**False.** It can contain any condition on grouped columns or aggregates (`HAVING department_id > 2` is
legal), but non-aggregate conditions belong in `WHERE`, where they filter earlier.
</details>

**C3.** The order in which you write inner joins determines the order in which the database executes them.

<details><summary>Answer</summary>

**False.** The planner reorders inner joins to find the cheapest plan. (PostgreSQL stops searching all
orders exhaustively above `join_collapse_limit`, 8 tables by default, so very large queries can be
sensitive to written order.)
</details>

**C4.** `SELECT DISTINCT` is a good way to remove duplicates caused by a join.

<details><summary>Answer</summary>

**False, as a habit.** If a join produces unexpected duplicates, the join is wrong (missing a condition,
wrong grain, or fan-out). `DISTINCT` hides the symptom, costs a sort or hash over the whole result, and can
remove rows that are legitimately identical. Fix the join. Use `DISTINCT` only when you actually want
distinct values.
</details>

**C5.** A `LEFT JOIN` always returns at least as many rows as the left table has.

<details><summary>Answer</summary>

**True.** Every left row appears at least once: once with NULLs if unmatched, or once per match. It can
return *more* rows than the left table when a left row matches several right rows.
</details>

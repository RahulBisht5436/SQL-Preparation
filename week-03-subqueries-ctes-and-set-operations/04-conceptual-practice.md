# Week 03 Conceptual Practice

Answer each question before revealing the answer. Part B questions use the ShopSphere data; predict the
result, then run the query to check.

---

## Part A - Concept checks

**A1.** Name the three shapes of subquery and where each may be used.

<details><summary>Answer</summary>

- **Scalar** (one row, one column): anywhere a single value is allowed, such as `SELECT`, `WHERE` and
  `HAVING`.
- **List** (one column, many rows): after `IN`, `NOT IN`, `= ANY`, `> ALL` and similar.
- **Table** (many rows and columns): in `FROM` as a derived table, in `EXISTS`, or in a `LATERAL` join.

A fourth, less common shape is the **row** subquery, compared with a row constructor:
`(a, b) = (SELECT x, y ...)`.
</details>

**A2.** What does a scalar subquery return when it finds no rows? And when it finds two?

<details><summary>Answer</summary>

No rows: **NULL** (no error). Any comparison with it is then UNKNOWN, so rows disappear from a `WHERE`
without warning. Two or more rows: a runtime error, `more than one row returned by a subquery used as an
expression`. That error may only appear in production, when the data first contains a duplicate.
</details>

**A3.** What makes a subquery correlated? Can you run it on its own?

<details><summary>Answer</summary>

It refers to a column of the outer query, such as `WHERE e2.department_id = e.department_id`. It cannot
be run on its own, because the outer column does not exist outside. Logically it is evaluated once per
outer row; the optimizer may rewrite it into a join.
</details>

**A4.** Why does `x NOT IN (SELECT col FROM t)` return no rows when `col` contains a NULL?

<details><summary>Answer</summary>

`NOT IN` expands to `x <> v1 AND x <> v2 AND ... AND x <> NULL`. The comparison with NULL is UNKNOWN, so
the conjunction can be FALSE or UNKNOWN but never TRUE, and `WHERE` keeps only TRUE rows. Use
`NOT EXISTS`, which only asks whether a matching row exists and is never UNKNOWN.
</details>

**A5.** When should you use `EXISTS` rather than a join?

<details><summary>Answer</summary>

When you only need to know **whether** a related row exists, not its columns. `EXISTS` returns each outer
row once, however many matches there are, and can stop at the first match. A join returns one row per
match, so you would need `DISTINCT` (extra work, and it can hide fan-out bugs).
</details>

**A6.** Name three benefits of CTEs and one thing they do not do.

<details><summary>Answer</summary>

Benefits: steps have names and read top to bottom; each step can be tested on its own; a step used twice
is written once; each step's grain can be documented. CTEs do **not** persist beyond the statement (use a
view or a table for that), and they do not make a query faster by themselves.
</details>

**A7.** What are the anchor and the recursive member of a recursive CTE, and when does recursion stop?

<details><summary>Answer</summary>

The **anchor** is the non-recursive query that produces the starting rows. The **recursive member**
references the CTE itself and is joined against the rows produced by the previous iteration. Recursion
stops when an iteration produces no new rows. With `UNION` (rather than `UNION ALL`), rows already in the
result do not count as new.
</details>

**A8.** What is the difference between `UNION` and `UNION ALL`, and which should be your default?

<details><summary>Answer</summary>

`UNION` removes duplicate rows, which requires sorting or hashing the entire combined result. `UNION ALL`
keeps every row and just appends. Default to `UNION ALL`; use `UNION` only when duplicates are possible and
unwanted, and you can say which duplicates those are.
</details>

**A9.** What can a `LATERAL` subquery do that a normal derived table cannot?

<details><summary>Answer</summary>

Refer to columns of tables that appear earlier in the same `FROM` clause. That makes it run once per
outer row, so it can use `ORDER BY ... LIMIT` per row: top N per group, the Nth row per group, or calling
a set-returning function per row.
</details>

**A10.** Is a CTE an optimisation fence in PostgreSQL 17?

<details><summary>Answer</summary>

Not by default. Since PostgreSQL 12, a non-recursive CTE without side effects that is referenced **once**
is inlined like a subquery. A CTE referenced **more than once** is materialised by default. You can force
either with `AS MATERIALIZED` / `AS NOT MATERIALIZED`. Before version 12, every CTE was a fence. Other
databases behave differently, so the honest answer always starts with "it depends on the database and
version".
</details>

**A11.** Two queries return the same 14 customers: one with `NOT EXISTS`, one with `LEFT JOIN ... WHERE
r.customer_id IS NULL`. A colleague changes the second to `WHERE r.referred_by_customer_id IS NULL`. What
happens?

<details><summary>Answer</summary>

It still works **in this case**, because `referred_by_customer_id` is the join column, so it can only be
NULL on the right side when there was no match. But testing an arbitrary nullable column of the right
table is a bug: a matched row whose column happens to be NULL would be treated as "no match". Always test
the right table's primary key, or the join column.
</details>

---

## Part B - Predict the output

**B1.** How many rows?

```sql
SELECT COUNT(*) FROM customers
WHERE  customer_id NOT IN (SELECT manager_id FROM employees);
```

<details><summary>Answer</summary>

`0`. The CEO's `manager_id` is NULL, so the list contains a NULL and `NOT IN` is never TRUE. (Comparing
customer ids with manager ids is meaningless anyway, but the point is that the result would be 0
whatever the ids were.)
</details>

**B2.** What does this return? Department 6 (Legal) has no employees.

```sql
SELECT (SELECT MAX(salary) FROM employees WHERE department_id = 6) AS top_salary;
```

<details><summary>Answer</summary>

One row with `top_salary` = NULL. Aggregates without `GROUP BY` always return one row, and `MAX` over
zero rows is NULL. (Without the aggregate, `SELECT salary FROM ... WHERE department_id = 6` as a scalar
subquery would also give NULL, because it returns no rows.)
</details>

**B3.** `customers` has 20 rows covering 5 distinct countries. How many rows does each return?

```sql
SELECT country FROM customers UNION     SELECT country FROM customers;
SELECT country FROM customers UNION ALL SELECT country FROM customers;
```

<details><summary>Answer</summary>

`5` and `40`. `UNION` removes duplicates **across and within** both inputs, so it behaves like
`SELECT DISTINCT country` here. `UNION ALL` keeps all 20 + 20 rows.
</details>

**B4.** Category 8 (Toys) has no products. Does this return a row?

```sql
SELECT 'yes' WHERE 5 > ALL (SELECT unit_price FROM products WHERE category_id = 8);
```

<details><summary>Answer</summary>

Yes. `> ALL` over an empty set is TRUE ("5 is greater than every one of zero prices"). `5 > (SELECT
MAX(unit_price) ...)` would compare with NULL and return no row.
</details>

**B5.** How many rows?

```sql
SELECT NULL::int INTERSECT SELECT NULL::int;
```

<details><summary>Answer</summary>

`1` (a single NULL). Set operations treat NULLs as equal ("not distinct"), unlike `NULL = NULL` in a
`WHERE` clause, which is UNKNOWN.
</details>

**B6.** Does this finish? If so, how many rows?

```sql
WITH RECURSIVE r(n) AS (
    SELECT 1
    UNION
    SELECT (n % 3) + 1 FROM r
)
SELECT COUNT(*) FROM r;
```

<details><summary>Answer</summary>

It finishes with `3`. The values cycle 1, 2, 3, 1, ... but `UNION` discards rows that are already in the
result, so the fourth iteration produces nothing new and recursion stops. With `UNION ALL` it would run
forever.
</details>

**B7.** How many customers?

```sql
SELECT COUNT(*) FROM customers c
WHERE  EXISTS (SELECT NULL FROM orders o WHERE o.customer_id = c.customer_id);
```

<details><summary>Answer</summary>

`17`, the number of customers who have ordered. `EXISTS` checks whether a row exists; the selected value
is irrelevant, even NULL. That is why `SELECT 1` is merely a convention.
</details>

**B8.** What happens?

```sql
SELECT (SELECT order_id FROM orders WHERE customer_id = 1) AS order_id;
```

<details><summary>Answer</summary>

An error: `more than one row returned by a subquery used as an expression`. Customer 1 has 4 orders. A
scalar subquery must return at most one row.
</details>

**B9.** Four customers in the USA have placed orders, 8 orders between them (a fifth USA customer has
never ordered). What do these return?

```sql
SELECT COUNT(*) FROM customers c JOIN orders o ON o.customer_id = c.customer_id
WHERE  c.country = 'USA';

SELECT COUNT(*) FROM customers c
WHERE  c.country = 'USA' AND c.customer_id IN (SELECT customer_id FROM orders);
```

<details><summary>Answer</summary>

`8` and `4`. The join returns one row per (customer, order) match; `IN` is a semi-join and returns each
customer once. Choosing the wrong one is a classic source of double-counting.
</details>

**B10.** Tanvi has no department (`department_id` is NULL). What does each return?

```sql
SELECT COUNT(*) FROM employees
WHERE  department_id NOT IN (SELECT department_id FROM departments);

SELECT COUNT(*) FROM employees e
WHERE  NOT EXISTS (SELECT 1 FROM departments d WHERE d.department_id = e.department_id);
```

<details><summary>Answer</summary>

`0` and `1`. This time the NULL is on the **outer** side: `NULL NOT IN (1, 2, ...)` is UNKNOWN, so Tanvi
is dropped by the first query. `NOT EXISTS` finds no department matching NULL and keeps her. Whether
"employees without a valid department" should include Tanvi is a business question, but only the second
query lets you answer it.
</details>

---

## Part C - True or false

**C1.** A correlated subquery always executes once per outer row.

<details><summary>Answer</summary>

**False.** That is the logical model. The optimizer can decorrelate it into a join, or cache results for
repeated outer values. It *can* run once per row, which is why you check `EXPLAIN` for `SubPlan` nodes on
large queries.
</details>

**C2.** `IN (subquery)` and `EXISTS (correlated subquery)` always return the same rows.

<details><summary>Answer</summary>

**True** for the positive forms, as long as they express the same condition: NULLs in the list only make
`IN` UNKNOWN for non-matching rows, which are dropped either way. The **negated** forms differ: `NOT IN`
and `NOT EXISTS` disagree whenever NULLs are involved.
</details>

**C3.** A CTE can be referenced by a later statement in the same transaction.

<details><summary>Answer</summary>

**False.** A CTE exists only for the single statement it is attached to. Use a view, a temporary table or
a regular table for anything longer-lived.
</details>

**C4.** In `a UNION b`, the column names of the result come from `b` if `b` has better names.

<details><summary>Answer</summary>

**False.** The result's column names always come from the first query. Columns are matched by position.
</details>

**C5.** `UNION ALL` can return more rows than `UNION`, but never fewer.

<details><summary>Answer</summary>

**True.** `UNION` is `UNION ALL` followed by duplicate removal.
</details>

**C6.** A recursive CTE's recursive member can see every row produced so far.

<details><summary>Answer</summary>

**False.** It sees only the rows produced by the previous iteration (the "working table"). That is why
walking an org chart proceeds level by level.
</details>

**C7.** `NOT IN` is safe if the subquery's column contains no NULLs today.

<details><summary>Answer</summary>

**False** as a habit. It is safe only if the column is **declared** `NOT NULL`. Data changes; constraints
are what make the query stay correct.
</details>

**C8.** `LATERAL` makes a subquery run once per row of the tables listed before it.

<details><summary>Answer</summary>

**True**, logically. That is what allows it to refer to those tables' columns and use `LIMIT` per row.
</details>

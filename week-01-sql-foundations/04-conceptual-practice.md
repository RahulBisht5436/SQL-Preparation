# Week 01 Conceptual Practice

The exercises test whether you can *write* SQL. This file tests whether you *understand* it: whether you
can predict what a query will do before running it, and explain why. That is what interviews test, and it
is what stops bugs before they ship.

**How to use it**: answer each question out loud or on paper, *then* click to reveal the answer. If you
read the answers without attempting the questions first, you will recognise them but not recall them.

---

## Part A - Concept checks

**A1.** What does "SQL is declarative" mean? Which component of the database turns a query into actual
steps?

<details><summary>Answer</summary>

You describe the result you want (which rows, which columns, in what order), not the algorithm to produce
it. The **query planner** (optimizer) chooses the algorithm, for example a full table scan or an index
lookup, using statistics about the data. The **executor** then runs that plan. The same SQL can therefore
run with different plans as data grows, which is why performance can change without any code change.
</details>

**A2.** List the logical evaluation order of `SELECT`, `FROM`, `WHERE`, `ORDER BY`, `LIMIT`, `GROUP BY`,
`HAVING` and `DISTINCT`.

<details><summary>Answer</summary>

`FROM` → `WHERE` → `GROUP BY` → `HAVING` → `SELECT` → `DISTINCT` → `ORDER BY` → `LIMIT`/`OFFSET`.

This is the *logical* order that defines the result. The physical execution plan can differ, as long as it
produces the same result.
</details>

**A3.** Why can a `SELECT` alias be used in `ORDER BY` but not in `WHERE`?

<details><summary>Answer</summary>

`WHERE` is evaluated at step 2, before `SELECT` (step 5) has created the alias. `ORDER BY` is evaluated at
step 7, after the alias exists. (PostgreSQL also allows output aliases in `GROUP BY` as an extension, but
not in `WHERE` or `HAVING`.)
</details>

**A4.** What does `NULL = NULL` evaluate to? And `NULL <> 5`? And `NULL OR TRUE`? And `NULL AND FALSE`?

<details><summary>Answer</summary>

- `NULL = NULL`: UNKNOWN
- `NULL <> 5`: UNKNOWN
- `NULL OR TRUE`: **TRUE** (TRUE wins in `OR` regardless of the other side)
- `NULL AND FALSE`: **FALSE** (FALSE wins in `AND`)
</details>

**A5.** NULL is "not equal to itself" in a `WHERE` clause. So how many rows does
`SELECT DISTINCT city FROM customers` return for the NULL cities?

<details><summary>Answer</summary>

One. `DISTINCT`, `GROUP BY`, `UNION` and `PARTITION BY` treat all NULLs as a single group. Comparison
operators use three-valued logic; grouping and deduplication use "not distinct" semantics. Knowing both
rules, and that they differ, is the senior-level answer.
</details>

**A6.** What is the difference between `DELETE FROM t`, `TRUNCATE t` and `DROP TABLE t`?

<details><summary>Answer</summary>

- `DELETE` removes rows one at a time, supports `WHERE`, fires row triggers, and can be rolled back. It is
  slow on large tables and leaves dead row versions for `VACUUM` to clean up (in PostgreSQL).
- `TRUNCATE` removes all rows at once by deallocating storage. No `WHERE`, no row triggers, very fast.
  Transactional in PostgreSQL and SQL Server; implicitly commits in MySQL and Oracle.
- `DROP TABLE` removes the table itself: data, structure, indexes, constraints and permissions.
</details>

**A7.** Why should money not be stored in a `FLOAT` or `DOUBLE PRECISION` column?

<details><summary>Answer</summary>

Floating-point types are binary approximations. Most decimal fractions, such as 0.1, cannot be represented
exactly, so `0.1 + 0.2` gives `0.30000000000000004`, and summing millions of rows accumulates visible
rounding errors. `NUMERIC`/`DECIMAL` stores exact decimal values. Floats are for measurements where
approximation is acceptable, such as sensor readings or scientific values.
</details>

**A8.** What is the difference between `TIMESTAMP` and `TIMESTAMPTZ` in PostgreSQL?

<details><summary>Answer</summary>

`TIMESTAMPTZ` stores an absolute instant (internally UTC) and converts to the session's time zone for
display. `TIMESTAMP` stores a wall-clock reading with no zone attached: "10:00" with no way to know whose
10:00. For events that happen at a real moment (orders, logins, payments), use `TIMESTAMPTZ`. Despite the
name, `TIMESTAMPTZ` does not store the original time zone; if you need that, store it in a separate column.
</details>

**A9.** Name the five SQL sub-languages and give one statement from each.

<details><summary>Answer</summary>

DQL `SELECT`; DML `INSERT`/`UPDATE`/`DELETE`/`MERGE`; DDL `CREATE`/`ALTER`/`DROP`/`TRUNCATE`;
DCL `GRANT`/`REVOKE`; TCL `BEGIN`/`COMMIT`/`ROLLBACK`/`SAVEPOINT`. (Some sources fold DQL into DML.)
</details>

**A10.** What is a primary key? What is a foreign key? What does each protect against?

<details><summary>Answer</summary>

A **primary key** uniquely identifies each row; it is `UNIQUE` and `NOT NULL`. It protects against
duplicate and unidentifiable rows. A **foreign key** requires a column's value to exist as a key in another
table (or be NULL, if the column is nullable). It protects against orphans: an order for a customer who does
not exist, or deleting a customer who still has orders.
</details>

**A11.** What is autocommit, and why does it matter when you run an `UPDATE` by hand?

<details><summary>Answer</summary>

In autocommit mode (the default in `psql` and most drivers), every statement is its own transaction and
commits immediately on success. A mistaken `UPDATE` cannot be undone. Starting a transaction with `BEGIN`
lets you inspect the result and `ROLLBACK` if it is wrong.
</details>

**A12.** Why is `SELECT *` discouraged in application code but fine for exploration?

<details><summary>Answer</summary>

In application code it fetches unneeded columns (wasted I/O and network), prevents index-only scans, breaks
code that reads columns by position when the schema changes, and hides which columns the code depends on.
For an engineer exploring a table interactively none of that matters, and it is the fastest way to see the
data.
</details>

---

## Part B - Predict the output

Work out the answer without running the query. Then run it against the ShopSphere database to check.

**B1.** `SELECT 10 / 4, 10 / 4.0, 10 % 4;`

<details><summary>Answer</summary>

`2`, `2.5000000000000000`, `2`. Integer division truncates; one decimal operand makes it a decimal
division; `%` is the remainder.
</details>

**B2.** `SELECT 'SQL' || NULL, CONCAT('SQL', NULL), COALESCE(NULL, NULL, 'x', 'y');`

<details><summary>Answer</summary>

`NULL`, `SQL`, `x`. The `||` operator propagates NULL; `CONCAT` treats NULL as an empty string;
`COALESCE` returns the first non-NULL argument.
</details>

**B3.** How many rows? `SELECT * FROM employees WHERE department_id <> 2;`

<details><summary>Answer</summary>

**10**. 16 employees, minus 5 in Engineering (department 2), minus Tanvi, whose `department_id` is NULL.
`NULL <> 2` is UNKNOWN, so she is excluded even though she is clearly not in department 2.
</details>

**B4.** How many rows? `SELECT * FROM employees WHERE NOT (salary > 100000);`

<details><summary>Answer</summary>

**10**. Six employees earn more than 100,000 (ids 1, 2, 3, 7, 12, 14). `salary` is `NOT NULL`, so there is
no UNKNOWN case and `NOT` simply inverts. Compare with B3: the NULL trap only exists in nullable columns.
That is one reason `NOT NULL` constraints make a schema easier to query correctly.
</details>

**B5.** What does this return for a product priced exactly 100?

```sql
CASE WHEN unit_price > 100 THEN 'high'
     WHEN unit_price < 100 THEN 'low'
END
```

<details><summary>Answer</summary>

`NULL`. Neither branch matches and there is no `ELSE`. Boundary gaps like this are a classic bug; always
write an `ELSE`, and check that the boundaries are covered.
</details>

**B6.** Is this query deterministic? `SELECT first_name FROM employees ORDER BY salary LIMIT 1;`

<details><summary>Answer</summary>

**No.** Divya and Rahul both earn the lowest salary, 48,000. The database may return either, and the choice
can change between runs, versions or plans. Add a tie-breaker: `ORDER BY salary, employee_id`.
</details>

**B7.** How many rows? `SELECT * FROM orders WHERE order_date = '2024-12-31';`

<details><summary>Answer</summary>

**0**. `'2024-12-31'` becomes `2024-12-31 00:00:00`. Order 30 was placed at 23:30, so it does not match.
Use `order_date >= '2024-12-31' AND order_date < '2025-01-01'`.
</details>

**B8.** `SELECT ROUND(2.5), ROUND(3.5), ROUND(-2.5);` in PostgreSQL, with numeric input.

<details><summary>Answer</summary>

`3`, `4`, `-3`. For `NUMERIC`, PostgreSQL rounds half away from zero. For `DOUBLE PRECISION` it
typically rounds half to even ("banker's rounding"), so `ROUND(2.5::float8)` gives `2`. Rounding rules
differ by type and database, which matters for financial calculations; it is one more reason to use
`NUMERIC` for money.
</details>

---

## Part C - True or false

**C1.** `WHERE x IN (1, 2, NULL)` returns rows where `x` is NULL.

<details><summary>Answer</summary>

**False.** `IN` is a chain of `=` comparisons, and `NULL = NULL` is UNKNOWN. (Even worse: in Week 03 you
will see that `NOT IN (1, 2, NULL)` returns *no rows at all*.)
</details>

**C2.** A table's rows are returned in insertion order if you do not specify `ORDER BY`.

<details><summary>Answer</summary>

**False.** No order is guaranteed. It often *looks* like insertion order on small, freshly loaded tables,
but updates, deletes, parallel scans and index usage all change it.
</details>

**C3.** `COUNT(*)` and `COUNT(column)` always return the same number.

<details><summary>Answer</summary>

**False.** `COUNT(*)` counts rows; `COUNT(column)` counts non-NULL values in that column. On `customers`,
`COUNT(*)` is 20 and `COUNT(city)` is 18. Week 02 builds on this.
</details>

**C4.** `VARCHAR(255)` is faster than `TEXT` in PostgreSQL.

<details><summary>Answer</summary>

**False.** They are stored identically. `VARCHAR(n)` only adds a length check. Use `VARCHAR(n)` when the
limit is a real business rule, not out of a habit carried over from other databases.
</details>

**C5.** `BETWEEN 10 AND 20` includes both 10 and 20.

<details><summary>Answer</summary>

**True.** It is exactly `>= 10 AND <= 20`. Also note that `BETWEEN 20 AND 10` returns nothing, because the
lower bound must come first. (The standard `BETWEEN SYMMETRIC` accepts either order; PostgreSQL supports it.)
</details>

**C6.** Constraints slow down writes, so it is better to validate data in the application instead.

<details><summary>Answer</summary>

**False as a general rule.** Constraints cost a little on writes, but they are the only validation that
applies to *every* writer: every service, script, migration and manual fix. Application validation is still
useful for friendly error messages, but it is not a substitute. Bad data is far more expensive to clean up
than a few microseconds per insert. Senior engineers usually do both.
</details>

---

## Scoring yourself

- **Part A**: you should be able to answer 10 of 12 fluently before moving on.
- **Part B**: these are the questions interviewers use to separate people who have read about SQL from
  people who have used it. Every wrong prediction is worth re-reading the relevant concepts section for.
- **Part C**: C1 and C3 come back in Weeks 02 and 03 in more dangerous forms.

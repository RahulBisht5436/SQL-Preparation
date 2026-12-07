# Week 03 Concepts - Subqueries, CTEs and Set Operations

Weeks 01 and 02 wrote one query at a time. Real questions are usually layered: "customers who spend more
than the average customer" needs the average first, then the comparison. This week is about **composing
queries**: putting one query inside another (subqueries), naming the steps (CTEs), repeating a step until
a hierarchy is exhausted (recursive CTEs), and stacking result sets (set operations).

---

# Part 1 - Subqueries

## 1. In plain English: a question inside a question

"Which employees earn more than average?" is really two questions:

1. What is the average salary? (101125)
2. Which employees earn more than that number?

You could run the first, copy the number, and paste it into the second. A **subquery** lets the database
do the copy-and-paste for you, and keeps the answer correct when the data changes:

```sql
SELECT first_name, salary
FROM   employees
WHERE  salary > (SELECT AVG(salary) FROM employees);
```

The query in brackets runs first (conceptually), and its result is used as if you had typed it in.

## 2. Three shapes of subquery

What a subquery may be used for depends on the **shape** of what it returns.

```mermaid
graph TD
    S["Subquery"] --> A["Scalar<br/>1 row x 1 column"]
    S --> B["List<br/>N rows x 1 column"]
    S --> C["Table<br/>N rows x M columns"]
    A --> A1["Anywhere a value fits:<br/>SELECT, WHERE, HAVING"]
    B --> B1["IN, NOT IN,<br/>= ANY, > ALL"]
    C --> C1["FROM (derived table),<br/>EXISTS, JOIN LATERAL"]
```

| Shape | Example | Notes |
| --- | --- | --- |
| Scalar | `WHERE salary > (SELECT AVG(salary) FROM employees)` | Error if it returns 2+ rows; **NULL** if it returns 0 rows |
| List | `WHERE customer_id IN (SELECT customer_id FROM orders)` | A semi-join: each outer row is returned at most once |
| Table | `FROM (SELECT order_id, SUM(...) AS v FROM order_items GROUP BY order_id) AS t` | Called a **derived table**; you met it in the Week 02 fan-out fix |

There is also a **row** subquery, which compares several columns at once:
`WHERE (customer_id, order_date) = (SELECT customer_id, MAX(order_date) FROM ...)`. It is less common, but
worth recognising.

## 3. Correlated subqueries: "for each row..."

A subquery is **correlated** when it refers to a column of the outer query:

```sql
SELECT e.first_name, e.department_id, e.salary
FROM   employees e
WHERE  e.salary > (SELECT AVG(e2.salary)
                   FROM   employees e2
                   WHERE  e2.department_id = e.department_id);   -- refers to the outer row
```

Read it as "for each employee `e`, compute the average salary **of e's department**, then compare." The
inner query cannot be run on its own, because `e.department_id` means nothing outside.

| | Non-correlated | Correlated |
| --- | --- | --- |
| Refers to the outer query? | No | Yes |
| Can be run on its own? | Yes | No |
| Logical evaluation | Once | Once per outer row |
| Typical use | Compare with a global value | Compare with a per-group value; "exists a related row" |

"Once per outer row" is the **logical** model. The optimizer may rewrite the query into a join
(*decorrelation*) or cache results for repeated values, so a correlated subquery is not automatically
slow. But it can be, and section 12 explains how to tell.

## 4. `IN`, `EXISTS` and joins

These three can often answer the same question ("customers who have ordered") with different semantics:

```sql
-- IN: is the value in this list?
SELECT * FROM customers WHERE customer_id IN (SELECT customer_id FROM orders);

-- EXISTS: does at least one related row exist?
SELECT * FROM customers c WHERE EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.customer_id);

-- JOIN: combine rows (one output row PER MATCH)
SELECT DISTINCT c.* FROM customers c JOIN orders o ON o.customer_id = c.customer_id;
```

| | `IN (subquery)` | `EXISTS` | `JOIN` |
| --- | --- | --- | --- |
| Duplicates in output | No (semi-join) | No (semi-join) | Yes, one row per match; needs `DISTINCT` |
| Can use columns of the inner table in `SELECT` | No | No | Yes |
| Negated form is NULL-safe | **No** (`NOT IN`) | Yes (`NOT EXISTS`) | Yes (`LEFT JOIN ... IS NULL`) |
| Stops at first match | Yes | Yes | No |

Rule of thumb: use `EXISTS` / `NOT EXISTS` when you only need to know *whether* a related row exists; use
a join when you need its columns.

## 5. The `NOT IN` NULL trap

This is the single most important correctness lesson this week.

```sql
-- "Customers who have never referred anyone"
SELECT customer_id
FROM   customers
WHERE  customer_id NOT IN (SELECT referred_by_customer_id FROM customers);   -- returns 0 rows!
```

Most customers were not referred by anyone, so `referred_by_customer_id` contains NULLs. For any
customer `x`, `x NOT IN (1, 2, NULL)` expands to `x <> 1 AND x <> 2 AND x <> NULL`. The last comparison is
UNKNOWN, so the whole condition is at best UNKNOWN, and `WHERE` discards the row.

```mermaid
graph LR
    A["x NOT IN (1, 2, NULL)"] --> B["x <> 1 AND x <> 2 AND x <> NULL"]
    B --> C["TRUE AND TRUE AND UNKNOWN"]
    C --> D["UNKNOWN: row dropped"]
```

The fix, in order of preference:

1. `NOT EXISTS (SELECT 1 FROM customers r WHERE r.referred_by_customer_id = c.customer_id)`.
2. A `LEFT JOIN ... WHERE r.customer_id IS NULL` anti-join.
3. `NOT IN (SELECT ... WHERE col IS NOT NULL)`: correct, but fragile, because the next person to edit the
   query may remove the filter.

`NOT IN` is safe only when the inner column is declared `NOT NULL`. Even then, `NOT EXISTS` is never wrong.

## 6. `ANY` and `ALL`

`= ANY (subquery)` is the same as `IN`. `> ALL (subquery)` means "greater than every value", and
`> ANY` means "greater than at least one". Two edge cases:

- `> ALL` over an **empty** subquery is TRUE for every row (there is no value to fail against).
- `> ALL` over a subquery containing a **NULL** is never TRUE.

`> (SELECT MAX(...))` is usually clearer and has neither surprise.

---

# Part 2 - CTEs

## 7. In plain English: naming your steps

A long nested query reads inside out. A **common table expression** (CTE) lets you write the same logic
top to bottom, giving each step a name:

```sql
WITH order_values AS (                  -- step 1: one row per order
    SELECT order_id, SUM(quantity * unit_price * (1 - discount)) AS order_value
    FROM   order_items
    GROUP  BY order_id
),
big_orders AS (                         -- step 2: only the large ones
    SELECT * FROM order_values WHERE order_value > 1000
)
SELECT o.order_id, o.customer_id, b.order_value      -- step 3: add order details
FROM   big_orders b
JOIN   orders o ON o.order_id = b.order_id;
```

Think of CTEs as **temporary named views that exist for one statement only**. Later CTEs may refer to
earlier ones, and the final statement may refer to any of them, as many times as it likes.

## 8. Why CTEs matter in practice

- **Readability**: each step has a name that explains its purpose, and the query reads in execution
  order.
- **Debuggability**: you can test each step on its own: replace the final `SELECT` with
  `SELECT * FROM order_values` and check it.
- **No repetition**: a step used twice (a value list and its average, say) is written once.
- **Grain discipline**: a comment like `-- one row per customer` on each CTE makes fan-out bugs obvious
  before they happen.

What CTEs do *not* do: they do not make a query faster by themselves, and they do not persist after the
statement. For reuse across queries, create a **view**.

## 9. CTE versus subquery versus view versus temporary table

| | Scope | Stored? | Reusable within the statement | Typical use |
| --- | --- | --- | --- | --- |
| Derived table | One place in one statement | No | No | A one-off step |
| CTE | One statement | Maybe (planner decides, section 12) | Yes | Multi-step queries |
| View | Database object, every query | No (the definition only) | Across queries | Shared business logic |
| Materialized view | Database object | Yes, refreshed on demand | Across queries | Expensive, slowly changing reports |
| Temporary table | One session | Yes | Across statements in the session | Multi-statement ETL, intermediate results with indexes |

---

# Part 3 - Recursive CTEs

## 10. In plain English: "and their reports, and *their* reports..."

"Who works under Priya?" Her direct reports are one join away. Their reports are two joins away. But how
many joins do you write? You do not know the depth in advance, and it changes when the company does.

A **recursive CTE** answers "start here, then repeat this step until nothing new appears":

```sql
WITH RECURSIVE team AS (
    SELECT employee_id, first_name, 1 AS depth          -- anchor: the starting rows
    FROM   employees
    WHERE  manager_id = 2
    UNION ALL
    SELECT e.employee_id, e.first_name, t.depth + 1     -- recursive member: one more level
    FROM   employees e
    JOIN   team t ON e.manager_id = t.employee_id
)
SELECT * FROM team;
```

## 11. How a recursive CTE executes

```mermaid
graph TD
    A["1. Run the anchor"] --> B["Result = anchor rows<br/>Working set = anchor rows"]
    B --> C["2. Run the recursive member<br/>against the working set only"]
    C --> D{"3. Any new rows?"}
    D -->|yes| E["Append them to the result<br/>Working set = the new rows"]
    E --> C
    D -->|no| F["4. Return the result"]
```

Facts worth remembering:

- The recursive member sees only the **previous iteration's** rows, not the whole result.
- The anchor fixes the column types. Cast it if later iterations produce wider values
  (`first_name::text AS path`).
- Recursion stops when an iteration returns no rows. If the data contains a **cycle** (A manages B, B
  manages A) it never stops. Protect against that with a visited-ids array, PostgreSQL 14's
  `CYCLE ... SET ... USING ...` clause, a depth limit, or `statement_timeout`.
- `UNION` instead of `UNION ALL` discards rows already produced, which also breaks simple cycles.

Typical uses: org charts, category trees, threaded comments, bills of materials, graph reachability, and
**generating series** (numbers, dates) in databases without `generate_series`.

---

# Part 4 - Set operations

## 12. Stacking result sets

Joins put tables **side by side** (more columns). Set operations put result sets **on top of each other**
(rows combined, compared or subtracted).

| Operation | Returns | Duplicates |
| --- | --- | --- |
| `A UNION B` | Rows in A or B | Removed |
| `A UNION ALL B` | All rows of A, then all rows of B | Kept |
| `A INTERSECT B` | Rows in both | Removed (`INTERSECT ALL` keeps them) |
| `A EXCEPT B` | Rows in A that are not in B | Removed (`EXCEPT ALL` keeps them) |

Rules:

- Same number of columns on both sides, compatible types, matched **by position**. Column names come from
  the first query.
- One `ORDER BY` at the very end, for the combined result.
- Rows are compared as whole values, and **NULLs compare equal** (unlike `=` in `WHERE`).
- `INTERSECT` binds tighter than `UNION` and `EXCEPT`; use parentheses when mixing.

`UNION` has to sort or hash every row to find duplicates. When the inputs cannot overlap, or duplicates
are meaningful, use `UNION ALL`. A good habit is to write `UNION ALL` by default and switch to `UNION` only
when you can name the duplicates you are removing.

`EXCEPT` is a superb **testing tool**: to check that a refactored query returns the same rows as the
original, run `old EXCEPT new` and `new EXCEPT old`. Both must return nothing.

---

# Part 5 - LATERAL

## 13. A subquery that can see the row next to it

A normal derived table in `FROM` cannot refer to other tables in the same `FROM`. A **`LATERAL`**
subquery can, so it runs once per row of the tables before it. That makes "top N per group" natural:

```sql
SELECT c.name AS category, p.name, p.unit_price
FROM   categories c
CROSS  JOIN LATERAL (SELECT name, unit_price
                     FROM   products
                     WHERE  products.category_id = c.category_id
                     ORDER  BY unit_price DESC
                     LIMIT  2) AS p;
```

- `CROSS JOIN LATERAL` drops outer rows for which the subquery returns nothing.
- `LEFT JOIN LATERAL (...) ON TRUE` keeps them, with NULLs.
- SQL Server and Oracle spell it `CROSS APPLY` / `OUTER APPLY`. MySQL supports `LATERAL` from 8.0.14.

With an index on `products(category_id, unit_price DESC)`, each lateral call reads just two index entries,
which makes this one of the fastest top-N-per-group patterns on large tables.

---

# Part 6 - Technically speaking: what the optimizer does

## 14. Subqueries are rewritten, not executed literally

PostgreSQL's planner transforms subqueries before choosing a plan:

| You write | Planner may produce | Visible in `EXPLAIN` as |
| --- | --- | --- |
| Non-correlated scalar subquery | Evaluate once, reuse the value | `InitPlan` |
| `IN (subquery)`, `EXISTS (...)` | Semi-join | `Hash Semi Join`, `Nested Loop Semi Join` |
| `NOT EXISTS (...)`, `LEFT JOIN ... IS NULL` | Anti-join | `Hash Anti Join` |
| `NOT IN (subquery)` | Usually **not** an anti-join (NULL semantics forbid it) | `SubPlan` with a hashed lookup, or a per-row loop |
| Correlated scalar subquery in `SELECT` | Often a per-row `SubPlan` | `SubPlan`, executed once per outer row |
| Derived table / single-use CTE | Inlined into the outer query | No separate node |

The practical consequence: `NOT EXISTS` gives the planner more options than `NOT IN`, and a correlated
subquery in the `SELECT` list over a million-row outer query can mean a million index lookups. That is
fine with a good index and terrible without one.

## 15. Are CTEs an optimisation fence?

It depends on the database and version, which makes it a favourite senior interview question.

- **PostgreSQL 11 and earlier**: every CTE was materialised: computed once, stored, and opaque to the
  outer query (outer filters were not pushed in).
- **PostgreSQL 12 and later**: a CTE that is non-recursive, has no side effects and is referenced **once**
  is inlined like a subquery. A CTE referenced **more than once** is materialised by default. You can
  force either behaviour with `AS MATERIALIZED` or `AS NOT MATERIALIZED`.
- **SQL Server**: CTEs are always inlined (a CTE referenced twice is computed twice).
- **MySQL 8**: the optimizer chooses between merging and materialising.

Materialising is good when the CTE is expensive and read several times; it is bad when the outer query
filters to a few rows that could have been pushed down. Check `EXPLAIN`, do not assume.

## 16. Data-modifying CTEs (PostgreSQL)

A CTE may contain `INSERT`, `UPDATE` or `DELETE` with `RETURNING`, so one statement can move rows
atomically:

```sql
WITH archived AS (
    DELETE FROM orders
    WHERE  status = 'cancelled' AND order_date < '2024-01-01'
    RETURNING *
)
INSERT INTO orders_archive SELECT * FROM archived;
```

All parts of the statement see the same snapshot, and the whole thing commits or fails together. (The
course database has no `orders_archive` table; this is for illustration.)

---

# Part 7 - Senior perspective

## 17. Choosing the shape of a query

```mermaid
graph TD
    Q["What do you need?"] --> A{"Columns from the<br/>related table?"}
    A -->|yes| J["JOIN<br/>(watch the grain)"]
    A -->|"no, just whether<br/>it exists"| E["EXISTS / NOT EXISTS"]
    Q --> B{"Top N or 'latest'<br/>per group?"}
    B -->|yes| L["LATERAL ... LIMIT N<br/>or ROW_NUMBER (Week 04)"]
    Q --> C{"Hierarchy of<br/>unknown depth?"}
    C -->|yes| R["WITH RECURSIVE"]
    Q --> D{"Compare two<br/>whole result sets?"}
    D -->|yes| S["INTERSECT / EXCEPT"]
    Q --> F{"More than ~3 steps?"}
    F -->|yes| T["CTE pipeline,<br/>one grain comment per step"]
```

## 18. Managing complex SQL in a codebase

A 300-line report query with ten CTEs is normal in analytics. Keeping it correct over years is an
engineering problem:

- **Promote shared steps to views** (or dbt models) so that "completed revenue" is defined once, not
  copied into every report.
- **Test each step**: row counts, uniqueness of the declared grain (`GROUP BY key HAVING COUNT(*) > 1`
  returns nothing), and reconciliation against a trusted total.
- **Diff before deploying**: `old EXCEPT new` and `new EXCEPT old` on production-like data.
- **Watch the plan**: a CTE that is materialised, or a correlated subquery that runs per row, can turn
  a 2-second report into a 2-hour one as data grows. Keep `EXPLAIN (ANALYZE, BUFFERS)` output for critical
  reports and compare after changes.

## 19. Common pitfalls

**"My `NOT IN` returns nothing."** The subquery contains a NULL. Use `NOT EXISTS`.

**"`more than one row returned by a subquery used as an expression`."** A scalar subquery is not
actually scalar. Use `IN`, aggregate it, or fix the correlation.

**"My correlated subquery compares with the whole table."** The correlation is missing or the inner and
outer aliases are the same, so the inner alias shadows the outer one.

**"The recursive CTE never finishes."** A missing termination condition or a cycle in the data.

**"`column 5 has type character varying(50) in non-recursive term but type character varying overall`."** Cast the
anchor's column (`::text`).

**"My `UNION` lost rows."** It removed duplicates. Use `UNION ALL`.

**"The set operation mixed up columns."** Columns are matched by position, not by name.

## 20. Self-check questions

Answers are in [04-conceptual-practice.md](04-conceptual-practice.md).

1. Name the three shapes of subquery and where each may be used.
2. What does a scalar subquery return when it finds no rows?
3. What makes a subquery correlated? Can you run it on its own?
4. Why does `NOT IN` return no rows when the subquery contains a NULL?
5. When should you use `EXISTS` rather than a join?
6. Name three benefits of CTEs and one thing they do not do.
7. What are the anchor and the recursive member, and when does recursion stop?
8. What is the difference between `UNION` and `UNION ALL`, and which should be your default?
9. What can a `LATERAL` subquery do that a normal derived table cannot?
10. Is a CTE an optimisation fence in PostgreSQL 17?

## 21. Where this goes next

Several tasks this week, such as "latest order per customer", "top 2 per category" and "compare with the
department average", needed a subquery per row. Week 04 introduces **window functions**, which compute
per-group values *without* collapsing rows, and solve all of these in a single pass over the data.

---

Study material: [02-resources.md](02-resources.md) | Syntax: [03-cheatsheet.md](03-cheatsheet.md) |
Conceptual practice: [04-conceptual-practice.md](04-conceptual-practice.md) |
Hands-on: [exercises/](exercises/) | Interview prep: [interview-questions.md](interview-questions.md)

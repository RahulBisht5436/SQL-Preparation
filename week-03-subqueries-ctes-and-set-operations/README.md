# Week 03 - Subqueries, CTEs and Set Operations

> From "one query, one level" to "I can break any problem into named steps, and I know which form of
> subquery is correct and which is a trap."

> **Status: outline.** The topics, exercises and resources below are the plan for this week. The full
> concepts file, exercises and solutions will follow the same format as
> [Week 01](../week-01-sql-foundations/README.md) and [Week 02](../week-02-aggregations-and-joins/README.md).

## Learning outcomes

1. Write scalar, row, table (derived) and correlated subqueries, and say which kind each one is.
2. Choose correctly between `IN`, `EXISTS` and joins, and explain the **`NOT IN` NULL trap**.
3. Structure complex queries as readable pipelines with CTEs (`WITH ... AS`).
4. Walk hierarchies of unknown depth with **recursive CTEs** (the org chart, the category tree).
5. Combine result sets with `UNION`, `UNION ALL`, `INTERSECT` and `EXCEPT`, and know when duplicates matter.
6. Use `LATERAL` joins for "top N per group" and per-row computations.
7. Reason about how the optimizer treats subqueries and CTEs (inlining, materialisation, decorrelation).

## Topic outline

### Level 1 - Foundations
- What a subquery is: a query used as a value, a list or a table
- Scalar subqueries in `SELECT` and `WHERE` (for example "employees earning above the company average")
- Subqueries in `FROM` (derived tables), revisiting the Week 02 fan-out fix
- `IN (subquery)` and `NOT IN (subquery)`
- `UNION` vs `UNION ALL`; column count and type rules

### Level 2 - Intermediate
- Correlated subqueries: the subquery that runs "per outer row" (conceptually)
- `EXISTS` / `NOT EXISTS`, semi-joins and anti-joins
- **The `NOT IN` NULL trap**: why one NULL in the subquery makes the whole result empty
- CTEs as named steps: readability, reuse within a query, debugging step by step
- `INTERSECT` and `EXCEPT`, and using `EXCEPT` to diff two result sets (data reconciliation)
- `generate_series` and calendar tables for gap-free reports

### Level 3 - Advanced and senior
- Recursive CTEs: anchor member, recursive member, termination; depth and path tracking; cycle detection
  (`CYCLE` clause in PostgreSQL 14+)
- `LATERAL` joins: top-N per group, calling set-returning functions per row
- Data-modifying CTEs (`WITH moved AS (DELETE ... RETURNING ...) INSERT ...`)
- Optimizer behaviour: subquery decorrelation, semi-join and anti-join plans, CTE inlining vs
  `MATERIALIZED` / `NOT MATERIALIZED` (PostgreSQL 12+)
- When a correlated subquery is fine and when it causes per-row execution at scale
- Readability vs performance: when to refactor a 300-line CTE chain into views or staged tables

## Planned exercises

| # | Exercise | Focus |
| --- | --- | --- |
| 1 | Subqueries as values and lists | Scalar subqueries, above-average comparisons, `IN` |
| 2 | Correlated subqueries and EXISTS | Latest order per customer, customers who bought from every category |
| 3 | The NOT IN trap | Reproduce the empty result with a NULL, then fix it three ways |
| 4 | Refactor with CTEs | Rewrite the Week 02 customer summary as a CTE pipeline |
| 5 | Recursive CTEs | Full reporting chain for each employee; category paths such as `Electronics > Computers` |
| 6 | Set operations | Customers active in both 2023 and 2024, churned customers, reconciliation with `EXCEPT` |
| 7 | Mini-capstone | Cohort-style report: first-order month, repeat purchase, time to second order |

## Planned interview questions

- Difference between a correlated and a non-correlated subquery
- `IN` vs `EXISTS` vs `JOIN`: correctness and performance
- Why `NOT IN` returns nothing when the list contains NULL
- `UNION` vs `UNION ALL` (and why `UNION ALL` is the default choice)
- Write a recursive query for an org chart
- Senior: "Is a CTE an optimisation fence?" (Depends on the database and version)
- Staff: managing complex reporting SQL in a codebase (views, dbt models, testing)

## Starter resources

| Resource | Type | Link |
| --- | --- | --- |
| Recursive SQL Queries Tutorial - techTFQ | Video | https://www.youtube.com/watch?v=7hZYh9qXxe4 |
| SQL Full Course (30 Hours) - Data with Baraa (subqueries and CTE sections) | Video | https://www.youtube.com/watch?v=SSKVgrwhzus |
| PostgreSQL docs: `WITH` queries (CTEs, recursion) | Docs | https://www.postgresql.org/docs/current/queries-with.html |
| PostgreSQL docs: subquery expressions (`EXISTS`, `IN`, `ANY`, `ALL`) | Docs | https://www.postgresql.org/docs/current/functions-subquery.html |
| PostgreSQL docs: combining queries (`UNION`, `INTERSECT`, `EXCEPT`) | Docs | https://www.postgresql.org/docs/current/queries-union.html |
| Modern SQL: `WITH` and `WITH RECURSIVE` | Article | https://modern-sql.com/feature/with |
| PostgreSQL Exercises: "Joins and Subqueries" and "Recursive" | Practice | https://pgexercises.com/ |

## Planned files

```
week-03-subqueries-ctes-and-set-operations/
├── README.md
├── 01-concepts.md
├── 02-resources.md
├── 03-cheatsheet.md
├── 04-conceptual-practice.md
├── interview-questions.md
├── exercises/README.md
└── solutions/exercise-01 ... exercise-07 (solution.sql + explanation.md)
```

---

Previous: [Week 02](../week-02-aggregations-and-joins/README.md) | Up: [Course index](../index/README.md) |
Next: [Week 04 - Window Functions and Analytics](../week-04-window-functions-and-analytics/README.md)

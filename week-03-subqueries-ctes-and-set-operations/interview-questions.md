# Week 03 Interview Questions - Subqueries, CTEs and Set Operations

Three levels: **Level 1** junior and mid-level, **Level 2** senior, **Level 3** staff and architect.
Answer out loud first, then read.

Subqueries and CTEs appear in almost every live SQL exercise, because most interview problems need more
than one step. The `NOT IN` trap and "is a CTE an optimisation fence?" are two of the most reliable
signals interviewers use to separate people who have *used* SQL from people who *understand* it.

---

## Level 1 - Junior and mid-level

### Q1. What is the difference between a correlated and a non-correlated subquery?

**Short answer**: A non-correlated subquery is independent of the outer query and can run on its own; it
is logically evaluated once. A correlated subquery refers to columns of the outer query, so it is
logically evaluated once per outer row.

**Deeper explanation**: Give an example of each: "employees earning above the **company** average"
(non-correlated) versus "above **their department's** average" (correlated). Then add the nuance: the
optimizer may decorrelate a correlated subquery into a join, so "once per row" is the logical model, not
necessarily the execution.

**Follow-ups**: "How would you check whether it really runs per row?" (`EXPLAIN`: look for a `SubPlan`
node under the outer scan.) "How else could you write the department comparison?" (Join to a derived
table of department averages, or a window function: `AVG(salary) OVER (PARTITION BY department_id)`.)

---

### Q2. `IN`, `EXISTS` or `JOIN`: which do you use, and why?

**Short answer**: `EXISTS` (or `IN`) when I only need to know whether a related row exists; a `JOIN` when
I need columns from the related table. For the negative case, `NOT EXISTS`, never `NOT IN` on a nullable
column.

**Deeper explanation**: `IN` and `EXISTS` are semi-joins: each outer row is returned at most once. A join
returns one row per match, so "customers who have ordered" via a join needs `DISTINCT`, which costs a
sort or hash and can hide fan-out. Performance: modern planners turn `IN` and `EXISTS` into the same
semi-join plan, so choose for correctness and clarity.

**Red flags**: "`EXISTS` is always faster than `IN`." That was true of some old databases; it is not a
rule today.

---

### Q3. Why does this query return no rows?

```sql
SELECT * FROM customers
WHERE  customer_id NOT IN (SELECT referred_by_customer_id FROM customers);
```

**Short answer**: The subquery returns at least one NULL. `x NOT IN (..., NULL)` means `... AND x <> NULL`,
which is UNKNOWN, so the condition is never TRUE.

**Deeper explanation**: Show the three fixes (`NOT EXISTS`, `LEFT JOIN ... IS NULL`, `NOT IN` with an
`IS NOT NULL` filter) and say which you prefer and why: `NOT EXISTS`, because it is NULL-safe by design,
reads like the requirement, and gives the planner an anti-join. Mention that `NOT IN` is safe only when
the column is declared `NOT NULL`.

**Follow-up**: "Does `IN` have the same problem?" (No: a NULL in the list only makes non-matching rows
UNKNOWN instead of FALSE, and both are filtered out. The bug appears only when you negate.)

---

### Q4. `UNION` vs `UNION ALL`?

**Short answer**: `UNION` removes duplicates; `UNION ALL` keeps them. `UNION ALL` is cheaper because it
skips the de-duplication step.

**Deeper explanation**: My default is `UNION ALL`. I use `UNION` only when I can name the duplicates I
want removed. Removing duplicates you did not intend to (two identical order lines, two payments of the
same amount) is a silent data bug. Mention the rules: same number of columns, compatible types, matched
by position, names from the first query, one `ORDER BY` at the end.

---

### Q5. Write a query that returns each employee with their full management chain.

**Short answer**:

```sql
WITH RECURSIVE org AS (
    SELECT employee_id, first_name, manager_id, 1 AS level, first_name::text AS path
    FROM   employees
    WHERE  manager_id IS NULL
    UNION ALL
    SELECT e.employee_id, e.first_name, e.manager_id, o.level + 1, o.path || ' > ' || e.first_name
    FROM   employees e
    JOIN   org o ON e.manager_id = o.employee_id
)
SELECT * FROM org ORDER BY path;
```

**Deeper explanation**: Name the parts (anchor, recursive member, termination when no new rows appear),
explain the `::text` cast (the anchor fixes the column type), and volunteer the risk: a cycle in the data
makes this run forever. Mention the `CYCLE` clause (PostgreSQL 14+), a visited-ids array, or a depth limit.

---

## Level 2 - Senior

### Q6. Is a CTE an optimisation fence?

**Short answer**: It depends on the database and version. In PostgreSQL before 12, yes, always. Since 12,
a CTE referenced once (non-recursive, no side effects) is inlined; one referenced several times is
materialised by default, and you can override either with `MATERIALIZED` / `NOT MATERIALIZED`. SQL Server
always inlines. MySQL 8's optimizer chooses.

**Deeper explanation**: Explain the trade-off. Materialising helps when an expensive CTE is read several
times; it hurts when the outer query filters down to a few rows that could have been pushed into the
CTE (for example, a CTE over all orders followed by `WHERE customer_id = 42`). The right move is to read
`EXPLAIN` (look for `CTE Scan`), not to rely on folklore.

**Red flags**: "CTEs are just for readability, they never affect performance," or "never use CTEs, they
are slow." Both are outdated generalisations.

---

### Q7. Find, for each customer, their most recent order. Give two different solutions and compare them.

**Short answer**:

```sql
-- 1. Correlated subquery (portable, returns ties)
SELECT o.* FROM orders o
WHERE  o.order_date = (SELECT MAX(order_date) FROM orders o2 WHERE o2.customer_id = o.customer_id);

-- 2. LATERAL (top-N friendly, one row per customer)
SELECT c.customer_id, last_o.*
FROM   customers c
CROSS  JOIN LATERAL (SELECT order_id, order_date FROM orders o
                     WHERE o.customer_id = c.customer_id
                     ORDER BY order_date DESC, order_id DESC LIMIT 1) AS last_o;
```

**Deeper explanation**: Compare tie handling (the first returns all tied rows, the second exactly one
with a deterministic tie-break), extensibility (`LIMIT 3` gives the top 3), and performance (both want an
index on `orders(customer_id, order_date DESC)`; with it, `LATERAL` reads one index entry per customer).
Mention `DISTINCT ON` (PostgreSQL only) and `ROW_NUMBER()` (Week 04) as the other standard answers.

---

### Q8. Find customers who bought from every product category.

**Short answer**: This is relational division. Two standard forms:

```sql
-- Double NOT EXISTS: no category that the customer has not bought from
SELECT c.* FROM customers c
WHERE NOT EXISTS (
    SELECT 1 FROM categories cat
    WHERE NOT EXISTS (
        SELECT 1 FROM orders o JOIN order_items oi USING (order_id) JOIN products p USING (product_id)
        WHERE o.customer_id = c.customer_id AND p.category_id = cat.category_id));

-- Counting
SELECT o.customer_id
FROM   orders o JOIN order_items oi USING (order_id) JOIN products p USING (product_id)
GROUP  BY o.customer_id
HAVING COUNT(DISTINCT p.category_id) = (SELECT COUNT(*) FROM categories);
```

**Deeper explanation**: Point out the edge cases: categories with no products (no one can buy from them,
so the answer is empty; is that intended?), products with no category (`COUNT(DISTINCT)` ignores NULLs,
fine), and the counting version needing the set of categories to be restricted consistently on both
sides of the comparison.

---

### Q9. How would you verify that a refactored report returns exactly the same data as the old one?

**Short answer**: Run `old EXCEPT new` and `new EXCEPT old`; both must return zero rows. If duplicates
matter, use `EXCEPT ALL`, or compare `COUNT(*)` as well.

**Deeper explanation**: Run it on production-like data, not a tiny sample, and include edge cases (NULLs,
empty groups, ties). For numeric columns, round both sides consistently first, because floating-point
results can differ in the last digit with a different evaluation order. Turn the check into an automated
test so the next refactor is safe too.

---

## Level 3 - Staff and architect

### Q10. Your analytics codebase has dozens of 300-line SQL queries with nested CTEs. Bugs are frequent and changes are scary. What do you do?

**Short answer**: Treat SQL as code: modularise shared logic into views or models (for example dbt),
test the data, review changes with diffs, and monitor plans and run times.

**Deeper explanation**:

- **Single definitions**: "completed revenue", "active customer" and similar concepts become one model
  each, referenced everywhere, instead of being copy-pasted into every query.
- **Declared grain and tests**: each model documents its grain and has tests for uniqueness of that
  grain, not-null keys, accepted values and referential integrity. Reconciliation tests compare totals
  against a trusted source.
- **Change safety**: pull requests run the old and new versions and diff the results with `EXCEPT`.
- **Performance**: materialise expensive, widely used intermediate results (tables or materialised views
  refreshed on a schedule) instead of recomputing them in every CTE chain. Track query plans and run
  times for critical reports.
- **Ownership**: each model has an owner and documentation, so "what does this number mean?" has an
  answer.

---

### Q11. A recursive query over a product-dependency graph is timing out in production. How do you approach it?

**Short answer**: First confirm it terminates (cycle detection, depth limit), then look at the plan and
data volume per iteration, and if the graph is read far more than it changes, precompute the closure.

**Deeper explanation**:

1. **Cycles**: a dependency graph is not guaranteed to be a tree. Add `CYCLE` (PostgreSQL 14+) or a
   visited-path array, and a hard depth limit. Set `statement_timeout` so a runaway query fails fast.
2. **Explosion**: in a DAG, the same node is reachable by many paths, so `UNION ALL` can produce
   exponentially many rows. Switching to `UNION` (or tracking visited nodes) de-duplicates per iteration.
3. **Plan**: the recursive member runs once per level. Make sure the join inside it uses an index on
   the parent/child column; check with `EXPLAIN (ANALYZE, BUFFERS)`.
4. **Model change**: for read-heavy workloads, maintain a **closure table** (every ancestor/descendant
   pair with its depth), updated on write, or use PostgreSQL's `ltree` extension for materialised paths.
   Reads become simple indexed lookups.

---

## How to practise these

1. Answer each question out loud in under two minutes, then compare with the short answer.
2. For Q5, Q7 and Q8, write the query from scratch against the course database, then run it.
3. For Q6, run `EXPLAIN` on a CTE referenced once and twice, and find the `CTE Scan` node.
4. Explain Q3 to someone who does not know SQL. If you can, you understand three-valued logic.

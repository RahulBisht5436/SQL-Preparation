# Week 02 Interview Questions - Aggregations and Joins

Three levels: **Level 1** junior and mid-level, **Level 2** senior, **Level 3** staff and architect.
Answer out loud first, then read.

Joins and `GROUP BY` are the most frequently tested SQL topics in interviews at every level. Expect at
least one live-coding question from this week in almost any SQL interview.

---

## Level 1 - Junior and mid-level

### Q1. Explain the different types of joins.

**Short answer**: `INNER JOIN` returns only rows that match in both tables. `LEFT JOIN` returns every row
from the left table plus matches from the right, with NULLs where there is no match. `RIGHT JOIN` is the
mirror image. `FULL OUTER JOIN` returns every row from both, matched where possible. `CROSS JOIN` returns
every combination. A self join joins a table to itself under two aliases.

**Deeper explanation**: Define a join as "the Cartesian product filtered by the join condition, plus NULL-
padded unmatched rows for outer joins." That definition explains why joins can return more rows than
either input, which the Venn-diagram explanation cannot.

**Follow-ups**: "When would you use a self join?" (Hierarchies such as employee and manager, comparing rows
within a table, finding pairs.) "Have you ever used a `RIGHT JOIN`?" (A good answer: rarely; it can always
be rewritten as a `LEFT JOIN`, which reads more naturally.)

---

### Q2. What is the difference between `WHERE` and `HAVING`?

**Short answer**: `WHERE` filters rows before grouping; `HAVING` filters groups after aggregation. So
aggregates can appear in `HAVING` but not in `WHERE`.

**Deeper explanation**: Tie it to the evaluation order: `FROM` → `WHERE` → `GROUP BY` → `HAVING` →
`SELECT`. Add the performance point: non-aggregate conditions should be in `WHERE` so fewer rows reach the
grouping step.

**Red flags**: "HAVING is used with GROUP BY and WHERE without it." True-ish but shows no understanding.

---

### Q3. Find customers who have never placed an order.

**Short answer**: Three standard ways:

```sql
-- 1. LEFT JOIN anti-join
SELECT c.* FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL;

-- 2. NOT EXISTS (usually the clearest and the safest)
SELECT c.* FROM customers c
WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.customer_id);

-- 3. NOT IN (dangerous if the subquery can return NULL)
SELECT c.* FROM customers c
WHERE c.customer_id NOT IN (SELECT customer_id FROM orders);
```

**What the interviewer is testing**: Whether you know more than one way, and whether you know the `NOT IN`
NULL trap: if the subquery returns any NULL, `NOT IN` returns no rows at all. (Covered fully in Week 03.)
Modern optimizers usually turn options 1 and 2 into the same anti-join plan.

---

### Q4. What is the difference between `COUNT(*)`, `COUNT(1)` and `COUNT(column)`?

**Short answer**: `COUNT(*)` and `COUNT(1)` both count rows and are equivalent in every major database.
`COUNT(column)` counts non-NULL values in that column.

**Deeper explanation**: The myth that `COUNT(1)` is faster than `COUNT(*)` is false in modern databases.
The interesting case is `LEFT JOIN`: `COUNT(*)` counts the NULL-extended row of an unmatched parent as 1,
while `COUNT(child.id)` correctly gives 0.

---

### Q5. Find the second-highest salary.

**Short answer**:

```sql
SELECT MAX(salary)
FROM   employees
WHERE  salary < (SELECT MAX(salary) FROM employees);
```

**Deeper explanation**: Mention the edge cases interviewers look for. If there is no second salary (one
employee, or everyone earns the same), this returns NULL, which is usually the desired behaviour. Ties: this
returns the second-highest *distinct* salary. Alternatives: `ORDER BY salary DESC OFFSET 1 LIMIT 1` (returns
the second *row*, which is wrong if the top salary is shared, unless you use `SELECT DISTINCT salary`), and
`DENSE_RANK()` (Week 04), which generalises to "Nth highest."

---

## Level 2 - Senior

### Q6. A revenue dashboard shows a higher total than the finance system. What do you suspect, and how do you investigate?

**Short answer**: Fan-out: a join that multiplies rows before a `SUM`, typically joining two independent
one-to-many tables (such as order lines and payments, or orders and shipments) to the same parent.

**Deeper explanation**: Investigation steps:

1. State the intended grain of the query, then check it: compare `COUNT(*)` with
   `COUNT(DISTINCT intended_key)`. If they differ, rows are duplicated.
2. Remove the aggregation and inspect the raw joined rows for one order known to have several children.
3. Find which join multiplies rows, then fix by pre-aggregating each child to the parent's grain in a
   derived table or CTE before joining.
4. Reconcile the fixed total against finance, and add a test or data-quality check that compares the two
   regularly.

Also consider the other direction of causes. Totals that are too *low* come from inner joins on nullable
keys dropping rows. A total that differs only for some periods points to time zones or date boundaries.

**Red flags**: "Add `DISTINCT`." It hides the problem and breaks sums of legitimately equal values.

---

### Q7. Why does a `LEFT JOIN` sometimes return fewer rows than expected?

**Short answer**: A condition on the right-hand table was placed in `WHERE`. Unmatched rows have NULLs in
the right-hand columns, the condition evaluates to UNKNOWN, and `WHERE` removes them, turning the outer
join into an inner join.

**Deeper explanation**: The fix is to move the condition into the `ON` clause. One exception is the
anti-join pattern, `WHERE right.id IS NULL`, which deliberately keeps *only* the unmatched rows. Another
subtle case: a later `INNER JOIN` to a table that is joined *through* the right-hand table also drops the
NULL-extended rows. Once you go `LEFT`, every subsequent join along that path usually needs to be `LEFT` too.

---

### Q8. How does a database execute a join? Compare nested loop, hash and merge joins.

**Short answer**: A nested loop probes the inner input once per outer row, which is ideal for a small outer
input with an index on the inner side. A hash join builds a hash table on the smaller input and probes it
while scanning the larger one, which suits large unsorted inputs with an equality condition. A merge join
walks two inputs sorted on the join key, which suits inputs that are already sorted or very large.

**Deeper explanation**: The planner chooses based on estimated row counts, so **bad statistics produce bad
join choices**. A classic incident: the planner estimates 1 row, chooses a nested loop, actually gets
1 million rows, and the query takes hours. The fixes are `ANALYZE`, extended statistics for correlated
columns, or rewriting the query. Hash joins spill to disk when the hash table exceeds memory (`work_mem` in
PostgreSQL), which shows up as a sudden slowdown once data grows past a threshold. Non-equi joins cannot use
hash joins.

---

### Q9. Write a query that shows monthly revenue for 2024, including months with zero revenue.

**Short answer**: Generate the months, then `LEFT JOIN` the facts:

```sql
SELECT m.month::date,
       COALESCE(SUM(oi.quantity * oi.unit_price * (1 - oi.discount)), 0) AS revenue
FROM   generate_series('2024-01-01'::date, '2024-12-01'::date, INTERVAL '1 month') AS m (month)
LEFT   JOIN orders o
       ON  o.order_date >= m.month
       AND o.order_date <  m.month + INTERVAL '1 month'
       AND o.status IN ('delivered', 'shipped')
LEFT   JOIN order_items oi ON oi.order_id = o.order_id
GROUP  BY m.month
ORDER  BY m.month;
```

**What the interviewer is testing**: Whether you know that `GROUP BY` cannot invent rows, and whether you put
the filters in `ON` so the `LEFT JOIN` survives. In databases without `generate_series`, use a recursive CTE
or a permanent calendar table. Mature data warehouses always have a date dimension table for this reason.

---

## Level 3 - Staff and architect

### Q10. Your team's reports frequently disagree with each other. Different dashboards show different "revenue." How do you fix this structurally?

**Short answer**: The problem is not SQL skill; it is that business definitions live in many people's
queries. Define core metrics once, in a governed and tested layer, and make every report consume that layer.

**Deeper explanation**:

- **One definition per metric**: "Revenue = delivered or shipped order lines, net of line discount, in the
  order's local date." Write it down, and get finance to sign it off.
- **One implementation**: a view, a dbt model, or a semantic/metrics layer that encodes the definition,
  including the grain and the join logic. Analysts select from it instead of rejoining raw tables.
- **Tests**: automated checks for grain uniqueness (no duplicate keys), referential integrity, and
  reconciliation against the system of record.
- **Ownership**: each metric has an owner who approves changes.

The point to make is that the fan-out and dropped-row bugs from this week are not mainly individual mistakes.
They are what you should expect when every analyst rebuilds the same joins by hand. The way to eliminate
them is architecture: build the join logic once, test it, and reuse it.

---

### Q11. When would you denormalise to avoid joins, and what does it cost?

**Short answer**: When a join on a hot path is measurably too expensive and cannot be fixed with indexing or
query design, or in analytical systems where wide, pre-joined tables make queries simpler and faster. The
cost is duplicated data that must be kept consistent.

**Deeper explanation**: Options from least to most invasive: add the right indexes; cache at the application
layer; use a materialised view that is refreshed on a schedule; copy a few stable columns onto the child row
(for example storing `unit_price` on `order_items`, which ShopSphere already does, and which is actually a
*correctness* requirement because prices change); and build fully denormalised read models (CQRS, or star
schemas in a warehouse). Each step trades write complexity and staleness for read speed. Joins on properly
indexed keys are cheap in a relational database. "Joins are slow" is usually a missing index or a fan-out,
not a reason to abandon normalisation. Week 05 and Week 08 return to this.

---

## How to practise these

1. Write Q3, Q5 and Q9 against ShopSphere from memory, then compare with a solution.
2. For Q6, re-create the fan-out from Exercise 5 and explain it in two minutes as if to a product manager.
3. For Level 3, practise answering in the order: problem, root cause, options, recommendation, trade-offs.

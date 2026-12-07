# Week 02 Concepts - Aggregations and Joins

Week 01 looked at one row of one table at a time. This week adds the two ideas that make SQL powerful:
**aggregation** (many rows in, one summary row out) and **joins** (combining rows from several tables).
Almost every real report uses both, and almost every wrong number in a real report comes from getting
one of them subtly wrong.

---

# Part 1 - Aggregation

## 1. In plain English: summarising

Imagine a shoebox full of receipts. Some questions need every receipt: "show me all purchases over
1,000." Others need a **summary**: "how much did I spend in total?", "what was my biggest purchase?",
"how much did I spend *per shop*?"

The first kind is `WHERE`. The second kind is **aggregation**: many rows go in, one number comes out. The
third kind, "per shop," is **grouping**: first sort the receipts into piles, one pile per shop, then
summarise each pile.

```mermaid
graph LR
    subgraph rows [6 customer rows]
        r1[India]
        r2[USA]
        r3[India]
        r4[UK]
        r5[India]
        r6[USA]
    end
    subgraph groups [GROUP BY country]
        g1["India pile"]
        g2["USA pile"]
        g3["UK pile"]
    end
    subgraph result [One row per group]
        o1["India | 3"]
        o2["USA | 2"]
        o3["UK | 1"]
    end
    r1 --> g1
    r3 --> g1
    r5 --> g1
    r2 --> g2
    r6 --> g2
    r4 --> g3
    g1 --> o1
    g2 --> o2
    g3 --> o3
```

## 2. The aggregate functions

| Function | Returns | NULL handling |
| --- | --- | --- |
| `COUNT(*)` | Number of **rows** | Counts every row, NULLs or not |
| `COUNT(col)` | Number of **non-NULL values** in `col` | Skips NULLs |
| `COUNT(DISTINCT col)` | Number of distinct non-NULL values | Skips NULLs |
| `SUM(col)` | Total | Skips NULLs; **NULL if there are no non-NULL values** |
| `AVG(col)` | Mean | Skips NULLs (they are not counted as zero) |
| `MIN(col)`, `MAX(col)` | Smallest, largest | Skip NULLs; work on numbers, text and dates |
| `STRING_AGG(col, ', ')` | Values joined into one string | Skips NULLs (PostgreSQL; MySQL `GROUP_CONCAT`, SQL Server `STRING_AGG`) |

Three consequences that show up in interviews and production bugs:

**`COUNT(*)` and `COUNT(col)` answer different questions.** On `customers`, `COUNT(*)` is 20 and
`COUNT(city)` is 18. Neither is wrong; they mean different things.

**`AVG` ignores NULLs, which changes its meaning.** Four of 16 employees have a commission. The average
commission is 0.0825 *among those who have one* and 0.0206 *across all employees*. Both are "the average
commission." A report that does not say which is misleading.

**`SUM` of nothing is NULL, not 0.** `COUNT` over zero rows returns 0, but `SUM`, `AVG`, `MIN` and `MAX`
return NULL. In application code, a NULL total for a quiet month can crash a dashboard or display as
blank. Wrap with `COALESCE(SUM(x), 0)` when zero is the right business answer.

### Conditional aggregation: several summaries in one pass

```sql
SELECT COUNT(*)                                       AS all_orders,
       COUNT(*) FILTER (WHERE status = 'delivered')   AS delivered,
       COUNT(*) FILTER (WHERE status = 'cancelled')   AS cancelled
FROM   orders;
```

`FILTER (WHERE ...)` is standard SQL and supported by PostgreSQL and SQLite. Everywhere else, use the
`CASE` form, which works in every database:

```sql
SUM(CASE WHEN status = 'delivered' THEN 1 ELSE 0 END) AS delivered
```

This is the foundation of **pivoting** (turning row values into columns), which Week 04 builds on. It
also matters for performance: one pass over the table with five conditional aggregates is much cheaper
than five separate queries.

## 3. GROUP BY: one row per group

```sql
SELECT department_id,
       COUNT(*)              AS headcount,
       ROUND(AVG(salary), 2) AS avg_salary
FROM   employees
GROUP  BY department_id;
```

### The golden rule

**Every column in the `SELECT` list must either be in the `GROUP BY` or be inside an aggregate function.**

```sql
-- ERROR: column "employees.first_name" must appear in the GROUP BY clause
SELECT department_id, first_name, COUNT(*)
FROM   employees
GROUP  BY department_id;
```

The database is not being pedantic. Department 2 has five employees: *which* first name should it show?
There is no correct answer, so the query is meaningless.

Two nuances a senior engineer should know:

- **Functional dependency.** PostgreSQL lets you group by a table's primary key and then select any other
  column of that table, because the key determines them: `GROUP BY c.customer_id` then
  `SELECT c.first_name`. This is standard SQL (SQL:1999), but not every database implements it.
- **MySQL's old behaviour.** Before MySQL 5.7 made `ONLY_FULL_GROUP_BY` the default, MySQL silently picked
  an arbitrary value for non-grouped columns. Code written in that era may return nondeterministic
  results without any error. If you inherit an old MySQL codebase, this is worth auditing.

### Grouping by expressions

You can group by anything you can compute. The most common case in reporting is time buckets:

```sql
SELECT DATE_TRUNC('month', order_date) AS month,
       COUNT(*)                        AS orders
FROM   orders
GROUP  BY DATE_TRUNC('month', order_date)
ORDER  BY month;
```

Notice that months with no orders simply do not appear. GROUP BY can only summarise rows that exist. To
show empty months as zero, generate the full list of months and `LEFT JOIN` the data to it (Exercise 4.5
uses the same idea, and Week 03 does it with `generate_series`).

### NULL forms its own group

All employees with a NULL `department_id` land in **one** group. As in Week 01, comparison operators
treat NULLs as unknown, but grouping treats them as equal.

## 4. HAVING: filtering groups

`WHERE` filters **rows** before grouping. `HAVING` filters **groups** after aggregation.

```sql
SELECT customer_id, COUNT(*) AS orders
FROM   orders
WHERE  status <> 'cancelled'      -- row filter: runs first
GROUP  BY customer_id
HAVING COUNT(*) > 2;              -- group filter: runs after counting
```

Go back to the evaluation order from Week 01:

```mermaid
graph LR
    A[FROM] --> B["WHERE<br/>(rows)"] --> C[GROUP BY] --> D["HAVING<br/>(groups)"] --> E[SELECT] --> F[ORDER BY] --> G[LIMIT]
```

- An aggregate cannot appear in `WHERE`, because aggregation has not happened yet at that stage.
  `WHERE COUNT(*) > 2` is an error.
- A condition that does not involve an aggregate *can* be written in `HAVING`, but it should go in
  `WHERE`. Filtering early means fewer rows to group. Most optimizers move such conditions automatically,
  but writing them in the right place documents intent and does not rely on the optimizer.

---

# Part 2 - Joins

## 5. In plain English: why data is split across tables

Why not keep everything in one big table, with the customer's name and city repeated on every order?

Because then a customer who moves city has to be updated on every one of their orders, and if one update
is missed the data contradicts itself. Relational design stores each fact **once** (the customer's city
lives only in `customers`) and connects tables through keys (`orders.customer_id`). This is
**normalisation**, the subject of Week 05.

The price of storing each fact once is that answering questions requires putting the pieces back together.
That is what a **join** does.

## 6. What a join actually is

The formal definition is simple and worth remembering:

> A join takes **every combination** of rows from two tables (the Cartesian product), then keeps only the
> combinations that satisfy the join condition.

```sql
SELECT c.first_name, o.order_id
FROM   customers c
JOIN   orders    o ON o.customer_id = c.customer_id;
```

Conceptually: 20 customers × 30 orders = 600 combinations, of which the 30 where the customer ids match are
kept. The database never actually builds all 600 (see section 12), but this mental model explains every
join behaviour, including the fan-out trap in section 10.

### Why Venn diagrams mislead

Joins are often drawn as overlapping circles. That picture works for `UNION`/`INTERSECT`/`EXCEPT` (Week 03),
which operate on sets of identical rows. It is misleading for joins, because a join does not take "the
overlap" of two sets. It **matches** rows and can produce *more* rows than either table had. Think in terms
of matching rows, not overlapping circles. See the "Say NO to Venn diagrams" article in
[02-resources.md](02-resources.md).

## 7. INNER JOIN

Keeps only the pairs of rows that match. Rows without a partner disappear from **both** sides.

```sql
SELECT o.order_id, c.first_name, o.status
FROM   orders    o
INNER  JOIN customers c ON c.customer_id = o.customer_id;   -- INNER is optional: JOIN means INNER JOIN
```

Style points that matter in real codebases:

- **Always use table aliases** and prefix every column (`o.status`, not `status`) once more than one table
  is involved. It makes the query readable, and it stops the query from breaking when someone adds a
  column with the same name to the other table.
- **`USING (customer_id)`** is shorthand for `ON a.customer_id = b.customer_id` when the column names match.
  It is concise, but it hides which table a column comes from. Many teams standardise on `ON`.
- **Never use `NATURAL JOIN`** in production code. It joins on *every* column with a matching name, so
  adding a `created_at` column to both tables silently changes the join.
- **The old comma syntax**, `FROM a, b WHERE a.id = b.a_id`, is an inner join written in pre-1992 style.
  Forget the `WHERE` and you get a Cartesian product. Use explicit `JOIN ... ON`.

## 8. Outer joins: keeping rows without a partner

```mermaid
graph TB
    subgraph inner [INNER JOIN]
        i1["Only matched pairs"]
    end
    subgraph left [LEFT JOIN]
        l1["All rows from the LEFT table"]
        l2["Matched right-side columns, or NULLs"]
    end
    subgraph full [FULL OUTER JOIN]
        f1["All rows from BOTH tables"]
        f2["NULLs on whichever side has no match"]
    end
```

| Join | Keeps |
| --- | --- |
| `INNER JOIN` | Only matching pairs |
| `LEFT [OUTER] JOIN` | Every row of the left table; right-side columns are NULL where there is no match |
| `RIGHT [OUTER] JOIN` | Mirror image of `LEFT`. Rarely used; rewrite as a `LEFT` join with the tables swapped |
| `FULL [OUTER] JOIN` | Every row from both tables, matched where possible (not supported in MySQL) |
| `CROSS JOIN` | Every combination, with no condition |

### Counting with LEFT JOIN: `COUNT(*)` vs `COUNT(column)`

```sql
SELECT c.customer_id, COUNT(o.order_id) AS orders
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
GROUP  BY c.customer_id;
```

A customer with no orders still produces **one** row, with NULLs in all the `orders` columns. `COUNT(*)`
counts that row and reports 1. `COUNT(o.order_id)` skips the NULL and correctly reports 0. Always count a
column from the *optional* side of the join, preferably its primary key.

### The anti-join: "rows with no match"

```sql
-- Customers who have never ordered
SELECT c.*
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
WHERE  o.order_id IS NULL;
```

Keep everything from the left, then keep only the rows where the right side found nothing. Test a column
that cannot be NULL in a real match: the primary key or the join column. Week 03 shows the equivalent
`NOT EXISTS` form, which is often clearer and is the safe alternative to `NOT IN`.

### The most common LEFT JOIN bug: filtering in WHERE instead of ON

Requirement: "every customer, with their delivered orders if they have any."

```sql
-- WRONG: returns 19 rows; customers without a delivered order vanish
SELECT c.first_name, o.order_id
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
WHERE  o.status = 'delivered';

-- RIGHT: returns 26 rows; the condition decides which orders MATCH, not which customers survive
SELECT c.first_name, o.order_id
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.customer_id
                    AND o.status = 'delivered';
```

Why: the `LEFT JOIN` correctly produces NULL-extended rows for customers without a delivered order. Then
`WHERE o.status = 'delivered'` runs, and `NULL = 'delivered'` is UNKNOWN, so those rows are removed. The
outer join has silently become an inner join.

**The rule**: conditions on the *optional* (right-hand) table of a `LEFT JOIN` go in `ON`. Conditions on
the *preserved* (left-hand) table go in `WHERE`. For `INNER JOIN`, `ON` and `WHERE` are equivalent, so put
join conditions in `ON` and filters in `WHERE` for readability.

## 9. Self joins, cross joins and non-equi joins

### Self join: a table joined to itself

`employees.manager_id` points at another row of `employees`. To see each employee next to their manager,
join the table to itself under two aliases:

```sql
SELECT e.first_name AS employee,
       m.first_name AS manager
FROM   employees e
LEFT   JOIN employees m ON m.employee_id = e.manager_id;   -- LEFT: the CEO has no manager
```

Think of it as two copies of the table, one playing the role of "employee" and one the role of "manager."
The aliases are mandatory, not style. A self join answers questions one level deep ("who is my manager?").
Going arbitrarily deep ("everyone in Priya's reporting chain") needs a **recursive CTE**, which is Week 03.

### Cross join: every combination

```sql
SELECT m.method, y.year
FROM   (VALUES ('card'), ('upi')) AS m (method)
CROSS  JOIN (VALUES (2023), (2024)) AS y (year);   -- 2 x 2 = 4 rows
```

Cross joins are rarely what you want on two real tables (1 million × 1 million = 1 trillion rows), but they
are exactly right for **building a complete grid**: every product × every month, every store × every day.
You then `LEFT JOIN` the actual data onto the grid so that missing combinations appear as zero instead of
disappearing. Most "the chart has gaps" bugs are fixed this way.

### Non-equi join: matching on a range

Join conditions do not have to be equality:

```sql
SELECT p.name, b.band
FROM   products p
JOIN   price_bands b ON p.unit_price BETWEEN b.min_price AND b.max_price;
```

Other real uses: matching an event to the price or tax rate valid on that date
(`e.event_date >= r.valid_from AND e.event_date < r.valid_to`), and finding overlapping bookings. Be
careful that the ranges do not overlap, or a row will match twice.

## 10. Join cardinality and the fan-out trap

This section matters more than any other this week. **It is the source of a huge share of wrong numbers
in real dashboards.**

### Relationship cardinality

| Relationship | Example | Join effect on row count |
| --- | --- | --- |
| One-to-one | employee ↔ employee_details | Stays the same |
| One-to-many | customer → orders | Each customer row repeats once per order |
| Many-to-many | orders ↔ products (via `order_items`) | Resolved through a junction table |

Joining from the "one" side to the "many" side **repeats** the "one" side's columns. That is expected and
fine, as long as you remember it when you aggregate.

### The trap: joining two independent "many" children

An order has many items **and** many payments. They are independent of each other. Join both at once:

```sql
SELECT o.order_id,
       SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS items_total,
       SUM(p.amount)                                        AS paid_total
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
LEFT   JOIN payments p ON p.order_id = o.order_id
GROUP  BY o.order_id;
```

Order 3 has 3 items and 2 payments. The join produces every item paired with every payment: **3 × 2 = 6
rows**. Each item is counted twice (once per payment) and each payment three times (once per item):

| What | True value | Reported | Multiplier |
| --- | ---: | ---: | --- |
| Items total | 2013.00 | 4026.00 | × number of payments (2) |
| Paid total | 2013.00 | 6039.00 | × number of items (3) |

No error, plausible-looking numbers, and the total revenue figure on the dashboard is inflated by an
amount that depends on how many orders happen to have split payments. That is why this bug survives in
production for months.

```mermaid
graph LR
    O["order 3<br/>(1 row)"] --> I["x 3 items<br/>= 3 rows"]
    I --> P["x 2 payments<br/>= 6 rows"]
    P --> S["SUM counts each item twice<br/>and each payment three times"]
```

### The fix: aggregate each child to the parent's grain first

**Grain** means "what one row represents." Bring every child table to the grain of the parent (one row
per order) *before* joining:

```sql
SELECT o.order_id,
       i.items_total,
       COALESCE(pay.paid_total, 0) AS paid_total
FROM   orders o
JOIN  (SELECT order_id, SUM(quantity * unit_price * (1 - discount)) AS items_total
       FROM   order_items
       GROUP  BY order_id) AS i   ON i.order_id = o.order_id
LEFT  JOIN
      (SELECT order_id, SUM(amount) AS paid_total
       FROM   payments
       GROUP  BY order_id) AS pay ON pay.order_id = o.order_id;
```

The queries in parentheses are **derived tables** (subqueries in `FROM`). Each returns exactly one row per
order, so joining them to `orders` cannot multiply anything. Week 03 shows the same pattern written more
readably with CTEs (`WITH ... AS`).

**Why `SUM(DISTINCT ...)` is not a fix.** `COUNT(DISTINCT payment_id)` does repair counts, because ids
are unique. But `SUM(DISTINCT amount)` adds up distinct *amounts*, not distinct payments: two genuine
payments of 500.00 each would be counted once. It hides the symptom and introduces a new bug.

**The senior habit**: before writing any aggregate over a join, state the grain out loud. "After these
joins, one row is one order line." If you cannot say it in one sentence, you are about to fan out.

## 11. Putting it together: a reporting query, step by step

"Revenue per sales rep in 2024, including reps with no sales":

1. **Start from the entity that must appear in every row**: employees in Sales. That is the left table.
2. **Join the optional facts with `LEFT JOIN`**, putting conditions on them (`status`, date range) in
   `ON`, so reps without matching orders survive.
3. **Check the grain**: employees → orders → order_items gives one row per order line. `SUM` of line
   revenue is safe; counting orders needs `COUNT(DISTINCT o.order_id)`.
4. **Aggregate**, wrapping sums in `COALESCE(..., 0)` for reps with no rows.
5. **Verify against an independent number**: total revenue across all reps (plus online orders) should
   equal the company total.

This is Exercise 6.1.

## 12. Technically speaking: how the database executes joins and GROUP BY

The planner chooses among three join algorithms based on table sizes, available indexes and statistics.

| Algorithm | How it works | Good when | Cost |
| --- | --- | --- | --- |
| **Nested loop** | For each row of the outer input, look up matches in the inner input (ideally via an index) | The outer side is small and the inner side has an index on the join column | Outer rows × cost of one lookup |
| **Hash join** | Build a hash table on the smaller input, then stream the larger one and probe it | Large inputs, equality joins, no useful index | Roughly linear in both inputs; needs memory for the hash table (`work_mem` in PostgreSQL) |
| **Merge join** | Sort both inputs on the join key, then walk them together | Both inputs already sorted (for example via indexes), or very large inputs | Cost of sorting, if not already sorted |

Try it:

```sql
EXPLAIN
SELECT c.first_name, o.order_id
FROM   customers c
JOIN   orders o ON o.customer_id = c.customer_id;
```

On ShopSphere you will see a **Hash Join**: build a hash table on one side, scan the other. With tiny
tables PostgreSQL often prefers sequential scans over indexes, because reading one or two pages directly is
cheaper than going through an index. Week 06 explains how to read these plans and the row estimates in them.

`GROUP BY` has two main strategies, visible in `EXPLAIN` as:

- **HashAggregate**: build a hash table keyed by the group columns. Fast, but needs memory proportional
  to the number of groups.
- **GroupAggregate**: sort by the group columns, then aggregate consecutive rows. Used when input is
  already sorted or there are too many groups to hash in memory.

Senior takeaways:

- **Index your foreign keys.** PostgreSQL does not do it automatically, and an unindexed foreign key makes
  nested-loop joins and `ON DELETE` checks scan the whole child table. (The ShopSphere schema creates
  them; look at the end of `01-schema.sql`.)
- **Join order in your SQL does not dictate execution order** for inner joins. The planner reorders them.
  Outer joins constrain reordering, which is one reason to avoid unnecessary `LEFT JOIN`s.
- **A fan-out is a performance problem as well as a correctness problem.** Six rows instead of one per
  order is harmless here; at millions of rows it multiplies memory, sort and network cost.

## 13. Common pitfalls

**"`must appear in the GROUP BY clause`."** You selected a column that is neither grouped nor aggregated.
Either group by it or aggregate it (and decide which value you actually want).

**"`aggregate functions are not allowed in WHERE`."** Move the condition to `HAVING`.

**"My count is 1 for customers with no orders."** `COUNT(*)` with a `LEFT JOIN`. Count a column from the
optional side.

**"My LEFT JOIN behaves like an INNER JOIN."** A `WHERE` condition on the right-hand table. Move it into
`ON`.

**"Revenue is higher than finance's number."** Fan-out. Find the grain, pre-aggregate the children.

**"Revenue is lower than finance's number."** An `INNER JOIN` dropped rows: online orders with a NULL rep,
products with no category. Count rows before and after each join.

**"The monthly chart has gaps."** `GROUP BY` cannot produce rows for months with no data. Build a calendar
and `LEFT JOIN` onto it.

**"Ambiguous column reference."** Two joined tables have a column with that name. Prefix with the alias.

## 14. Self-check questions

Answers are in [04-conceptual-practice.md](04-conceptual-practice.md).

1. What is the difference between `COUNT(*)`, `COUNT(col)` and `COUNT(DISTINCT col)`?
2. What does `SUM` return over zero rows, and what does `COUNT` return?
3. Why must every non-aggregated `SELECT` column appear in `GROUP BY`?
4. What is the difference between `WHERE` and `HAVING`, in terms of evaluation order?
5. Define a join in terms of the Cartesian product.
6. Why does a condition on the right table in `WHERE` turn a `LEFT JOIN` into an `INNER JOIN`?
7. How do you find rows in table A with no match in table B?
8. What is the fan-out trap, and what is the correct fix?
9. When is a `CROSS JOIN` the right tool?
10. Name the three join algorithms and when each is chosen.

## 15. Where this goes next

The fan-out fix needed a query inside a query. Week 03 is about exactly that: **subqueries**, **CTEs**
(including recursive ones for hierarchies such as the management chain), `EXISTS` vs `IN` (and the
`NOT IN` NULL trap), and set operations (`UNION`, `INTERSECT`, `EXCEPT`).

---

Study material: [02-resources.md](02-resources.md) | Syntax: [03-cheatsheet.md](03-cheatsheet.md) |
Conceptual practice: [04-conceptual-practice.md](04-conceptual-practice.md) |
Hands-on: [exercises/](exercises/) | Interview prep: [interview-questions.md](interview-questions.md)

# Week 04 Concepts - Window Functions and Analytics

`GROUP BY` answers "what is the total per group?" but throws away the individual rows. Many real
questions need both: "each employee **and** their department's average", "each order **and** the running
total so far", "each month **and** the previous month". **Window functions** compute across a set of
related rows while keeping every row. They are the single most valuable SQL feature for analytics, and a
staple of SQL interviews.

---

# Part 1 - The idea

## 1. In plain English: looking through a window

Imagine the employee list printed on paper, sorted by department. For each line, you place a cardboard
frame over the page that shows only that employee's department. You read the average salary through the
frame and write it next to the employee. Then you move to the next line and do it again.

That frame is the **window**. The function (`AVG`) is computed over what the window shows, and the result
is written on **every** row. Nothing is collapsed.

```mermaid
graph TD
    subgraph agg ["GROUP BY: rows collapse"]
      A1["Engineering, avg 110000"]
      A2["Sales, avg 77600"]
    end
    subgraph win ["Window function: rows stay"]
      B1["Priya, Engineering, 180000, avg 110000"]
      B2["Rohan, Engineering, 120000, avg 110000"]
      B3["Karan, Sales, 150000, avg 77600"]
      B4["Meera, Sales, 70000, avg 77600"]
    end
    agg ~~~ win
```

## 2. The syntax

```sql
function_name(args) OVER (
    PARTITION BY ...     -- which rows belong together (optional)
    ORDER BY ...         -- order inside each partition (optional)
    frame clause         -- which rows of the partition to use for this row (optional)
)
```

| Part | Question it answers | If omitted |
| --- | --- | --- |
| `PARTITION BY` | Which rows are "related" to this one? | The whole result is one partition |
| `ORDER BY` | In what order are they considered? | No order; aggregates see the whole partition |
| Frame | Which of the ordered rows are visible from this row? | Depends on `ORDER BY` (section 9) |

Examples:

```sql
AVG(salary)  OVER ()                                   -- company average on every row
AVG(salary)  OVER (PARTITION BY department_id)         -- department average on every row
SUM(amount)  OVER (ORDER BY paid_at)                   -- running total
ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date DESC)   -- 1 = latest per customer
```

## 3. Where window functions run

```mermaid
graph LR
    F["FROM / JOIN"] --> W["WHERE"] --> G["GROUP BY"] --> H["HAVING"] --> WF["WINDOW<br/>functions"] --> S["SELECT list"] --> D["DISTINCT"] --> O["ORDER BY"] --> L["LIMIT"]
```

Consequences:

1. Window functions see only rows that **survived `WHERE` and `GROUP BY`**. `SUM(salary) OVER ()` after
   `WHERE department_id = 2` is Engineering's payroll, not the company's.
2. They **cannot appear in `WHERE`, `GROUP BY` or `HAVING`**, which run earlier. To filter on a window
   result, compute it in a CTE or subquery and filter outside:

   ```sql
   WITH ranked AS (SELECT *, ROW_NUMBER() OVER (...) AS rn FROM t)
   SELECT * FROM ranked WHERE rn = 1;
   ```

3. They **can** be applied to aggregated rows: `RANK() OVER (ORDER BY SUM(revenue) DESC)` in a grouped
   query ranks the groups.
4. They can appear in `ORDER BY`, because it runs later.

---

# Part 2 - The function families

## 4. Aggregate window functions

Every ordinary aggregate (`SUM`, `AVG`, `COUNT`, `MIN`, `MAX`, and others) becomes a window function when
followed by `OVER`:

```sql
SELECT first_name, department_id, salary,
       ROUND(AVG(salary) OVER (PARTITION BY department_id), 2)                AS dept_avg,
       ROUND(100 * salary / SUM(salary) OVER (PARTITION BY department_id), 1) AS pct_of_dept,
       COUNT(*) OVER (PARTITION BY department_id)                             AS dept_size
FROM   employees;
```

Typical uses: comparison with the group (difference from average), share of group (percent of total),
group size next to each row.

## 5. Ranking functions

| Function | Ties | Gaps after ties | Example on 250, 180, 180, 150 |
| --- | --- | --- | --- |
| `ROW_NUMBER()` | Different numbers (arbitrary unless you break the tie) | n/a | 1, 2, 3, 4 |
| `RANK()` | Same number | Yes | 1, 2, 2, 4 |
| `DENSE_RANK()` | Same number | No | 1, 2, 2, 3 |
| `NTILE(n)` | Ignores ties; splits rows into n near-equal buckets | n/a | `NTILE(2)`: 1, 1, 2, 2 |
| `PERCENT_RANK()` | `(rank - 1) / (rows - 1)`, from 0 to 1 | | 0, 0.33, 0.33, 1 |
| `CUME_DIST()` | Fraction of rows at or before this one, including peers | | 0.25, 0.75, 0.75, 1 |

Which one to use:

- "Exactly one row per group" (deduplication, latest record): `ROW_NUMBER` with a **unique tie-breaker**.
- "Everyone tied for first": `RANK` or `DENSE_RANK`, filtered to 1.
- "Nth highest **value**": `DENSE_RANK`.
- "Top 10%" or "quartiles": `NTILE` or `PERCENT_RANK`, knowing that `NTILE` splits ties.

## 6. Offset functions: `LAG` and `LEAD`

```sql
LAG(expr  [, offset [, default]]) OVER (PARTITION BY ... ORDER BY ...)   -- value from an earlier row
LEAD(expr [, offset [, default]]) OVER (PARTITION BY ... ORDER BY ...)   -- value from a later row
```

```sql
SELECT order_id, customer_id, order_date::date,
       order_date::date - LAG(order_date::date) OVER (PARTITION BY customer_id ORDER BY order_date)
           AS days_since_previous
FROM   orders;
```

Uses: time between events, period-over-period change, "next status", detecting changes (`status <>
LAG(status)`). Without a previous row, `LAG` returns NULL (or the default you supply).

**The missing-period trap**: `LAG` looks at the previous **row**, not the previous month. If a month has
no row, "previous row" is two months back. Build a complete calendar first.

## 7. Value functions: `FIRST_VALUE`, `LAST_VALUE`, `NTH_VALUE`

These return a value from a position **within the frame**. `FIRST_VALUE` usually behaves as expected;
`LAST_VALUE` usually does not, because of the default frame (section 9). Always give `LAST_VALUE` and
`NTH_VALUE` an explicit frame:

```sql
LAST_VALUE(order_id) OVER (PARTITION BY customer_id ORDER BY order_date
                           ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
```

---

# Part 3 - Frames

## 8. In plain English: how far back and forward to look

`PARTITION BY` decides which rows are related; the **frame** decides which of those related rows the
function can see from the current row. "From the first order up to this one" gives a running total.
"This month and the two before" gives a 3-month moving average.

```sql
{ ROWS | RANGE | GROUPS } BETWEEN frame_start AND frame_end
-- frame_start / frame_end:
--   UNBOUNDED PRECEDING | n PRECEDING | CURRENT ROW | n FOLLOWING | UNBOUNDED FOLLOWING
```

## 9. The default frame (memorise this)

| Window has `ORDER BY`? | Default frame |
| --- | --- |
| No | The whole partition |
| Yes | `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` |

So **adding `ORDER BY` changes what an aggregate computes**: `SUM(x) OVER (PARTITION BY g)` is a group
total, `SUM(x) OVER (PARTITION BY g ORDER BY t)` is a running total. And `LAST_VALUE` with an
`ORDER BY` returns the current row (or its last peer), because the frame ends there.

## 10. `ROWS`, `RANGE` and `GROUPS`

The modes differ in what "1 PRECEDING" and "CURRENT ROW" mean when the `ORDER BY` value has duplicates
(**peers**):

| Mode | Unit | `CURRENT ROW` means | Example use |
| --- | --- | --- | --- |
| `ROWS` | Physical rows | Exactly this row | Running totals, "last 3 rows" |
| `RANGE` | Values of the `ORDER BY` column | This row **and all its peers** | "Last 7 days" with `RANGE INTERVAL '7 days' PRECEDING` |
| `GROUPS` | Groups of peers | This row's peer group | "This salary level and the previous one" |

ShopSphere example: Divya and Rahul both earn 48,000. With `SUM(salary) OVER (ORDER BY salary)` (default
`RANGE`), both rows show 96,000, because each sees its peer. With `ROWS BETWEEN UNBOUNDED PRECEDING AND
CURRENT ROW` and a tie-breaker, Divya shows 48,000 and Rahul 96,000.

**Senior habit**: for running totals, write `ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` and a
unique `ORDER BY`. The result no longer depends on whether the data has ties.

## 11. Moving averages

```sql
AVG(revenue) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)    -- 3 rows
AVG(revenue) OVER (ORDER BY month RANGE BETWEEN INTERVAL '2 months' PRECEDING AND CURRENT ROW)  -- 3 months by value
```

The `ROWS` version is correct only if every month has exactly one row. The `RANGE` version (PostgreSQL
11+) is defined by dates, so missing months do not stretch the window, but missing months then simply
contribute nothing rather than zero.

---

# Part 4 - Classic patterns

## 12. Top N per group

```sql
WITH ranked AS (
    SELECT p.*, ROW_NUMBER() OVER (PARTITION BY category_id ORDER BY unit_price DESC, product_id) AS rn
    FROM   products p
)
SELECT * FROM ranked WHERE rn <= 3;
```

Swap `ROW_NUMBER` for `RANK` to include ties at the boundary, or `DENSE_RANK` for "top 3 distinct values".

## 13. Deduplication

```sql
WITH ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY email ORDER BY updated_at DESC, id DESC) AS rn
    FROM   staging_customers
)
SELECT * FROM ranked WHERE rn = 1;          -- or DELETE ... WHERE id IN (... rn > 1)
```

(`staging_customers` is illustrative.) Partition by the key that should be unique, order by "which copy
wins".

## 14. Gaps and islands

Group consecutive rows that share a property into "islands":

```sql
WITH numbered AS (
    SELECT order_id, status,
           ROW_NUMBER() OVER (ORDER BY order_id)
         - ROW_NUMBER() OVER (PARTITION BY status ORDER BY order_id) AS island
    FROM   orders
)
SELECT status, MIN(order_id), MAX(order_id), COUNT(*)
FROM   numbered
GROUP  BY status, island
ORDER  BY MIN(order_id);
```

Within an island both row numbers increase together, so their difference is constant. The same trick
finds consecutive-day streaks (subtract `ROW_NUMBER()` days from the date: consecutive dates map to the
same anchor date).

## 15. Sessionisation

Split events into sessions where a gap longer than some threshold starts a new session. The pattern is
"flag the starts, then running-sum the flags":

```sql
WITH flagged AS (
    SELECT customer_id, order_id, order_date,
           CASE WHEN order_date - LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date)
                     <= INTERVAL '180 days'
                THEN 0 ELSE 1 END AS is_new_session
    FROM   orders
)
SELECT *, SUM(is_new_session) OVER (PARTITION BY customer_id ORDER BY order_date
                                    ROWS UNBOUNDED PRECEDING) AS session_no
FROM   flagged;
```

For web analytics the threshold is typically 30 minutes of inactivity; here, 180 days between orders
illustrates the same idea on the course data. The first row has a NULL `LAG`, the comparison is
UNKNOWN, `CASE` falls to `ELSE`, and it correctly starts session 1.

---

# Part 5 - Reshaping: pivots and subtotals

## 16. Pivot with conditional aggregation

```sql
SELECT category,
       SUM(revenue) FILTER (WHERE year = 2023) AS revenue_2023,
       SUM(revenue) FILTER (WHERE year = 2024) AS revenue_2024
FROM   ...
GROUP  BY category;
```

Portable form: `SUM(CASE WHEN year = 2023 THEN revenue END)`. The output columns are fixed in the query.
PostgreSQL's `crosstab()` (extension `tablefunc`) and SQL Server's `PIVOT` are alternatives, but neither
creates columns dynamically without dynamic SQL.

## 17. `GROUPING SETS`, `ROLLUP` and `CUBE`

| You write | Equivalent grouping sets | Produces |
| --- | --- | --- |
| `GROUP BY ROLLUP (year, month)` | `(year, month), (year), ()` | Detail, subtotal per year, grand total |
| `GROUP BY CUBE (country, status)` | `(country, status), (country), (status), ()` | Every combination |
| `GROUP BY GROUPING SETS ((country), (status), ())` | As written | Independent breakdowns stacked |

In subtotal rows, the columns not being grouped are NULL. `GROUPING(col)` returns 1 for those, which is how
you tell "all countries" apart from "country is NULL in the data":

```sql
SELECT CASE WHEN GROUPING(country) = 1 THEN 'All countries' ELSE COALESCE(country, 'Unknown') END AS country,
       COUNT(*)
FROM   customers
GROUP  BY ROLLUP (country);
```

---

# Part 6 - Technically speaking

## 18. How PostgreSQL executes window functions

```mermaid
graph LR
    A["Rows after WHERE / GROUP BY"] --> B["Sort by<br/>PARTITION BY + ORDER BY"]
    B --> C["WindowAgg<br/>walks rows in order,<br/>maintains the frame"]
    C --> D["Next WindowAgg<br/>(if another window spec)"]
    D --> E["SELECT list, ORDER BY"]
```

- Each **distinct window specification** needs its input sorted by its partition and order keys, then a
  `WindowAgg` node computes it in one pass. Windows with the same specification share one node; the
  planner also orders the nodes to reuse sorts where it can.
- An index on `(partition keys, order keys)` can deliver rows pre-sorted and remove the sort.
- Running aggregates (frame starting at `UNBOUNDED PRECEDING`) are computed incrementally. Sliding
  frames (`n PRECEDING`) are recomputed for each row unless the aggregate supports an "inverse" step;
  `SUM`, `COUNT` and `AVG` do, `MIN` and `MAX` do not.
- Large sorts spill to disk when they exceed `work_mem`; look for `Sort Method: external merge` in
  `EXPLAIN ANALYZE`.

## 19. Window functions versus the alternatives

| Problem | Week 03 approach | Window approach | Usual winner |
| --- | --- | --- | --- |
| Value vs group average | Correlated subquery or join to aggregate | `AVG() OVER (PARTITION BY)` | Window: one pass |
| Previous row | Self join on "max earlier date" | `LAG()` | Window, by far |
| Top N per group | `LATERAL ... LIMIT` | `ROW_NUMBER()` + filter | `LATERAL` with a supporting index when N is small and groups are large; window otherwise |
| Running total | Correlated `SUM` over earlier rows (quadratic) | `SUM() OVER (ORDER BY)` | Window, by far |

---

# Part 7 - Senior perspective

## 20. Precompute or compute on read?

Window functions over the full order history are cheap for thousands of rows and expensive for billions.
For dashboards that run the same analysis constantly:

- **Materialised views** (`CREATE MATERIALIZED VIEW ... ; REFRESH MATERIALIZED VIEW CONCURRENTLY ...`)
  store the result and refresh on a schedule.
- **Incremental summary tables** (daily revenue, customer RFM snapshots) are updated with only the new
  data each night.
- **A warehouse** (columnar storage, built for scans and sorts) is the right home for heavy analytics, so
  they do not compete with the transactional workload.

Decide based on freshness requirements, data size and how often the query runs.

## 21. Determinism

A window query that uses `ROW_NUMBER`, `NTILE`, `FIRST_VALUE` or `LAG` over a non-unique order is
**non-deterministic**: the same query on the same data can return different results after a vacuum, a
plan change or a parallel scan. That produces flaky tests and reports that "change by themselves".
Always end window `ORDER BY` clauses with a unique key when the function is sensitive to ties.

## 22. Common pitfalls

**"`window functions are not allowed in WHERE`."** Compute in a CTE, filter outside.

**"`LAST_VALUE` returns the current row."** The default frame ends at the current row. Add `ROWS BETWEEN
UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`.

**"My running total jumps on some rows."** Ties in the `ORDER BY` with the default `RANGE` frame. Use
`ROWS` and a tie-breaker.

**"Month-over-month change looks wrong in some months."** Missing months. Build a calendar first.

**"The result changes between runs."** `ROW_NUMBER` or `NTILE` without a unique tie-breaker.

**"My percent-of-total does not add up to 100."** `OVER ()` was computed after a `WHERE` that removed
rows, or the percentages were rounded before summing.

**"`function round(double precision, integer) does not exist`."** `PERCENTILE_CONT` returns `double
precision`; cast to `numeric` before rounding.

## 23. Self-check questions

Answers are in [04-conceptual-practice.md](04-conceptual-practice.md).

1. How does a window function differ from an aggregate with `GROUP BY`?
2. What do `PARTITION BY`, `ORDER BY` and the frame clause each control?
3. Why can a window function not be used in `WHERE`, and what do you do instead?
4. What are `ROW_NUMBER`, `RANK` and `DENSE_RANK` for the salaries 100, 90, 90, 80?
5. What is the default frame when the window has an `ORDER BY`, and when it does not?
6. Why does `LAST_VALUE` often return the current row?
7. What is the difference between `ROWS` and `RANGE`?
8. How do you find gaps and islands with row numbers?
9. What does `ROLLUP (a, b)` produce, and what is `GROUPING()` for?
10. Why should window `ORDER BY` clauses end with a unique column?

## 24. Where this goes next

Weeks 01 to 04 covered **querying**. Week 05 turns to **designing** the data you query: normalisation,
keys and constraints, and the trade-offs behind the ShopSphere schema you have been using.

---

Study material: [02-resources.md](02-resources.md) | Syntax: [03-cheatsheet.md](03-cheatsheet.md) |
Conceptual practice: [04-conceptual-practice.md](04-conceptual-practice.md) |
Hands-on: [exercises/](exercises/) | Interview prep: [interview-questions.md](interview-questions.md)

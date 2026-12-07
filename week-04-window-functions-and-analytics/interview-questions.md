# Week 04 Interview Questions - Window Functions and Analytics

Three levels: **Level 1** junior and mid-level, **Level 2** senior, **Level 3** staff and architect.
Answer out loud first, then read.

Window functions are the most common "advanced SQL" topic in interviews for data, analytics and backend
roles. "Top N per group", "Nth highest salary", "running total" and "remove duplicates" appear so often
that you should be able to write them without thinking.

---

## Level 1 - Junior and mid-level

### Q1. What is the difference between `ROW_NUMBER`, `RANK` and `DENSE_RANK`?

**Short answer**: All three number rows in a given order. On ties, `ROW_NUMBER` still gives distinct
numbers, `RANK` gives the same number and skips the following ones (1, 2, 2, 4), and `DENSE_RANK` gives
the same number without skipping (1, 2, 2, 3).

**Deeper explanation**: Tie each to a use: `ROW_NUMBER` for exactly one row per group (deduplication,
latest record), `RANK` for "everyone tied for first", `DENSE_RANK` for "Nth highest value". Then add the
point most candidates miss: `ROW_NUMBER` on ties is **non-deterministic** unless the `ORDER BY` ends with
a unique column.

---

### Q2. Find the second-highest salary in each department.

**Short answer**:

```sql
WITH ranked AS (
    SELECT department_id, salary,
           DENSE_RANK() OVER (PARTITION BY department_id ORDER BY salary DESC) AS dr
    FROM   employees
)
SELECT DISTINCT department_id, salary FROM ranked WHERE dr = 2;
```

**Deeper explanation**: Explain each choice: `DENSE_RANK` so a tie for first does not make "second"
disappear (with `RANK`, two people at the top salary leave no rank 2); `DISTINCT` because several
employees can share the second salary; departments with one distinct salary return nothing. Ask whether
they should appear with NULL; if so, `LEFT JOIN` from `departments`.

**Follow-ups**: "Without window functions?" (A correlated subquery: `WHERE 1 = (SELECT COUNT(DISTINCT
e2.salary) FROM employees e2 WHERE e2.department_id = e.department_id AND e2.salary > e.salary)`.)

---

### Q3. Write a running total of revenue by day.

**Short answer**:

```sql
SELECT day, revenue,
       SUM(revenue) OVER (ORDER BY day ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_total
FROM   daily_revenue;
```

**Deeper explanation**: Mention that `SUM(revenue) OVER (ORDER BY day)` also works, because adding
`ORDER BY` changes the default frame, but the default is `RANGE`, which treats rows with the same `day`
as one step. Writing `ROWS` explicitly makes the behaviour independent of duplicates. If days with no
revenue must appear, build a calendar first. For "per customer", add `PARTITION BY customer_id`.

---

### Q4. Remove duplicate rows from a table, keeping one copy.

**Short answer**:

```sql
DELETE FROM customers_staging
WHERE  id IN (SELECT id
              FROM  (SELECT id, ROW_NUMBER() OVER (PARTITION BY email ORDER BY created_at, id) AS rn
                     FROM customers_staging) t
              WHERE  rn > 1);
```

**Deeper explanation**: Define "duplicate" first (which columns form the natural key?) and "which copy to
keep" (oldest, newest, most complete). Run the inner `SELECT` first to see what would be deleted; do the
delete in a transaction; then add a unique constraint so duplicates cannot return. On a very large table,
delete in batches to limit lock time and WAL volume, or rebuild the table with `CREATE TABLE AS SELECT
... WHERE rn = 1`.

---

### Q5. Why does `LAST_VALUE` seem to return the current row?

**Short answer**: Because of the default frame. With an `ORDER BY`, the frame is "from the start of the
partition to the current row", so the last row of the frame is the current row. Specify `ROWS BETWEEN
UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`.

**Deeper explanation**: Generalise: the frame affects aggregate and value functions but not ranking or
`LAG`/`LEAD`. Mention the alternative `FIRST_VALUE(x) OVER (... ORDER BY t DESC)`.

---

## Level 2 - Senior

### Q6. Find each user's longest streak of consecutive login days.

**Short answer**: Gaps and islands:

```sql
WITH days AS (SELECT DISTINCT user_id, login_at::date AS day FROM logins),
islands AS (
    SELECT user_id, day,
           day - (ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY day))::int AS anchor
    FROM   days
)
SELECT user_id, MAX(streak) AS longest_streak
FROM  (SELECT user_id, anchor, COUNT(*) AS streak FROM islands GROUP BY user_id, anchor) s
GROUP  BY user_id;
```

**Deeper explanation**: Explain the trick: for consecutive days, the date and the row number increase
together, so date minus row number is constant within a streak. `DISTINCT` first, because two logins on
the same day would break the arithmetic. Discuss time zones: "a day" depends on the user's zone, so
convert before casting to `date`.

---

### Q7. Split a clickstream into sessions, where 30 minutes of inactivity starts a new session.

**Short answer**:

```sql
WITH flagged AS (
    SELECT user_id, event_at,
           CASE WHEN event_at - LAG(event_at) OVER (PARTITION BY user_id ORDER BY event_at)
                     <= INTERVAL '30 minutes' THEN 0 ELSE 1 END AS new_session
    FROM   events
)
SELECT user_id, event_at,
       SUM(new_session) OVER (PARTITION BY user_id ORDER BY event_at ROWS UNBOUNDED PRECEDING) AS session_no
FROM   flagged;
```

**Deeper explanation**: "Flag the boundaries, then running-sum the flags" is a general pattern for any
rule that decides where a new group starts. The first event has a NULL `LAG`, which falls to `ELSE` and
correctly starts session 1. Follow up with session-level metrics (`GROUP BY user_id, session_no`:
start, end, duration, event count), and note that at scale this belongs in an incremental pipeline,
because recomputing every user's full history each day is wasteful.

---

### Q8. A query with several window functions is slow on a 200-million-row table. How do you approach it?

**Short answer**: Read the plan, count the sorts, and reduce the data each window has to process.

**Deeper explanation**:

1. `EXPLAIN (ANALYZE, BUFFERS)`: each distinct window specification needs a sort and a `WindowAgg`. Look
   for multiple sorts and `external merge` (spilling to disk).
2. **Align specifications**: windows with the same `PARTITION BY` / `ORDER BY` share one sort. Rewriting
   so several functions use the same window can remove whole sort steps.
3. **Filter and aggregate first**: apply `WHERE` and pre-aggregate (to daily or per-customer grain) in a
   CTE before applying windows, so they sort millions of rows instead of hundreds of millions.
4. **Index** on `(partition keys, order keys)` so rows can be read pre-sorted, especially with a
   selective filter.
5. **Memory**: raise `work_mem` for that session or query if sorts spill, within the server's memory
   budget.
6. **Precompute** if the query runs often: a materialised view or an incrementally maintained summary
   table.

---

### Q9. Show month-over-month revenue growth as a percentage. What can go wrong?

**Short answer**:

```sql
SELECT month, revenue,
       ROUND(100.0 * (revenue - LAG(revenue) OVER w) / NULLIF(LAG(revenue) OVER w, 0), 1) AS mom_pct
FROM   monthly_revenue
WINDOW w AS (ORDER BY month);
```

**Deeper explanation**: The traps are the interview: **missing months** (`LAG` compares with the
previous row, not the previous month, so build a calendar); **division by zero** after a zero month
(`NULLIF` returns NULL instead of an error); the **first month** (NULL, correctly); **partial current
month** (comparing 7 days of December with all of November). Also mention that percentages of tiny bases
are noisy, so dashboards often show absolute change alongside.

---

## Level 3 - Staff and architect

### Q10. Product managers want real-time dashboards with rankings, running totals and cohort retention over all historical data. How do you design this?

**Short answer**: Do not compute it from scratch on the transactional database on every page view.
Separate the analytical workload, precompute at the right grain, and refresh incrementally.

**Deeper explanation**:

- **Clarify "real-time"**: most such dashboards are fine with data that is minutes or an hour old. That
  changes the design completely.
- **Separate workloads**: replicate to a read replica or a warehouse, so heavy sorts do not compete with
  checkout traffic.
- **Precompute at a stable grain**: daily revenue per product, per-customer first-order date and order
  counts, monthly cohort tables. Window functions then run over thousands of summary rows, not billions
  of events.
- **Incremental maintenance**: append new days; recompute only what changed (late-arriving data and
  refunds need a lookback window).
- **Correctness controls**: reconcile summary totals against the source daily; version the metric
  definitions so "revenue" means the same everywhere.
- **Trade-off**: precomputation adds pipeline complexity and staleness; compute-on-read is simpler and
  always fresh. Choose per metric based on data volume, query frequency and freshness needs.

---

### Q11. Your RFM scores changed for thousands of customers overnight, but none of them placed an order. Marketing is asking why. What happened, and how would you prevent the confusion?

**Short answer**: Quantile scores are relative. `NTILE` assigns buckets by position in the population, so
new customers, refunds or the passing of time (recency) shift every boundary, and a customer's score can
change although their behaviour did not.

**Deeper explanation**:

- Recency grows by one day every day for everyone, so recency buckets drift continuously.
- New or churned customers change the population, which moves the quantile cut-offs.
- Ties broken by an arbitrary key (customer id) make low-cardinality scores such as frequency jump
  around.

Prevention: snapshot scores with an as-of date so campaigns use a fixed version; use business thresholds
(agreed with marketing) for measures with few distinct values; publish the definition and the change
log; monitor the distribution of scores over time and alert on large shifts.

---

## How to practise these

1. Write Q2, Q3 and Q4 against the course database from memory, then check them in the SQL Lab.
2. For Q6 and Q7, there is no `logins` or `events` table: adapt the pattern to `orders` (for example,
   "sessions" of orders less than 180 days apart) and verify the result by hand for one customer.
3. For Q8, run `EXPLAIN` on a query with two different window specifications, then make them identical
   and compare the plans.
4. Explain Q11 to someone non-technical. If they understand why their score changed, you do too.

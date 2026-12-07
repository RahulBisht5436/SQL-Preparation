# Week 04 Conceptual Practice

Answer each question before revealing the answer. Part B questions use the ShopSphere data; predict the
result, then run the query to check.

---

## Part A - Concept checks

**A1.** How does a window function differ from an aggregate with `GROUP BY`?

<details><summary>Answer</summary>

`GROUP BY` collapses each group into one output row. A window function computes over a set of related
rows but returns a value on **every** input row, so detail and group-level values appear side by side.
</details>

**A2.** What do `PARTITION BY`, `ORDER BY` and the frame clause each control?

<details><summary>Answer</summary>

- `PARTITION BY`: which rows are related (the window is computed separately for each partition).
- `ORDER BY`: the order of rows within the partition, which ranking, offset and running functions need.
- Frame: which rows of the ordered partition the function sees from the current row (for example, "from
  the start up to here" or "the last 3 rows").
</details>

**A3.** Why can a window function not be used in `WHERE`, and what do you do instead?

<details><summary>Answer</summary>

Window functions are evaluated after `WHERE`, `GROUP BY` and `HAVING`, so their values do not exist yet
when `WHERE` runs. Compute the window function in a CTE or subquery, then filter in the outer query.
(Some warehouses offer `QUALIFY` for this; PostgreSQL does not.)
</details>

**A4.** Give `ROW_NUMBER`, `RANK` and `DENSE_RANK` for salaries 100, 90, 90, 80 (highest first).

<details><summary>Answer</summary>

| Salary | `ROW_NUMBER` | `RANK` | `DENSE_RANK` |
| ---: | ---: | ---: | ---: |
| 100 | 1 | 1 | 1 |
| 90 | 2 | 2 | 2 |
| 90 | 3 | 2 | 2 |
| 80 | 4 | 4 | 3 |

Which of the two 90s gets `ROW_NUMBER` 2 is arbitrary unless a tie-breaker is added.
</details>

**A5.** What is the default frame when the window has an `ORDER BY`, and when it does not?

<details><summary>Answer</summary>

With `ORDER BY`: `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` (from the partition start to the
current row, including its peers). Without `ORDER BY`: the whole partition. This is why adding `ORDER BY`
turns a group total into a running total.
</details>

**A6.** Why does `LAST_VALUE(x) OVER (PARTITION BY g ORDER BY t)` often return the current row's `x`?

<details><summary>Answer</summary>

The default frame ends at the current row (and its peers), so the last row of the frame is the current
row. Specify `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`, or use `FIRST_VALUE` with the
order reversed.
</details>

**A7.** What is the difference between `ROWS` and `RANGE`?

<details><summary>Answer</summary>

`ROWS` counts physical rows. `RANGE` works on the values of the `ORDER BY` column: `CURRENT ROW` includes
all peers (rows with the same value), and offsets such as `INTERVAL '7 days' PRECEDING` are value
distances. They differ only when the order column has duplicates, or when you use value offsets.
</details>

**A8.** How do you find gaps and islands with row numbers?

<details><summary>Answer</summary>

Compute `ROW_NUMBER() OVER (ORDER BY seq) - ROW_NUMBER() OVER (PARTITION BY attribute ORDER BY seq)`.
Within a run of consecutive rows with the same attribute, both numbers rise together, so the difference
is constant; it changes when the run is broken. `GROUP BY attribute, difference` then gives one row per
island.
</details>

**A9.** What does `GROUP BY ROLLUP (a, b)` produce, and what is `GROUPING()` for?

<details><summary>Answer</summary>

Groups for `(a, b)`, subtotals for `(a)` and a grand total `()`. In subtotal rows, the rolled-up columns
are NULL. `GROUPING(col)` returns 1 when `col` was aggregated away in that row, which distinguishes a
subtotal's NULL from a real NULL in the data.
</details>

**A10.** Why should window `ORDER BY` clauses end with a unique column?

<details><summary>Answer</summary>

Functions such as `ROW_NUMBER`, `NTILE`, `LAG` and `FIRST_VALUE` depend on the exact order. With ties, the
database may order tied rows differently between runs (plan changes, parallelism), so results change
without the data changing. A unique tie-breaker makes the result deterministic.
</details>

**A11.** When is a `LATERAL ... LIMIT N` join likely to beat `ROW_NUMBER()` for top N per group?

<details><summary>Answer</summary>

When N is small, groups are large, and an index on `(group key, order key)` exists. `LATERAL` then reads
only N index entries per group, while `ROW_NUMBER` must number every row of every group before filtering.
When most rows are needed anyway, or no such index exists, the window version is usually as fast or
faster, and simpler.
</details>

---

## Part B - Predict the output

**B1.** Engineering (department 2) has five employees. What does this return?

```sql
SELECT SUM(salary) OVER () FROM employees WHERE department_id = 2 LIMIT 1;
```

<details><summary>Answer</summary>

`550000.00`, Engineering's payroll. The window function runs after `WHERE`, so `OVER ()` covers only the
five rows that survived the filter, not the whole company.
</details>

**B2.** Sales (department 3) salaries are 48000, 48000, 70000, 72000 and 150000. Predict `s` and `c`
for each row.

```sql
SELECT first_name, salary,
       SUM(salary) OVER (ORDER BY salary) AS s,
       COUNT(*)    OVER (ORDER BY salary) AS c
FROM   employees WHERE department_id = 3;
```

<details><summary>Answer</summary>

| Salary | `s` | `c` |
| ---: | ---: | ---: |
| 48000 | 96000 | 2 |
| 48000 | 96000 | 2 |
| 70000 | 166000 | 3 |
| 72000 | 238000 | 4 |
| 150000 | 388000 | 5 |

The default `RANGE` frame includes peers, so both 48000 rows see both salaries. With `ROWS` and a
tie-breaker, the first row would show 48000 and 1.
</details>

**B3.** How many rows?

```sql
SELECT COUNT(*) FROM (
    SELECT RANK() OVER (PARTITION BY department_id ORDER BY salary) AS r FROM employees
) t WHERE r = 1;
```

<details><summary>Answer</summary>

`7`. One lowest-paid employee for each of the five departments with staff, plus Tanvi in the NULL
partition, plus one extra because Divya and Rahul tie for lowest in Sales and `RANK` gives both 1.
</details>

**B4.** What values does `NTILE(3)` assign to 5 ordered rows?

<details><summary>Answer</summary>

`1, 1, 2, 2, 3`. Rows are split as evenly as possible, and the earlier buckets get the extra rows (5 = 2 +
2 + 1).
</details>

**B5.** What does the first row show?

```sql
SELECT first_name, LAG(salary, 1, 0) OVER (ORDER BY hire_date)
FROM   employees ORDER BY hire_date;
```

<details><summary>Answer</summary>

`Aarav | 0`. Aarav was hired first, so there is no previous row and the third argument (the default, 0)
is returned instead of NULL. The second row shows Priya with Aarav's salary, 250000.00.
</details>

**B6.** How many rows?

```sql
SELECT DISTINCT department_id, COUNT(*) OVER (PARTITION BY department_id) FROM employees;
```

<details><summary>Answer</summary>

`6`: five departments plus the NULL department (Tanvi). `DISTINCT` runs after the window functions, so
it collapses the 16 rows, which by then are identical within each department. `GROUP BY department_id`
with `COUNT(*)` is the more natural way to write this.
</details>

**B7.** What is the value for employee 1 (salary 250000, followed by employee 2 at 180000)?

```sql
SELECT employee_id,
       AVG(salary) OVER (ORDER BY employee_id ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING)
FROM   employees;
```

<details><summary>Answer</summary>

`215000`. There is no preceding row, so the frame contains only employees 1 and 2: (250000 + 180000) / 2.
The frame shrinks at the edges; it is not padded with zeros or NULLs.
</details>

**B8.** What does the second column show?

```sql
SELECT first_name, LAST_VALUE(first_name) OVER (ORDER BY salary DESC)
FROM   employees WHERE department_id = 2;
```

<details><summary>Answer</summary>

Each employee's **own** name. The default frame ends at the current row, so the "last value" is the
current row. (With tied salaries it would be the last of the peers, which is arbitrary.)
</details>

---

## Part C - True or false

**C1.** `SUM(x) OVER (PARTITION BY g)` and `SUM(x) OVER (PARTITION BY g ORDER BY t)` return the same
values.

<details><summary>Answer</summary>

**False.** The first is the group total on every row. The second is a running total, because `ORDER BY`
changes the default frame to "start of partition up to the current row".
</details>

**C2.** `LAG` and `LEAD` are affected by the frame clause.

<details><summary>Answer</summary>

**False.** They look a fixed number of rows away in the partition's order, regardless of the frame. The
frame affects aggregate and value functions (`FIRST_VALUE`, `LAST_VALUE`, `NTH_VALUE`).
</details>

**C3.** Window functions can be used in the `ORDER BY` clause.

<details><summary>Answer</summary>

**True.** `ORDER BY` runs after window functions, so `ORDER BY ROW_NUMBER() OVER (...)` or ordering by a
window column alias works.
</details>

**C4.** `DENSE_RANK` is the right function for "the third-highest salary".

<details><summary>Answer</summary>

**True**, when "third-highest salary" means the third distinct value, which is the usual meaning. `RANK`
can skip 3 entirely after a tie, and `ROW_NUMBER` treats equal salaries as different positions.
</details>

**C5.** Two window functions with different `PARTITION BY` clauses in one query can share a single sort.

<details><summary>Answer</summary>

**False** in general. Each distinct ordering requirement needs its own sorted input. Windows with
identical specifications share one `WindowAgg` and sort. (The planner can sometimes reuse a sort when one
specification's keys are a prefix of another's.)
</details>

**C6.** `GROUP BY ROLLUP (year, month)` and `GROUP BY ROLLUP (month, year)` produce the same rows.

<details><summary>Answer</summary>

**False.** `ROLLUP` is hierarchical: the first gives subtotals per year, the second subtotals per month
(across years). Only the detail rows and the grand total are the same. `CUBE` is the order-independent
version.
</details>

**C7.** A moving average with `ROWS BETWEEN 2 PRECEDING AND CURRENT ROW` over monthly data is always a
3-month average.

<details><summary>Answer</summary>

**False.** It averages 3 **rows**. If months are missing, those rows may span more than 3 months; at the
start of the data it averages fewer than 3. Fill the calendar, or use a `RANGE` frame with an interval.
</details>

**C8.** `PERCENTILE_CONT` can be used with `OVER (PARTITION BY ...)` in PostgreSQL.

<details><summary>Answer</summary>

**False.** In PostgreSQL it is an ordered-set aggregate only (`WITHIN GROUP (ORDER BY ...)` with
`GROUP BY`). SQL Server, by contrast, supports it only as a window function.
</details>

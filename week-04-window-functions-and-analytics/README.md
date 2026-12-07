# Week 04 - Window Functions and Analytics

> From "GROUP BY collapses my rows" to "I can rank, compare, accumulate and pivot without losing detail,
> and I can solve the classic analytics interview puzzles."

> **Status: outline.** The full concepts file, exercises and solutions will follow the format of
> Weeks 01 and 02.

## Learning outcomes

1. Explain how a window function differs from an aggregate: it computes over a set of rows **without
   collapsing them**.
2. Use `OVER (PARTITION BY ... ORDER BY ...)` fluently, and explain what each part does.
3. Choose correctly between `ROW_NUMBER`, `RANK` and `DENSE_RANK` when there are ties.
4. Compare rows with `LAG` / `LEAD`, and use `FIRST_VALUE`, `LAST_VALUE` and `NTH_VALUE` safely.
5. Compute running totals, moving averages and percent-of-total, and **control the window frame**
   (`ROWS` vs `RANGE` vs `GROUPS`).
6. Solve top-N-per-group, deduplication, gaps-and-islands and sessionisation problems.
7. Pivot with conditional aggregation and produce subtotals with `GROUPING SETS`, `ROLLUP` and `CUBE`.

## Topic outline

### Level 1 - Foundations
- The problem: "show each employee with their department's average salary" without a self join
- `OVER ()`: window over the whole result
- `PARTITION BY`: one window per group
- `ROW_NUMBER()`, `RANK()`, `DENSE_RANK()` and the 48,000-salary tie in ShopSphere
- Where window functions sit in the evaluation order, and why you cannot filter on them in `WHERE`

### Level 2 - Intermediate
- `LAG` / `LEAD`: month-over-month change, time between a customer's orders
- Running totals: `SUM(...) OVER (ORDER BY ...)`
- **Frames**: the default frame `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`, and why
  `LAST_VALUE` "doesn't work" without changing it
- `ROWS` vs `RANGE` vs `GROUPS` with duplicate sort values
- Moving averages (`ROWS BETWEEN 2 PRECEDING AND CURRENT ROW`)
- Percent of total, share of group, `NTILE` and `PERCENT_RANK` / `CUME_DIST`
- Top-N per group with `ROW_NUMBER` in a CTE
- Deduplicating rows (keep the latest version per key)

### Level 3 - Advanced and senior
- Gaps and islands: consecutive-day streaks, grouping consecutive statuses
- Sessionisation: splitting events into sessions after 30 minutes of inactivity
- Pivoting and unpivoting; `crosstab` (PostgreSQL `tablefunc`) vs conditional aggregation
- `GROUPING SETS`, `ROLLUP`, `CUBE`, and the `GROUPING()` function for labelling subtotals
- Named windows (`WINDOW w AS (...)`)
- Performance: window functions require sorting; one sort can serve several windows with the same
  `PARTITION BY` / `ORDER BY`; supporting indexes; memory and spills
- Window functions vs self joins vs correlated subqueries: equivalence and cost

## Planned exercises

| # | Exercise | Focus |
| --- | --- | --- |
| 1 | Aggregates that keep detail | Salary vs department average, share of department payroll |
| 2 | Ranking | Top earner per department, ties, top 3 products per category |
| 3 | Row comparisons | Days between orders, month-over-month revenue change |
| 4 | Running and moving | Cumulative revenue, 3-month moving average, frame experiments |
| 5 | Classic puzzles | Deduplication, Nth highest salary, gaps and islands on order dates |
| 6 | Pivots and subtotals | Revenue by category and year as columns; `ROLLUP` totals |
| 7 | Mini-capstone | Customer RFM (recency, frequency, monetary) segmentation |

## Planned interview questions

- `ROW_NUMBER` vs `RANK` vs `DENSE_RANK`
- Nth highest salary per department
- Running total and moving average
- Why does `LAST_VALUE` return the current row?
- Delete duplicate rows while keeping one
- Senior: gaps and islands; sessionisation; performance of window functions on large tables
- Staff: when to precompute analytics (materialised views, warehouse tables) vs compute on read

## Starter resources

| Resource | Type | Link |
| --- | --- | --- |
| SQL Window Function: RANK, DENSE RANK, LEAD/LAG - techTFQ | Video | https://www.youtube.com/watch?v=Ww71knvhQ-s |
| SQL Window Functions, Clearly Explained - Maven Analytics | Video | https://www.youtube.com/watch?v=rIcB4zMYMas |
| PostgreSQL tutorial: window functions | Docs | https://www.postgresql.org/docs/current/tutorial-window.html |
| PostgreSQL docs: window function list | Docs | https://www.postgresql.org/docs/current/functions-window.html |
| PostgreSQL docs: window call syntax and frames | Docs | https://www.postgresql.org/docs/current/sql-expressions.html#SYNTAX-WINDOW-FUNCTIONS |
| PostgreSQL docs: `GROUPING SETS`, `CUBE`, `ROLLUP` | Docs | https://www.postgresql.org/docs/current/queries-table-expressions.html#QUERIES-GROUPING-SETS |
| LeetCode SQL 50 (advanced sections) | Practice | https://leetcode.com/studyplan/top-sql-50/ |
| DataLemur (medium and hard SQL questions) | Practice | https://datalemur.com/ |

---

Previous: [Week 03](../week-03-subqueries-ctes-and-set-operations/README.md) | Up: [Course index](../index/README.md) |
Next: [Week 05 - Database Design and Normalisation](../week-05-database-design-and-normalization/README.md)

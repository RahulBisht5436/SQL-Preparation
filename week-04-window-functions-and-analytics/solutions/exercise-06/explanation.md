# Exercise 6 - Explanation

Reports often need data **reshaped**: years as columns instead of rows, or subtotal rows mixed in with
detail rows. Both can be done in one query, without a spreadsheet.

## 6.1: pivot with conditional aggregation

```sql
SELECT COALESCE(parent.name, child.name, 'Uncategorised') AS top_category,
       COALESCE(ROUND(SUM(line) FILTER (WHERE o.order_date <  '2024-01-01'), 2), 0) AS revenue_2023,
       COALESCE(ROUND(SUM(line) FILTER (WHERE o.order_date >= '2024-01-01'), 2), 0) AS revenue_2024,
       ROUND(SUM(line), 2) AS total
...
GROUP BY 1
```

(`line` stands for the revenue expression.)

- **Top-level category**: join `categories` twice. For a sub-category, `parent.name` is its parent; for
  a top-level category (Books), `parent` is NULL, so `COALESCE` falls back to the category's own name;
  for the uncategorised product both are NULL.
- **One column per year**: `SUM(...) FILTER (WHERE ...)`, or the portable `SUM(CASE WHEN ... THEN line
  END)`. Every pivot column is a filtered aggregate over the same group.
- **Zeros**: Uncategorised had no 2023 sales, and `SUM` over zero rows is NULL. `COALESCE(..., 0)` is
  right for a revenue report. (For a column like "average order value in 2023", NULL would be the honest
  answer, since there is no average of nothing.)
- **Check**: the four totals add up to 18738.25, and each row's two years add up to its total.

The limitation: the columns are fixed in the SQL. A new year needs a new line. PostgreSQL's `crosstab()`
function (from the `tablefunc` extension) can generate pivots, but you still declare the output columns.
Truly dynamic columns need dynamic SQL or, more often, pivoting in the reporting tool. Keep SQL output
long ("tidy") when a tool will consume it, and pivot only for human-facing tables.

## 6.2: `ROLLUP`

```sql
GROUP BY ROLLUP (year, month)
```

is shorthand for

```sql
GROUP BY GROUPING SETS ((year, month), (year), ())
```

That produces three levels in one result: one row per month, one subtotal per year (month is NULL) and
a grand total (both NULL). 19 months with revenue + 2 year subtotals + 1 grand total = 22 rows.

`ORDER BY year NULLS LAST, month NULLS LAST` puts each year's subtotal after its months and the grand
total last. The solution repeats the `EXTRACT(...)::int` expressions inside `ROLLUP`; PostgreSQL also
accepts output column names or positions there (`ROLLUP (1, 2)`), but repeating the expression is the
clearest portable form.

## 6.3: `GROUPING SETS` and `GROUPING()`

```sql
GROUP BY GROUPING SETS ((c.country), (o.status), ())
```

runs three independent groupings over the same rows and stacks the results: 5 countries + 5 statuses +
1 total = 11 rows. It is equivalent to three `GROUP BY` queries joined with `UNION ALL`, but reads the
data once.

In each row, the columns that are not part of that row's grouping set are NULL. `GROUPING(col)` returns
1 when `col` was **not** grouped in this row (so the NULL means "all"), and 0 when it was grouped (so a
NULL would be a real NULL value from the data). That distinction is the only reliable way to label
subtotal rows: `COALESCE(country, 'All')` would also relabel a customer whose country really is NULL.

`CUBE (a, b)` is the third variant: every combination, `GROUPING SETS ((a, b), (a), (b), ())`. Use it for
small cross-tab summaries; with n columns it produces 2^n grouping sets.

## When to use what

| Need | Tool |
| --- | --- |
| Values of one column as separate columns | Conditional aggregation (`FILTER` / `CASE`) |
| Hierarchical subtotals (year > month, country > city) | `ROLLUP` |
| Several unrelated breakdowns in one pass | `GROUPING SETS` |
| Every combination of a few dimensions | `CUBE` |
| Telling subtotal NULLs from data NULLs | `GROUPING()` |

## Common mistakes

- Forgetting `COALESCE` in a pivot and showing blanks where the report should say 0.
- Labelling subtotal rows with `COALESCE` alone instead of `GROUPING()`.
- Sorting a `ROLLUP` result without `NULLS LAST`, so totals appear in odd places. (PostgreSQL sorts
  NULLs last for ascending order by default, but saying so explicitly documents the intent and survives
  a switch to `DESC`.)
- Summing a column that already contains subtotal rows, which double-counts everything.

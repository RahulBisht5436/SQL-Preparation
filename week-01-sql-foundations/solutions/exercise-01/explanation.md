# Exercise 1 - Explanation

## 1.1 and 1.2: `SELECT *` versus naming columns

Both are correct here. `SELECT *` is the right tool for "show me what this table looks like." Naming the
columns is the right tool for everything you keep: saved queries, views, application code. Named columns
document intent, survive schema changes, and fetch less data.

## 1.3: expressions and aliases

```sql
first_name || ' ' || last_name AS full_name
ROUND(salary / 12, 2)          AS monthly_salary
```

- `||` is the standard SQL concatenation operator. SQL Server uses `+`; MySQL uses `CONCAT()` (in MySQL
  `||` means logical OR unless `PIPES_AS_CONCAT` is set). `CONCAT()` works in all four major databases.
- `salary` is `NUMERIC(10,2)`, so `salary / 12` is exact decimal division. If `salary` were an
  `INTEGER`, `salary / 12` would silently truncate. See Exercise 6E.
- **A common mistake**: `ROUND(salary, 2) / 12`. Rounding *before* dividing produces more decimals, not
  fewer. Round last.

## 1.4 and 1.5: `DISTINCT` works on the whole row

`SELECT DISTINCT country, city` removes duplicate **(country, city) pairs**. Mumbai appears for two
customers but once in the output.

The interesting part is the NULLs. Two customers have a NULL city: one in India, one in the USA. In a
`WHERE` clause `NULL = NULL` is UNKNOWN, but **`DISTINCT` (and `GROUP BY`) treat NULLs as equal to each
other**. So `(India, NULL)` and `(USA, NULL)` each appear once. That gives 16 real cities plus 2 NULL
groups, which is 18 rows.

This "NULLs are not equal, except when they are" inconsistency is real and is a favourite interview
question. The rule: comparison operators use three-valued logic; grouping and deduplication treat all
NULLs as one group.

## 1.6: computed percentages

```sql
ROUND((unit_price - unit_cost) / unit_price * 100, 1) AS margin_pct
```

- Parentheses matter: `unit_price - unit_cost / unit_price` divides first.
- You cannot write `ROUND(margin / unit_price * 100, 1)` using the `margin` alias. `SELECT` expressions
  are evaluated "all at once," so one alias cannot reference another in the same `SELECT` list. Repeat
  the expression or use a subquery or CTE (Week 03).
- **Sorting by an alias** (`ORDER BY margin_pct DESC`) is fine, because `ORDER BY` runs after `SELECT`.
- Adding `product_id` as a tie-breaker matters here: *Designing Data-Intensive Applications* and
  *The Pragmatic Programmer* both round to 66.7.

**Production thought**: if `unit_price` could be 0 (a free product), this would raise a division-by-zero
error. `NULLIF(unit_price, 0)` turns that into a NULL margin instead. The constraint
`CHECK (unit_price >= 0)` allows 0, so a careful engineer would guard it.

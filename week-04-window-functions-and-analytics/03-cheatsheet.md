# Week 04 Cheatsheet - Window Functions and Analytics

## Anatomy

```sql
func(args) OVER (
    PARTITION BY a, b                 -- groups (optional)
    ORDER BY c DESC, id               -- order within group (optional; add a unique tie-breaker)
    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW   -- frame (optional)
)

-- Named window, reused
SELECT SUM(x) OVER w, AVG(x) OVER w
FROM   t
WINDOW w AS (PARTITION BY a ORDER BY c);
```

**Evaluation order**: `FROM` → `WHERE` → `GROUP BY` → `HAVING` → **window functions** → `SELECT` →
`DISTINCT` → `ORDER BY` → `LIMIT`. Filter on a window result in an outer query.

## Functions

| Family | Functions | Notes |
| --- | --- | --- |
| Aggregate | `SUM`, `AVG`, `COUNT`, `MIN`, `MAX`, `STRING_AGG`, ... `OVER (...)` | With `ORDER BY` they become running aggregates |
| Ranking | `ROW_NUMBER()`, `RANK()`, `DENSE_RANK()` | Need `ORDER BY` |
| Distribution | `NTILE(n)`, `PERCENT_RANK()`, `CUME_DIST()` | `NTILE` ignores ties |
| Offset | `LAG(x [, n [, default]])`, `LEAD(...)` | Ignore the frame |
| Value | `FIRST_VALUE(x)`, `LAST_VALUE(x)`, `NTH_VALUE(x, n)` | **Use the frame**: set it explicitly |

Ranking on 250, 180, 180, 150:

| | 250 | 180 | 180 | 150 |
| --- | --- | --- | --- | --- |
| `ROW_NUMBER` | 1 | 2 | 3 | 4 |
| `RANK` | 1 | 2 | 2 | 4 |
| `DENSE_RANK` | 1 | 2 | 2 | 3 |

## Frames

```sql
ROWS   BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW          -- running total (preferred form)
ROWS   BETWEEN 2 PRECEDING AND CURRENT ROW                  -- last 3 rows
ROWS   BETWEEN 1 PRECEDING AND 1 FOLLOWING                  -- centred 3-row window
ROWS   BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING  -- whole partition (for LAST_VALUE)
RANGE  BETWEEN INTERVAL '7 days' PRECEDING AND CURRENT ROW  -- last 7 days by value
GROUPS BETWEEN 1 PRECEDING AND CURRENT ROW                  -- this peer group and the previous one
-- Optional: EXCLUDE CURRENT ROW | EXCLUDE GROUP | EXCLUDE TIES
```

| `ORDER BY` in the window? | Default frame |
| --- | --- |
| No | Whole partition |
| Yes | `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` (includes peers) |

## Patterns

```sql
-- Value vs group
salary - AVG(salary) OVER (PARTITION BY department_id)

-- Percent of total / of group
100.0 * x / SUM(x) OVER ()
100.0 * x / SUM(x) OVER (PARTITION BY g)

-- Top N per group
WITH r AS (SELECT *, ROW_NUMBER() OVER (PARTITION BY g ORDER BY v DESC, id) AS rn FROM t)
SELECT * FROM r WHERE rn <= 3;

-- Nth highest distinct value
WITH r AS (SELECT v, DENSE_RANK() OVER (ORDER BY v DESC) AS dr FROM t)
SELECT DISTINCT v FROM r WHERE dr = 3;

-- Deduplicate (keep latest per key)
WITH r AS (SELECT *, ROW_NUMBER() OVER (PARTITION BY key ORDER BY updated_at DESC, id DESC) AS rn FROM t)
SELECT * FROM r WHERE rn = 1;

-- Period over period (on a complete calendar!)
revenue - LAG(revenue) OVER (ORDER BY month)
ROUND(100.0 * (revenue - LAG(revenue) OVER w) / NULLIF(LAG(revenue) OVER w, 0), 1)   -- % change

-- Running total and moving average
SUM(v) OVER (ORDER BY t, id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
AVG(v) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)

-- First / last per group
FIRST_VALUE(x) OVER (PARTITION BY g ORDER BY t)
LAST_VALUE(x)  OVER (PARTITION BY g ORDER BY t ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)

-- Gaps and islands
ROW_NUMBER() OVER (ORDER BY id) - ROW_NUMBER() OVER (PARTITION BY status ORDER BY id) AS island
-- then GROUP BY status, island

-- Consecutive-day streaks
day - (ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY day))::int AS streak_anchor
-- then GROUP BY user_id, streak_anchor

-- Sessionisation: flag starts, running-sum the flags
CASE WHEN ts - LAG(ts) OVER (PARTITION BY u ORDER BY ts) <= INTERVAL '30 minutes' THEN 0 ELSE 1 END
SUM(flag) OVER (PARTITION BY u ORDER BY ts ROWS UNBOUNDED PRECEDING) AS session_no

-- Median and percentiles (ordered-set aggregates, not window functions)
PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY v)       -- interpolated; returns double precision
PERCENTILE_DISC(0.9) WITHIN GROUP (ORDER BY v)       -- an actual value
```

## Pivots and subtotals

```sql
-- Pivot
SUM(v) FILTER (WHERE year = 2024)          -- PostgreSQL, SQLite
SUM(CASE WHEN year = 2024 THEN v END)      -- everywhere

-- Subtotals
GROUP BY ROLLUP (year, month)              -- (year, month), (year), ()
GROUP BY CUBE (a, b)                       -- (a, b), (a), (b), ()
GROUP BY GROUPING SETS ((a), (b), ())      -- exactly these
GROUPING(a)                                -- 1 when a is aggregated away in this row
```

## Reading EXPLAIN

| Node | Meaning |
| --- | --- |
| `WindowAgg` | Computes one window specification |
| `Sort` below `WindowAgg` | Rows sorted by `PARTITION BY` + `ORDER BY` keys |
| `Incremental Sort` | Input already sorted on a prefix of the keys |
| `Sort Method: external merge` | The sort spilled to disk; consider `work_mem` or an index |
| `MixedAggregate` / `GroupAggregate` with several group keys | `GROUPING SETS` / `ROLLUP` / `CUBE` |

## Dialect differences for this week

| Feature | PostgreSQL | MySQL 8 | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| Window functions | Yes | Yes (8.0+) | Yes | Yes |
| `GROUPS` frames | Yes (11+) | No | No | 21c+ |
| `RANGE` with interval offsets | Yes (11+) | Yes | No (only `UNBOUNDED`/`CURRENT ROW`) | Yes |
| `EXCLUDE` in frames | Yes (11+) | No | No | 21c+ |
| Named `WINDOW` clause | Yes | Yes | 2022+ | 21c+ |
| `QUALIFY` | No | No | No | No (Snowflake, BigQuery, DuckDB, Databricks: yes) |
| `FILTER (WHERE ...)` on aggregates | Yes | No | No | No |
| `PERCENTILE_CONT` | Ordered-set aggregate only | No | Window function only (`OVER`) | Both |
| `ROLLUP` syntax | `ROLLUP (a, b)` | `GROUP BY a, b WITH ROLLUP` | Both forms | `ROLLUP (a, b)` |
| `CUBE`, `GROUPING SETS` | Yes | No | Yes | Yes |
| Pivot operator | `crosstab()` (tablefunc) | No | `PIVOT` | `PIVOT` |

# Exercise 5 - Explanation

These five puzzles, or close variants, appear in a large share of SQL interviews. Each one has a standard
window-function pattern worth knowing by heart.

## 5.1: Nth highest value

```sql
WITH ranked AS (SELECT salary, DENSE_RANK() OVER (ORDER BY salary DESC) AS salary_rank FROM employees)
SELECT DISTINCT salary FROM ranked WHERE salary_rank = 3;
```

The salaries in order are 250000, 180000, 150000, so the answer is `150000.00`.

- `DENSE_RANK` because "third-highest **salary**" means the third distinct value. With `ROW_NUMBER`, a
  tie at the top would make the answer the second-highest salary.
- `DISTINCT` because several employees could share the third-highest salary.
- If there is no third value, the query returns no rows. An interviewer may ask for NULL instead:
  `SELECT (SELECT DISTINCT salary FROM ranked WHERE salary_rank = 3) AS third_highest` (a scalar
  subquery returns NULL for no rows; see Week 03).
- Without window functions: `SELECT DISTINCT salary FROM employees ORDER BY salary DESC OFFSET 2 LIMIT 1`.
- Per department: add `PARTITION BY department_id` (Exercise 2.4).

## 5.2: deduplicate, keeping one row per key

```sql
ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date DESC, order_id DESC) AS rn
... WHERE rn = 1
```

This is **the** deduplication pattern: partition by the key that should be unique, order by "which copy
wins" (latest, highest id, most complete), keep `rn = 1`. The tie-breaker (`order_id DESC`) guarantees
exactly one winner even if two rows share a timestamp.

The same pattern deletes duplicates in place:

```sql
DELETE FROM t
WHERE  id IN (SELECT id FROM (SELECT id, ROW_NUMBER() OVER (PARTITION BY natural_key ORDER BY id) AS rn
                              FROM t) x
              WHERE rn > 1);
```

In production, run the `SELECT` first and count what would be deleted, do it inside a transaction, and
add a unique constraint afterwards so duplicates cannot come back.

## 5.3: gaps and islands

"Islands" are runs of consecutive rows sharing a property; here, consecutive orders with the same status.
The trick:

| order_id | status | `rn_all` | `rn_status` | `rn_all - rn_status` |
| ---: | --- | ---: | ---: | ---: |
| 1 | delivered | 1 | 1 | 0 |
| 2 | delivered | 2 | 2 | 0 |
| 3 | delivered | 3 | 3 | 0 |
| 4 | delivered | 4 | 4 | 0 |
| 5 | cancelled | 5 | 1 | 4 |
| 6 | delivered | 6 | 5 | 1 |
| 7 | returned | 7 | 1 | 6 |
| 8 | delivered | 8 | 6 | 2 |

Within a run, both row numbers increase by 1 per row, so their difference is constant. When the run is
interrupted, the overall number keeps counting but the per-status number does not, so the difference
jumps. Grouping by `(status, difference)` gives one row per island: 13 islands, the longest being orders
8 to 16 (9 delivered orders in a row).

The difference value itself means nothing; it is only a group label, and it is only unique **together
with** the status (the delivered island 1 to 4 and the cancelled island at 5 could share a difference in
other data).

A second common method uses `LAG` to flag where a new island starts (`status <> LAG(status)`), then a
running `SUM` of the flags as the island id. It is longer, but generalises to conditions such as "a new
session starts after 30 minutes of inactivity" (sessionisation, in the interview questions).

## 5.4: the largest gap

`order_date::date - LAG(order_date::date) OVER (ORDER BY order_date)` gives the gap before each order;
the maximum is 50 days between orders 27 (10 October 2024) and 28 (29 November 2024). Filtering with
`= (SELECT MAX(gap_days) FROM gaps)` returns every gap of that length if there are ties; `ORDER BY
gap_days DESC LIMIT 1` would return an arbitrary one of them.

## 5.5: median versus mean

`PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY order_value)` is an **ordered-set aggregate**: it needs the
values sorted, and computes a value across them. With 22 completed orders, the median is the average of
the 11th and 12th values: `786.50`. The mean is `851.74`.

- `PERCENTILE_CONT` interpolates between values; `PERCENTILE_DISC` returns an actual value from the data.
- It returns `double precision`, and `ROUND(double precision, 2)` does not exist in PostgreSQL, hence the
  `::numeric` cast.
- The mean is higher than the median because a few large orders (laptops) pull it up. For skewed data
  such as order values, salaries or response times, the median (or p90, p99) describes the typical
  case better than the mean. Being able to say this is part of the answer.

PostgreSQL does not allow `PERCENTILE_CONT` as a window function (`OVER (...)`). For a per-group median,
use `GROUP BY` with the aggregate.

## Common mistakes

- `ROW_NUMBER` or `RANK` for "Nth highest value" (it should be `DENSE_RANK`).
- Deduplicating without a tie-breaker, so a different "winner" is kept on each run.
- Grouping islands by the difference alone, without the status.
- Reporting averages for skewed data without the median.

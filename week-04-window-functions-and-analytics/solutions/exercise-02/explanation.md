# Exercise 2 - Explanation

Ranking functions number the rows of each partition in a given order. The only real difference between
them is what happens on **ties**.

## 2.1: the three functions on a tie

| Employee | Salary | `ROW_NUMBER` | `RANK` | `DENSE_RANK` |
| --- | ---: | ---: | ---: | ---: |
| Aditya | 58000 | 14 | 14 | 14 |
| Divya | 48000 | 15 | 15 | 15 |
| Rahul | 48000 | 16 | 15 | 15 |
| (a hypothetical lower salary) | 40000 | 17 | **17** | **16** |

- `ROW_NUMBER` always gives distinct numbers. On a tie, which row gets which number is **arbitrary**
  unless you add a tie-breaker (`ORDER BY salary DESC, employee_id`). Without one, the result can change
  between runs, which is a real source of flaky reports and tests.
- `RANK` gives ties the same number and then **skips** ("Olympic" ranking: two golds, no silver).
- `DENSE_RANK` gives ties the same number and **does not skip**.

In this data the tie is at the bottom, so the skip is not visible; the hypothetical row shows it.

## 2.2: filter on a rank (top 1 per group)

```sql
WITH ranked AS (
    SELECT ..., RANK() OVER (PARTITION BY e.department_id ORDER BY e.salary DESC) AS salary_rank
    FROM employees e JOIN departments d ON d.department_id = e.department_id
)
SELECT ... FROM ranked WHERE salary_rank = 1;
```

Window functions are computed after `WHERE`, so `WHERE RANK() OVER (...) = 1` is an error. The standard
pattern is: rank in a CTE (or subquery), filter outside. `RANK` (rather than `ROW_NUMBER`) keeps ties:
if two people shared the top salary in a department, both would appear. The inner join to `departments`
removes Tanvi.

PostgreSQL does not (yet) support `QUALIFY`, which some warehouses (Snowflake, BigQuery, Databricks,
DuckDB) offer to filter on window results directly.

## 2.3: top N per group

`ROW_NUMBER() OVER (PARTITION BY category ORDER BY revenue DESC, product)` then `WHERE rn <= 2`.

| Function in the filter | Meaning when there is a tie for 2nd place |
| --- | --- |
| `ROW_NUMBER() <= 2` | Exactly 2 rows per category; the tie-breaker decides |
| `RANK() <= 2` | Both tied rows; possibly 3 rows |
| `DENSE_RANK() <= 2` | The top two **distinct revenue values**, however many rows that is |

Pick the one that matches the business question, and say which you picked. Compare with the Week 03
`LATERAL ... LIMIT 2` solution: equivalent here. `LATERAL` is usually faster when an index supports the
per-group ordering and only a few rows are needed per group; the window version is simpler when the
ranked set is computed anyway (as here, from aggregated revenue).

## 2.4: Nth highest per group

`DENSE_RANK` over **distinct** salaries, then `WHERE salary_rank = 2`. `DENSE_RANK` already gives equal
salaries the same rank, so the `DISTINCT` CTE is not strictly necessary for the ranking; it is there so
the result has one row per department instead of one per employee at that salary. Department 1
(Executive) has only one salary, so it has no second-highest and does not appear. Tanvi's NULL
department is excluded by `WHERE department_id IS NOT NULL`.

## 2.5: `NTILE`

`NTILE(4)` deals rows into 4 buckets as evenly as possible; when the count does not divide evenly, the
first buckets get one extra row. With 16 employees, each quartile has exactly 4. `NTILE` ignores value
ties completely: two equal salaries can land in different buckets if they straddle a boundary. Here
Divya and Rahul are both in bucket 4, but only because of where the boundaries fall.

## 2.6: `DENSE_RANK` for a leaderboard

`DENSE_RANK() OVER (ORDER BY revenue DESC)` over a CTE of per-customer revenue. Note the two levels: the
CTE aggregates (`GROUP BY customer_id`), and the window function ranks the aggregated rows. You could
also write `DENSE_RANK() OVER (ORDER BY SUM(...) DESC)` directly in the grouped query, because window
functions run after `GROUP BY`. That is legal, but the CTE version is easier to read.

## Common mistakes

- `ROW_NUMBER` without a unique tie-breaker, then wondering why results differ between runs.
- Filtering on a window function in `WHERE`.
- Using `ROW_NUMBER` when the question says "all employees with the top salary" (`RANK`), or `RANK` when
  it says "exactly 3 products" (`ROW_NUMBER`).

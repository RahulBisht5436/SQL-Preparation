# Exercise 1 - Explanation

The whole week rests on one idea: a window function computes over a **set of related rows** but returns
a value **for every row**. `GROUP BY` collapses each group into one row; `OVER (PARTITION BY ...)` keeps
the rows and attaches the group's value to each of them.

```mermaid
graph LR
    subgraph grouped ["GROUP BY department_id: 1 row per department"]
      G1["dept 2, avg 110000"]
      G2["dept 3, avg 77600"]
    end
    subgraph windowed ["AVG(salary) OVER (PARTITION BY department_id): every row kept"]
      W1["Priya, 180000, avg 110000"]
      W2["Rohan, 120000, avg 110000"]
      W3["... 3 more, avg 110000"]
      W4["Karan, 150000, avg 77600"]
      W5["... 4 more, avg 77600"]
    end
    grouped ~~~ windowed
```

## 1.1: the row next to its group

```sql
ROUND(AVG(salary) OVER (PARTITION BY department_id), 2)          AS dept_avg,
ROUND(salary - AVG(salary) OVER (PARTITION BY department_id), 2) AS diff_from_dept_avg
```

Compare the alternatives you already know:

| Approach | Reads `employees` | Notes |
| --- | --- | --- |
| Correlated subquery (Week 03 Ex 2.1) | Once per row (logically) | Tanvi gets NULL: `NULL = NULL` matches nothing |
| Join to a derived table of averages | Twice | Tanvi is lost with an inner join, NULL with a left join |
| Window function | Once | Tanvi is compared with herself: diff `0.00` |

`PARTITION BY` groups NULLs together, exactly like `GROUP BY` does. So Tanvi, the only employee without
a department, forms her own partition. Whether that is the right business answer is a decision to make
deliberately; if not, exclude her with `WHERE department_id IS NOT NULL`.

Writing the same window twice is fine: PostgreSQL computes identical window definitions once. A named
window (`WINDOW d AS (PARTITION BY department_id)`, then `OVER d`) avoids the repetition in the text.

## 1.2 and 1.3: share of group

`100 * salary / SUM(salary) OVER (PARTITION BY department_id)`

This is the most common practical use of window aggregates: "what fraction of its group is this row?"
Kavya earns 110000 of Marketing's 172000, so `64.0`. The percentages within a department add up to 100
(within rounding: order 3's lines show 94.3, 4.4 and 1.2).

In 1.3 the line expression is repeated three times. In real code, compute it once in a CTE or derived
table, then apply the window functions on top; it is easier to read and impossible to get out of sync.

## 1.4: `COUNT(*) OVER`

Every window aggregate works the same way: `COUNT`, `SUM`, `AVG`, `MIN`, `MAX`. `COUNT(*) OVER
(PARTITION BY category_id)` attaches the size of each product's category to the product. The
uncategorised Smart Watch forms its own group of 1.

## 1.5: `OVER ()`

An empty `OVER ()` means "one window containing every row of the result". `SUM(salary) OVER ()` is the
company payroll (1618000) on every row, which makes "percent of total" a one-liner. Before window
functions you would cross join to `(SELECT SUM(salary) FROM employees)`.

## Where window functions run

Window functions are computed **after** `WHERE`, `GROUP BY` and `HAVING`, and **before** `DISTINCT`,
`ORDER BY` and `LIMIT`. Two consequences:

- They see only rows that survived `WHERE`. Filtering to Engineering first changes the result of
  `SUM(salary) OVER ()` to Engineering's payroll.
- They cannot be used in `WHERE` or `HAVING`. To filter on one, compute it in a CTE or subquery and
  filter outside (Exercise 2).

## Common mistakes

- Writing `GROUP BY department_id` as well as the window, then getting "must appear in the GROUP BY
  clause" for `salary`. You want one or the other here, not both.
- Integer division: `100 * salary / total` is fine because `salary` is `numeric`; on integer columns use
  `100.0 *`.
- Forgetting that `OVER ()` reflects the filtered result, not the whole table.

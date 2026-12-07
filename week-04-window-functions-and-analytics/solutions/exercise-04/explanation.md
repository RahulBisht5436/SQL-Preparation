# Exercise 4 - Explanation

Adding `ORDER BY` inside `OVER (...)` turns a window aggregate into a **running** aggregate, because it
also changes the default **frame**: the subset of the partition that the function actually sees for the
current row.

## Frames in one picture

```mermaid
graph LR
    P["Partition (ordered)"] --> F1["No ORDER BY<br/>frame = whole partition"]
    P --> F2["ORDER BY, no frame clause<br/>RANGE UNBOUNDED PRECEDING to CURRENT ROW<br/>(includes peers of the current row)"]
    P --> F3["ROWS BETWEEN 2 PRECEDING AND CURRENT ROW<br/>exactly 3 physical rows"]
```

| Window | Frame used | Typical use |
| --- | --- | --- |
| `SUM(x) OVER ()` | Whole result | Grand total, percent of total |
| `SUM(x) OVER (PARTITION BY g)` | Whole partition | Group total |
| `SUM(x) OVER (ORDER BY t)` | Start to current row **and its peers** | Running total |
| `AVG(x) OVER (ORDER BY t ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)` | Last 3 rows | Moving average |

## 4.1 and 4.2: running totals

`SUM(order_value) OVER (ORDER BY order_date)` adds each order to everything before it. The last row is
`18738.25`, the total revenue from Week 02. That is a free correctness check: **a running total must end
at the grand total**.

Adding `PARTITION BY customer_id` restarts the running total for each customer (4.2). The last value per
customer is that customer's lifetime revenue, and it matches Week 03 Exercise 4.4.

Order dates are unique here, so the default `RANGE` frame and `ROWS` give the same answer. 4.4 shows when
they differ.

## 4.3: moving average

`AVG(revenue) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)`

- For March 2023: `(1349.00 + 3071.10 + 123.00) / 3 = 1514.37`.
- At the start there are fewer than 3 rows: January's "3-month average" is January alone. If a partial
  window should be NULL instead, add
  `CASE WHEN COUNT(*) OVER (same window) = 3 THEN ... END`.
- Empty months must be present as `0` (the calendar again). Otherwise "the 2 preceding rows" may span
  more than 2 months, and the average silently covers a longer period.

`ROWS` counts physical rows. PostgreSQL also supports `RANGE BETWEEN INTERVAL '2 months' PRECEDING AND
CURRENT ROW` on a date column, which is defined by **values**, not row positions, and so is correct even
with missing months.

## 4.4: `ROWS` versus `RANGE` on ties

| Employee | Salary | `running_rows` | `running_range` |
| --- | ---: | ---: | ---: |
| Divya | 48000 | 48000 | **96000** |
| Rahul | 48000 | 96000 | 96000 |
| Aditya | 58000 | 154000 | 154000 |

The default frame is `RANGE ... CURRENT ROW`, and in `RANGE` mode "current row" means the current row
**and all its peers**: rows with the same `ORDER BY` value. Divya and Rahul are peers, so both see both
salaries. `ROWS` mode moves one physical row at a time.

There is also a third mode, `GROUPS`, which counts groups of peers: `GROUPS BETWEEN 1 PRECEDING AND
CURRENT ROW` covers the current salary level and the one before it.

**The senior rule**: for running totals, write the frame explicitly
(`ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`) and give `ORDER BY` a unique tie-breaker. Then the
result does not depend on whether the data happens to contain ties. (`ROWS` is also slightly cheaper,
because the executor does not have to look ahead for peers.)

## 4.5: Pareto (cumulative share)

```sql
100 * SUM(revenue) OVER (ORDER BY revenue DESC, product ROWS UNBOUNDED PRECEDING)
    / SUM(revenue) OVER ()
```

Two windows in one expression: a running sum divided by the grand total. The result shows a classic
long tail: 3 of 19 products make two thirds of the revenue (`65.9`), and 6 products pass 80%.

Non-Stick Pan and Wireless Mouse tie at `175.00`. With `ORDER BY revenue DESC` alone and the default
`RANGE` frame, both rows would get the same cumulative percentage (`97.9`), and the curve would jump.
That is arguably right for a chart, but it means the per-product numbers depend on the tie. With the
`product` tie-breaker and a `ROWS` frame, each product adds its own share.

## Performance notes

- Each distinct `PARTITION BY` / `ORDER BY` combination needs the rows sorted that way. Several windows
  with the same specification share one sort; different specifications each need their own `WindowAgg`
  step and possibly a sort. `EXPLAIN` shows this.
- An index matching `(partition columns, order columns)` can let PostgreSQL read rows already sorted and
  skip the sort.
- Running aggregates are computed incrementally (each row adds to the previous result), so a running
  total over a million rows is one pass, not a million sums.

## Common mistakes

- Expecting `SUM(x) OVER (PARTITION BY g)` to be a running total (it needs `ORDER BY`).
- Not noticing that the default frame includes peers, and getting "jumps" in running totals on ties.
- Moving averages over data with missing periods.

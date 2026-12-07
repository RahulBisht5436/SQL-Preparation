# Exercise 3 - Explanation

`LAG` and `LEAD` read a value from another row of the same partition, a fixed number of rows away in
the window's order. `FIRST_VALUE`, `LAST_VALUE` and `NTH_VALUE` read from a position **within the
frame**. Before window functions, all of this needed a self join on "the previous row", which is awkward
and slow.

## 3.1: time between orders

```sql
LAG(order_date::date) OVER (PARTITION BY customer_id ORDER BY order_date) AS previous_order_date,
order_date::date - LAG(order_date::date) OVER (...)                         AS days_since_previous
```

- `PARTITION BY customer_id` makes `LAG` look only at the same customer's orders. Without it, you
  would get the previous order **of anyone**.
- The first order of each customer has no previous row, so `LAG` returns NULL (17 rows). `LAG(x, 1,
  default)` can supply a default instead, but NULL is the honest answer here.
- Subtracting two `date` values gives an integer number of days. Subtracting `timestamp` values gives an
  `interval` such as `52 days 09:30:00`.

## 3.2: month-over-month, and the missing-month trap

```mermaid
graph LR
    A["Only months with sales<br/>Apr 2023, Jun 2023"] -->|LAG| B["June's 'previous month'<br/>is April: WRONG"]
    C["Full calendar<br/>Apr, May (0), Jun"] -->|LAG| D["June's previous month<br/>is May = 0: RIGHT"]
```

May 2023 has no completed revenue. If you apply `LAG` to grouped monthly data directly, June is compared
with April, and nothing in the output tells you. Building the calendar with `generate_series` and
`LEFT JOIN`ing revenue onto it makes every month present, so `LAG` really means "previous month".

This is the same lesson as the Week 02 calendar grid, now with higher stakes: the error is in a
**derived** number, which is much harder to spot than a missing row.

## 3.3: `LEAD`

`LEAD(order_id) OVER (PARTITION BY customer_id ORDER BY order_date)` is the mirror image of `LAG`. A NULL
`next_order_id` marks each customer's latest order, which is another way to find "the latest order per
customer" (Week 03 Exercise 2.2).

## 3.4: `LAG` without a partition

`LAG(first_name) OVER (ORDER BY hire_date)` compares every employee with the person hired immediately
before them, company-wide. The ordering column must be unique (or have a tie-breaker) for "previous" to
be well defined; `hire_date` happens to be unique in this data.

## 3.5: `LAST_VALUE` and the default frame

The first attempt most people write:

```sql
LAST_VALUE(order_id) OVER (PARTITION BY customer_id ORDER BY order_date)    -- returns the CURRENT row's id
```

With an `ORDER BY`, the default frame is `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`: from the
start of the partition **up to the current row**. The last row of that frame is the current row itself.
`FIRST_VALUE` works by luck, because the frame always starts at the beginning.

The fix is to widen the frame:

```sql
WINDOW w AS (PARTITION BY customer_id ORDER BY order_date
             ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
```

Alternatives that avoid the frame question: `FIRST_VALUE(order_id) OVER (PARTITION BY customer_id ORDER
BY order_date DESC)` for the latest, or plain `GROUP BY customer_id` with `MIN`/`MAX` when you just need
the values (but `MAX(order_id)` is the highest id, not necessarily the latest order).

The solution uses `SELECT DISTINCT` because window functions return one row per order and we want one per
customer. Grouping first and using aggregates would be cheaper on a large table; this version shows the
window functions clearly.

## Common mistakes

- Forgetting `PARTITION BY` in `LAG`/`LEAD`, so values leak across customers.
- Applying `LAG` to data with missing periods.
- `LAST_VALUE` with the default frame.
- A non-unique `ORDER BY` in the window, which makes "previous" ambiguous.

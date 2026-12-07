# Week 04 Exercises - Practical

Seven exercises. Exercises 1 to 4 teach the building blocks: partitions, ranking, row comparisons and
frames. Exercise 5 is a set of classic interview puzzles, Exercise 6 covers pivots and subtotals, and
Exercise 7 is a customer segmentation you could ship to a marketing team.

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/).
- **Check your answers in the SQL Lab** (http://localhost:8080 after `.\lab.ps1 up`): every task below
  is auto-checked. Or keep them in `my-answers/week-04.sql` (git-ignored) with `-- @task 2.3` above each
  one and run `.\lab.ps1 check my-answers\week-04.sql`.
- **Revenue** means `SUM(quantity * unit_price * (1 - discount))` for orders whose status is
  `delivered` or `shipped`. **Order value** is the same sum for one order.
- When a task specifies a tie-break (for example "ties broken by `employee_id`"), follow it: functions
  such as `ROW_NUMBER` and `NTILE` give arbitrary results on ties otherwise, and the checker compares
  exact values.
- Solve these with window functions. Most can also be done with Week 03 subqueries; try that afterwards
  and compare.

---

## Exercise 1 - Aggregates that keep detail

**Goal**: Put a group-level number next to every row, without `GROUP BY` collapsing the rows.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | Every employee with `dept_avg` (their department's average salary) and `diff_from_dept_avg` (salary minus that average), both rounded to 2 decimals. | 16 rows; Karan is `72400.00` above the Sales average of `77600.00` |
| 1.2 | Every employee with `pct_of_dept`: their share of their department's total payroll, as a percentage with 1 decimal. | 16 rows; Priya is `32.7`, Kavya is `64.0` |
| 1.3 | Every order line with `line_revenue`, `order_total` (its order's total) and `pct_of_order` (the line's share, 1 decimal). Money columns rounded to 2 decimals. Use all orders, any status. | 53 rows; order 1's laptop line is `1299.00` of `1349.00`, `96.3` |
| 1.4 | Every product with `products_in_category` and `category_avg_price` (2 decimals). The uncategorised product forms its own group. | 20 rows; each Accessories product shows `4` and `103.00` |
| 1.5 | Every employee with `pct_of_payroll`: their share of the whole company's payroll, 2 decimals. Largest first. | 16 rows; Aarav is `15.45`; the payroll is `1618000.00` |

**Think about**: in 1.1, Tanvi has no department. What does `PARTITION BY department_id` do with her,
and how is that different from the correlated subquery you wrote in Week 03 Exercise 2.1?

---

## Exercise 2 - Ranking

**Goal**: Rank rows, handle ties deliberately, and filter on a rank.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | Every employee by salary, highest first, with `rn` (`ROW_NUMBER`, ties broken by `employee_id`), `rnk` (`RANK`) and `dense_rnk` (`DENSE_RANK`). | 16 rows; Divya and Rahul (48,000) have `rn` 15 and 16, but `rnk` 15 and `dense_rnk` 15 for both |
| 2.2 | The highest-paid employee in each department, keeping ties. Employees without a department are excluded. | 5 rows, one per department that has staff |
| 2.3 | The top 2 products by revenue in each category, showing `category`, `product` and `revenue` (2 decimals). The uncategorised product is in a category called `Uncategorised`. Break ties by product name. | 14 rows; Computers: Gaming Laptop X17 `5322.15`, UltraBook Pro 14 `3782.05` |
| 2.4 | The **second-highest distinct** salary in each department (`department_id`, `salary`). Departments with only one distinct salary do not appear. | 4 rows; department 3's is `72000.00` |
| 2.5 | Split employees into salary quartiles with `NTILE(4)`, highest salaries in quartile 1, ties broken by `employee_id`. | 16 rows, 4 per quartile; Divya and Rahul are both in quartile 4 |
| 2.6 | Customers with revenue, ranked by it with `DENSE_RANK` as `revenue_rank` (1 = highest). | 14 rows; customer 1 is rank 1 with `3534.05`, customer 15 is rank 14 |

**Think about**: why can you not write `WHERE RANK() OVER (...) = 1`? Where in the logical evaluation
order are window functions computed?

---

## Exercise 3 - Comparing rows

**Goal**: Look at the previous, next, first and last row without a self join.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Every order with `previous_order_date` (the same customer's previous order date, as a `date`) and `days_since_previous` (an integer number of days). | 30 rows; 17 have no previous order; order 28 is `438` days after customer 2's previous order |
| 3.2 | Monthly revenue for every month from January 2023 to December 2024 (`month` as the first day of the month, `0` for months with none), with `prev_revenue` and `change` from the previous month. | 24 rows; February 2023 is `3071.10`, a change of `1722.10` |
| 3.3 | Every order with `next_order_id`: the id of the same customer's next order, NULL for their latest. | 30 rows; order 1 is followed by order 4 |
| 3.4 | Every employee in hiring order with `previous_hire` (the first name of the person hired just before) and `salary_change` (their salary minus that person's). | 16 rows; Priya follows Aarav with `-70000.00` |
| 3.5 | Each customer who has ordered, with `first_order_id` and `last_order_id`. Use `FIRST_VALUE` and `LAST_VALUE`. | 17 rows; customer 1: `1` and `25` |

**Hints**

- 3.2: if you run `LAG` over only the months that have revenue, "previous month" silently becomes
  "previous month **with sales**". Build the full calendar first (`generate_series` or the Week 03
  recursive CTE).
- 3.5: try `LAST_VALUE(order_id) OVER (PARTITION BY customer_id ORDER BY order_date)` first and look at
  the result. Then read about the **default frame**.

---

## Exercise 4 - Running totals, moving averages and frames

**Goal**: Accumulate over ordered rows and control exactly which rows a window covers.

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | Every completed order (delivered or shipped) in date order, with `order_value` (2 decimals) and `running_total` of order value. | 22 rows; the last running total is `18738.25` |
| 4.2 | The same orders with `customer_running_total`: a running total that restarts for each customer. | 22 rows; customer 1's goes `1349.00`, `1472.00`, `1730.00`, `3534.05` |
| 4.3 | Monthly revenue for 2023-2024 (`0` for empty months) with `moving_avg_3m`: the average of this month and the two before it (fewer at the start), 2 decimals. | 24 rows; March 2023 is `1514.37` |
| 4.4 | Every employee in salary order (lowest first) with `running_rows`, a running payroll using a `ROWS` frame (ties broken by `employee_id`), and `running_range`, the same with the default `RANGE` frame. | 16 rows; for Divya `running_rows` is `48000.00` but `running_range` is `96000.00` |
| 4.5 | Pareto analysis: every product with revenue, highest first (ties by product name), with `cumulative_pct`: the running share of total revenue, 1 decimal. | 19 rows; the top 3 products reach `65.9` |

**Think about**: in 4.4, why does `running_range` for Divya include Rahul's salary? In 4.5, what happens
to Non-Stick Pan and Wireless Mouse (both `175.00`) if the window is `ORDER BY revenue DESC` alone,
with the default frame?

---

## Exercise 5 - Classic interview puzzles

**Goal**: Recognise and solve the window-function problems that come up again and again in interviews.

| # | Task | Expected |
| --- | --- | --- |
| 5.1 | The third-highest **distinct** salary in the company. | `150000.00` |
| 5.2 | Deduplicate: exactly one row per customer, their latest order (ties broken by the higher `order_id`). | 17 rows; customer 9's is order 30 |
| 5.3 | Gaps and islands: orders sorted by `order_id` form runs of the same `status`. Return each run's `status`, `first_order_id`, `last_order_id` and number of `orders`, in order. | 13 runs; the longest is orders 8 to 16, all delivered |
| 5.4 | The longest quiet period: the pair of consecutive orders (company-wide, by date) with the most days between them. Show `previous_order_id`, `order_id` and `gap_days`. | 1 row: orders 27 and 28, `50` days |
| 5.5 | The `median_order_value` and `avg_order_value` of completed orders, both rounded to 2 decimals. | `786.50` and `851.74` |

**Hints**

- 5.3 is the "difference of row numbers" trick: `ROW_NUMBER() OVER (ORDER BY order_id) -
  ROW_NUMBER() OVER (PARTITION BY status ORDER BY order_id)` is constant within a run. Work it out by hand
  for orders 1 to 8 before writing the query.
- 5.5: `PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY ...)` is an ordered-set aggregate, not a window
  function. It returns `double precision`; cast to `numeric` before rounding.

---

## Exercise 6 - Pivots and subtotals

**Goal**: Turn rows into columns, and add subtotal rows, in a single query.

| # | Task | Expected |
| --- | --- | --- |
| 6.1 | Revenue per **top-level** category (a sub-category counts under its parent; the uncategorised product is `Uncategorised`) as `top_category`, with columns `revenue_2023`, `revenue_2024` (`0` where there was none) and `total`, all 2 decimals. Highest total first. | 4 rows; Electronics: `12045.70`, `4817.10`, `16862.80` |
| 6.2 | Revenue by `year` and `month` (integers) with a subtotal row per year (month NULL) and a grand total (both NULL). Use `ROLLUP`. | 22 rows; 2024 subtotal `6127.55`; grand total `18738.25` |
| 6.3 | Order counts (any status) by customer country **and** by status in one result, plus an overall total, as `dimension` (`country`, `status` or `total`), `value` (`all` for the total) and `orders`. Use `GROUPING SETS` and `GROUPING()`. | 11 rows; India `15`, delivered `19`, total `30` |

**Think about**: in 6.2, how would you tell a subtotal row apart from a real row whose month is NULL?
(The data has none, but production data might.) That is what `GROUPING()` is for in 6.3.

---

## Exercise 7 - Mini-capstone: RFM segmentation

**Goal**: Score every customer on **R**ecency, **F**requency and **M**onetary value, then group them into
segments a marketing team can act on.

Rules for both tasks:

- Only completed orders (delivered or shipped) count, and only customers with at least one appear.
- "Today" is fixed at `2025-01-01` so the results never change. `recency_days` is `2025-01-01` minus the
  date of the latest completed order.
- `frequency` is the number of completed orders; `monetary` is their total value (2 decimals).
- Each score is `NTILE(3)`, where 3 is best: most recent, most frequent, highest spending. Break ties by
  `customer_id` (ascending) inside each `NTILE`'s `ORDER BY`.

| # | Task | Expected |
| --- | --- | --- |
| 7.1 | One row per customer with `recency_days`, `frequency`, `monetary`, `r_score`, `f_score` and `m_score`. | 14 rows; customer 1: `136`, `4`, `3534.05`, `3`, `3`, `3` |
| 7.2 | Count customers per `segment`, applying the rules in this order: **Champion** (r = 3 and m = 3), **Loyal** (f = 3), **At risk** (r = 1 and m >= 2), otherwise **Other**. | 4 rows: Other `7`, At risk `3`, Loyal `3`, Champion `1` |

**Think about**: NTILE(3) on 14 customers makes groups of 5, 5 and 4. Nine customers have exactly one
completed order, so they fill the whole first group and most of the second, and which of them gets
`f_score` 1 or 2 is decided only by the `customer_id` tie-break. Is
`NTILE` the right tool for frequency here? What would you use instead? (See the explanation.)

**Acceptance criteria**: both tasks match, and you can explain to a non-technical stakeholder why
customer 2 (Neha Gupta) is "At risk" even though she is the third-highest spender.

---

When you are done, work through [../04-conceptual-practice.md](../04-conceptual-practice.md) and then
[../interview-questions.md](../interview-questions.md).

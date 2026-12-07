# Week 02 Exercises - Practical

Six exercises, in order of difficulty. Exercises 5 and 6 are where this week moves from "knows the
syntax" to "can be trusted with a revenue report."

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/).
- Every task lists the **expected result**. If yours differs, find out why before moving on. In this
  week, a wrong number almost always means rows were dropped (wrong join type) or duplicated (fan-out).
- **Revenue** means `SUM(quantity * unit_price * (1 - discount))` from `order_items`, for orders whose
  status is `delivered` or `shipped`, unless a task says otherwise.
- **Check your answers in the SQL Lab** (http://localhost:8080): every task in Exercises 1-4 is
  auto-checked, plus 5.3, 5.4 and the three capstone reports in Exercise 6. Or keep them in
  `my-answers/week-02.sql` (git-ignored) with `-- @task 3.7` above each one and run
  `.\lab.ps1 check my-answers\week-02.sql`.

---

## Exercise 1 - Aggregate functions

**Goal**: Know exactly what each aggregate does with NULLs and with zero rows.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | In one query: the number of customers, the number of customers with a city, and the number of distinct countries. | `20`, `18`, `5` |
| 1.2 | Total payroll, average salary (2 decimals), minimum, maximum and the range (max minus min). | `1618000.00`, `101125.00`, `48000.00`, `250000.00`, `202000.00` |
| 1.3 | Number of orders, number of distinct customers who ordered, first and last order timestamp. | `30`, `17`, `2023-01-20 10:15`, `2024-12-31 23:30` |
| 1.4 | Total revenue (see definition above), rounded to 2 decimals. You may use `WHERE order_id IN (SELECT ...)` for now. | `18738.25` |
| 1.5 | One row with five columns: the number of orders in each status. Use the `FILTER` clause, then write a portable version with `CASE`. | `4, 3, 19, 2, 2` (pending, shipped, delivered, cancelled, returned) |
| 1.6 | Average `commission_pct`, computed two ways: over employees who have one, and over all employees treating NULL as 0. | `0.0825` and `0.0206` |
| 1.7 | Count the orders placed in 2030 and sum their quantities. Then make the sum show `0` instead of NULL. | `0`, `NULL`, `0` |

**Think about**: 1.6 gives two different "average commissions." Which would you put in a report to the
CFO, and how would you label it?

---

## Exercise 2 - GROUP BY and HAVING

**Goal**: Summarise per group, and filter at the right stage.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | Headcount and average salary per `department_id`. Include employees with no department. | 6 rows; the NULL group has 1 employee |
| 2.2 | Number of customers per country, largest first. | 5 rows; India 10, USA 5 |
| 2.3 | Value of each order (any status), but only orders worth more than 1,000. Largest first. | 10 rows; first is order 29 at `2338.20` |
| 2.4 | For each month of 2024: number of orders and number of completed (delivered or shipped) orders. | 12 rows; December has 2 orders, 0 completed |
| 2.5 | Customers who placed more than 2 orders (any status). | 3 rows: customers 1, 2, 3 |
| 2.6 | For each payment method: number of payments and total collected, **excluding refunds**. Highest total first. | 5 rows; card: 13 payments, `13365.65` |
| 2.7 | Find every salary value shared by more than one employee, and list who has it. | 1 row: `48000.00`, Divya and Rahul |

**Think about**: in 2.6, the refund filter could be written in `WHERE` or (with some effort) in `HAVING`.
Why is `WHERE` correct and faster?

---

## Exercise 3 - INNER and OUTER joins

**Goal**: Choose the right join type, and know exactly which rows each one keeps.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Every order with the customer's full name and the order status. | 30 rows |
| 3.2 | The lines of order 13: product name, quantity, unit price, discount and line revenue. | 3 rows; Gaming Laptop X17 is `1619.10` |
| 3.3 | **Every** customer with their number of orders, including customers who never ordered. | 20 rows; three customers have `0` |
| 3.4 | Customers who have never placed an order. Use a `LEFT JOIN`. | 3 rows: Ritu, Carlos, Anjali |
| 3.5 | Products that have never been ordered. | 1 row: Espresso Machine |
| 3.6 | Every department with its headcount, including departments with no employees. | 6 rows; Legal has `0` |
| 3.7 | Every customer, with their **delivered** orders listed next to them. Customers with no delivered orders must still appear (with NULLs). | 26 rows |
| 3.8 | Using a `FULL OUTER JOIN`, list only the mismatches: employees with no department and departments with no employees. | 2 rows: Tanvi and Legal |

**Think about**: 3.7 is the most common LEFT JOIN bug in real code. Write it once with the status filter
in `WHERE` and count the rows (you will get 19). Explain precisely what happened.

---

## Exercise 4 - Self joins, cross joins, non-equi joins and multi-table joins

**Goal**: Join a table to itself, build complete grids, join on ranges, and combine many tables.

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | Every employee with their manager's full name. The CEO has no manager but must appear. | 16 rows |
| 4.2 | Employees who earn more than their own manager. | 1 row: Arjun (72,000) vs Meera (70,000) |
| 4.3 | Every manager with their number of direct reports, most first. | 7 rows; Aarav has 4 |
| 4.4 | Each referred customer next to the customer who referred them. | 7 rows; Amit Kumar referred 2 people |
| 4.5 | Total collected (refunds excluded) for **every** combination of payment method and year (2023, 2024), showing `0` where nothing was collected. | 10 rows; wallet in 2024 is `0` |
| 4.6 | Put each product into a price band using a **lookup table** of bands with min and max prices (build it with `VALUES`), joined with `BETWEEN`. | 20 rows: 2 premium, 10 mid-range, 8 budget |
| 4.7 | A line-level report for completed 2024 orders: order id, date, customer name, sales rep name (or `Online`), product name, category name (or `Uncategorised`) and line revenue. | 17 rows |

**Hints**

- 4.5: build the grid of all methods and all years first, then attach the payments to it.
- 4.7: which joins must be `LEFT` joins? Count the rows with all `INNER` joins and compare.

---

## Exercise 5 - The fan-out trap

**Goal**: Recognise, diagnose and fix the bug that inflates more financial reports than any other.

Finance wants one row per order showing the order's value and the amount paid. A developer wrote:

```sql
SELECT o.order_id,
       SUM(oi.quantity * oi.unit_price * (1 - oi.discount)) AS items_total,
       SUM(p.amount)                                        AS paid_total
FROM   orders o
JOIN   order_items oi ON oi.order_id = o.order_id
LEFT   JOIN payments p ON p.order_id = o.order_id
GROUP  BY o.order_id
ORDER  BY o.order_id;
```

**Tasks**

1. Run it for orders 1, 3 and 13. Compare with the true values: all three orders were paid in full, and
   their values are `1349.00`, `2013.00` and `2156.10`. What do you see?
2. Remove the `GROUP BY` and the aggregates, and look at the raw joined rows for order 3. How many rows
   are there, and why that number?
3. Write a correct version. Each order must show its true value, the net amount paid (refunds count as
   negative) and the balance. Orders with no payments must show `0` paid.
4. Use your correct version to list every order whose payments do not match its value.
5. A colleague suggests "just use `SUM(DISTINCT ...)` and `COUNT(DISTINCT ...)`." Explain when that
   works, when it silently fails, and why it is not a real fix.

**Acceptance criteria**

- Broken query: order 3 shows `4026.0000` and `6039.00`. You can explain both multipliers.
- Fixed query: 30 rows, and order 3 shows `2013.00` / `2013.00` / `0.00`.
- Task 4 returns 7 rows: 2 cancelled, 2 returned (refunded) and 3 unpaid pending orders.

---

## Exercise 6 - Mini-capstone: business reports

**Goal**: Combine everything from this week into reports a business would actually use. Each one has at
least one trap.

**6.1 Sales-rep leaderboard for 2024.** List **every** employee in the Sales department (look it up by
name, not by id), with the number of completed 2024 orders they sold, the revenue, and the commission
earned (revenue times `commission_pct`; NULL means no commission). Reps with no sales appear with zeros.

*Expected*: 5 rows. Meera is first with 2 orders, `2252.05` revenue, `225.21` commission. Karan and Rahul
show zeros.

**6.2 Revenue by category, all time.** For completed orders, show the top-level category, the category,
the number of orders, units sold and revenue. Products directly in a top-level category show that category
in both columns. The uncategorised product appears as `Uncategorised`.

*Expected*: 8 rows. Computers is first with `9753.20`. The revenue column adds up to `18738.25` (the total
from 1.4); if it does not, you have lost or duplicated rows.

**6.3 Customer summary.** Every customer with their country, number of orders (any status), completed
revenue, and net amount paid (all payments, refunds included).

*Expected*: 20 rows. Amit Kumar is first with 4 orders and `3534.05` of both. Michael Davis has paid
`4494.30` against `2156.10` of completed revenue. Work out why before you assume a bug.

**Acceptance criteria**: all three reports match the expected values, and for each one you can name the
trap it contained and how your query avoids it.

# Week 03 Exercises - Practical

Seven exercises. Exercises 1 to 3 are about subqueries and the traps they hide. Exercises 4 to 6 teach
you to structure big queries and combine result sets. Exercise 7 puts it together.

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/).
- **Check your answers in the SQL Lab** (http://localhost:8080 after `.\lab.ps1 up`): every task below
  is auto-checked. Or keep them in `my-answers/week-03.sql` (git-ignored) with `-- @task 2.6` above each
  one and run `.\lab.ps1 check my-answers\week-03.sql`.
- **Revenue** means `SUM(quantity * unit_price * (1 - discount))` for orders whose status is
  `delivered` or `shipped`, exactly as in Week 02.
- The point of this week is *structure*. When a task says "use a CTE" or "use `EXISTS`", the checker
  cannot see that, but an interviewer can. Write it the way the task asks.

---

## Exercise 1 - Subqueries as values and lists

**Goal**: Use a query's result as a single value, as a list and as a table.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | Employees who earn more than the company's average salary. Use a subquery, not a hard-coded number. | 6 rows |
| 1.2 | Every product with its list price and `diff_from_avg`: how far its price is above (or below) the average list price, 2 decimals. | 20 rows; Gaming Laptop X17 is `1488.95`, Wireless Mouse is `-385.05` |
| 1.3 | Products priced above **every** product in the Accessories category (category 4). Write it with `> ALL`, then with `MAX`. | 9 rows |
| 1.4 | Customers who have placed at least one order (any status). Use `IN`. | 17 rows |
| 1.5 | All orders placed by customers who live in India. | 15 rows |
| 1.6 | The most recent order. Do not use `LIMIT`. | 1 row: order 30 |
| 1.7 | The average order value across all orders (any status), rounded to 2 decimals. Calculate each order's value first, in a derived table. | `791.60` (over 30 orders) |

**Think about**: in 1.7, what does `SELECT AVG(quantity * unit_price * (1 - discount)) FROM order_items`
compute, and why is it a different number? In 1.6, what would `ORDER BY order_date DESC LIMIT 1` hide if
two orders shared the latest timestamp?

---

## Exercise 2 - Correlated subqueries, EXISTS and LATERAL

**Goal**: Write subqueries that refer to the outer row, and pick the right tool for "per row" questions.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | Employees who earn more than the average salary **of their own department**. | 5 rows; Tanvi does not appear. Explain why |
| 2.2 | Each customer's most recent order: customer id, order id, date and status. Use a correlated subquery. | 17 rows; customer 8's latest is order 10 |
| 2.3 | Customers who have at least one **delivered** order. Use `EXISTS`. | 13 rows |
| 2.4 | Products that have never been ordered. Use `NOT EXISTS`. | 1 row: Espresso Machine |
| 2.5 | Every employee with `direct_reports`: how many people report directly to them, including 0. Use a scalar subquery in the `SELECT` list. | 16 rows; Aarav has 4, nine employees have 0 |
| 2.6 | Customers who have bought (any status) from **every** sub-category of Electronics (Computers, Mobile Phones, Accessories). Look the sub-categories up; do not hard-code their ids. | 1 row: Neha Gupta |
| 2.7 | The two most expensive products in every category, with the category name. Use `LATERAL`. Categories without products do not appear. | 13 rows; Electronics has only one product |

**Hints**

- 2.6 is "relational division." Rephrase it as a double negative: customers for whom there is **no**
  Electronics sub-category that they have **not** bought from. That is two nested `NOT EXISTS`.
- 2.7: `CROSS JOIN LATERAL (SELECT ... WHERE category_id = c.category_id ORDER BY ... LIMIT 2)`.

---

## Exercise 3 - The NOT IN trap

**Goal**: See the bug that returns an empty result with no error, and fix it three ways.

Before the tasks, run this query, which is meant to find customers who have never referred anyone:

```sql
SELECT customer_id, first_name
FROM   customers
WHERE  customer_id NOT IN (SELECT referred_by_customer_id FROM customers);
```

It returns **0 rows**, although most customers have never referred anyone. Write down why, using the
words TRUE, FALSE and UNKNOWN, before you look at the hint below the table.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Customers who have never referred anyone. Use `NOT EXISTS`. | 14 rows |
| 3.2 | The same, with `NOT IN`, made correct. | 14 rows |
| 3.3 | The same, as a `LEFT JOIN` anti-join. | 14 rows |
| 3.4 | Employees who manage nobody. (Try `NOT IN (SELECT manager_id FROM employees)` first and see what happens.) | 9 rows |
| 3.5 | Departments with no employees. (Same trap: try `NOT IN` first.) | 1 row: Legal |
| 3.6 | Products that have never appeared in a cancelled or returned order. Here `NOT IN` is safe. Explain why. | 16 rows |

**Hint**: `x NOT IN (1, 2, NULL)` means `x <> 1 AND x <> 2 AND x <> NULL`. The last comparison is
UNKNOWN for every `x`, so the whole condition can never be TRUE.

---

## Exercise 4 - Refactor with CTEs

**Goal**: Turn long nested queries into pipelines of named, testable steps.

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | Orders worth more than the average order (any status), largest first. Define the order values once in a CTE and use it twice. | 13 rows; first is order 29 at `2338.20` |
| 4.2 | Rewrite the Week 02 customer summary (Exercise 6.3) as a CTE pipeline: one CTE for order values, one for payments, one for per-customer totals, then the final `SELECT`. Same columns: customer, country, orders, completed revenue, net paid. Highest completed revenue first. | 20 rows; identical to Week 02: Amit Kumar first with 4 orders and `3534.05` |
| 4.3 | Each category's completed revenue and its percentage of the total (1 decimal), highest first. The uncategorised product appears as `Uncategorised`. | 8 rows; Computers is `9753.20` and `52.0` |
| 4.4 | Customers whose completed revenue is above the average of all customers who have completed revenue, highest first. | 7 rows; the average is `1338.45` |

**Think about**: in 4.2, run each CTE on its own (`WITH ... SELECT * FROM order_payments`) to check
it before combining them. That habit is the main practical benefit of CTEs.

---

## Exercise 5 - Recursive CTEs

**Goal**: Walk hierarchies of any depth, and generate rows that do not exist in any table.

| # | Task | Expected |
| --- | --- | --- |
| 5.1 | Warm-up: generate the numbers 1 to 10 with a recursive CTE (no `generate_series`). | 10 rows |
| 5.2 | The full org chart: each employee's `level` (CEO = 1) and `path` from the CEO, such as `Aarav > Priya > Rohan`, sorted by path. | 16 rows; Arjun is level 4: `Aarav > Karan > Meera > Arjun` |
| 5.3 | Everyone who reports to Priya (employee 2), directly or indirectly. Priya herself is not included. | 5 rows |
| 5.4 | Vikram's (employee 5) chain of managers up to the CEO, with `steps_up` (0 for Vikram, 1 for his manager, and so on). | 4 rows: Vikram, Rohan, Priya, Aarav |
| 5.5 | Every category with its full path, such as `Electronics > Computers`. | 8 rows |
| 5.6 | Every manager's total `team_size`: direct **and** indirect reports. Largest first. | 7 rows; Aarav 15, Priya 5, Karan 4 |
| 5.7 | Completed revenue for every month of 2024, showing `0` for months with none. Build the list of months with a recursive CTE. | 12 rows; 4 months are `0`; the total is `6127.55` |

**Hints**

- Every recursive CTE has an **anchor** (the starting rows), `UNION ALL`, and a **recursive member**
  that joins the table to the CTE itself. It stops when an iteration produces no new rows.
- In 5.2, cast the anchor's path to `text` (`first_name::text`). Otherwise PostgreSQL complains that the
  column has type `varchar(50)` in the anchor but a different type overall.
- 5.6: first produce every (manager, subordinate) pair at any depth, then `GROUP BY` the manager.

---

## Exercise 6 - Set operations

**Goal**: Combine and compare whole result sets.

| # | Task | Expected |
| --- | --- | --- |
| 6.1 | Customers who placed orders in **both** 2023 and 2024 (any status). Use `INTERSECT`. | 9 rows |
| 6.2 | Customers who ordered in 2023 but not in 2024 (churned). Use `EXCEPT`. | 1 row: customer 8 |
| 6.3 | Customers who ordered in 2024 but never in 2023 (new). | 7 rows |
| 6.4 | One contact list of every employee and every customer: full `name`, `email` in lower case, and `kind` (`employee` or `customer`). | 36 rows |
| 6.5 | Every city where ShopSphere has a customer or a department office, once each, without NULLs. | 16 rows |
| 6.6 | Orders that have items but no payment at all. | 5 rows: orders 5, 17, 26, 28, 30 |
| 6.7 | Reconciliation: every (product, price) pair charged on an order line that is **not** that product's current list price. | 4 rows |

**Think about**: in 6.4, why is `UNION ALL` correct and `UNION` wasteful? In 6.5, how many rows does
`UNION ALL` return instead, and why?

---

## Exercise 7 - Mini-capstone: first and second orders

**Goal**: Answer a real product-analytics question ("do customers come back, and how fast?") using
`LATERAL`, CTEs and conditional aggregation. All orders count here, whatever their status.

| # | Task | Expected |
| --- | --- | --- |
| 7.1 | Every customer who has ordered, with `first_order` and `second_order` dates (NULL if there is no second order) and `days_to_second`. Use `LATERAL`. | 17 rows; Amit Kumar came back after 53 days; 8 customers have no second order |
| 7.2 | Group customers into cohorts by the quarter of their first order (`2023-Q1` format). For each cohort: `customers`, `repeat_customers` (more than one order) and `repeat_pct` (1 decimal). Sorted by cohort. | 8 rows; every 2024 cohort has a repeat rate of `0.0` |
| 7.3 | Over customers who did come back: how many, the average days to the second order (1 decimal) and the fastest return. | `9`, `287.6`, `53` |

**Think about**: 7.2 says no 2024 customer has come back yet. Is that bad news, or is something about
the data window making young cohorts look worse? (This is the most common mistake in cohort analysis.)

**Acceptance criteria**: all tasks match, and for 7.1 you can explain why the second `LATERAL` must be
a `LEFT JOIN LATERAL ... ON TRUE`.

---

When you are done, work through [../04-conceptual-practice.md](../04-conceptual-practice.md) and then
[../interview-questions.md](../interview-questions.md).

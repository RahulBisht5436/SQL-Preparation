# Week 01 Exercises - Practical

Six exercises, in order of difficulty. Do them in order; later ones assume earlier ones.

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/). Ten minutes of being stuck teaches more
  than reading the answer first.
- Every task lists the **expected row count** (and sometimes key values). That is your self-check: if
  your count differs, your query is wrong, or it answers a slightly different question. Find out which.
- **Check your answers in the SQL Lab** (http://localhost:8080 after `.\lab.ps1 up`): pick the task,
  write your query, press **Check answer**. Every task in Exercises 1-4 and 6 is auto-checked. Exercise 5
  changes data, so verify it against its acceptance criteria using **Run**.
- Prefer your own editor? Write your answers in `my-answers/week-01.sql` (git-ignored) with
  `-- @task 2.5` above each one, and grade the whole file with `.\lab.ps1 check my-answers\week-01.sql`.
- Unless a task says otherwise, sort the output so it is deterministic.

**Setup**: the SQL Lab must be running. See [../../index/getting-started.md](../../index/getting-started.md).
Look at the diagram in [../../datasets/README.md](../../datasets/README.md) before you start.

---

## Exercise 1 - First queries: choosing columns

**Goal**: Get comfortable with `SELECT`, expressions, aliases and `DISTINCT`.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | Show every column and every row of `departments`. | 6 rows |
| 1.2 | Show each employee's first name, last name, job title and salary. | 16 rows |
| 1.3 | Show each employee's full name as one column called `full_name`, their job title, their salary as `annual_salary`, and `monthly_salary` rounded to 2 decimals. | 16 rows; Aarav's monthly salary is `20833.33` |
| 1.4 | List each country the store has customers in, once. | 5 rows |
| 1.5 | List every distinct (country, city) combination, sorted by country then city. | 18 rows |
| 1.6 | For every product, show name, price, cost, `margin` (price minus cost) and `margin_pct` (margin as a percentage of price, 1 decimal). Highest percentage first. | 20 rows; first is *SQL Performance Explained* at `69.2` |

**Think about**: why does 1.5 return 18 rows when there are only 16 distinct non-NULL cities? What did
`DISTINCT` do with the NULL cities?

---

## Exercise 2 - Filtering rows with WHERE

**Goal**: Write correct predicates, including the two classic traps: `AND`/`OR` precedence and
timestamp ranges.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | Engineering employees (department 2) earning more than 90,000. | 3 rows |
| 2.2 | Orders whose status is `shipped` or `delivered`. Use `IN`. | 22 rows |
| 2.3 | Products priced from 100 to 500, inclusive. | 6 rows |
| 2.4 | Customers with a Gmail address. Your query must also catch `Neha.Gupta@Gmail.com`. | 15 rows |
| 2.5 | All orders placed in calendar year 2024. Do **not** use `BETWEEN`. | 16 rows, including order 30 |
| 2.6 | Indian customers who live in Mumbai or Delhi. | 3 rows |
| 2.7 | Employees whose job title contains the word `Engineer` and who were hired on or after 1 January 2020. | 4 rows |

**Stretch**: rewrite 2.5 with `BETWEEN '2024-01-01' AND '2024-12-31'` and explain precisely which order
disappears and why.

---

## Exercise 3 - NULL and three-valued logic

**Goal**: Make NULL behaviour predictable instead of surprising.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Customers who have no city recorded. | 2 rows |
| 3.2 | Employees who are not assigned to a department. | 1 row (Tanvi) |
| 3.3 | Customers who do **not** live in Mumbai, *including* those whose city is unknown. Write it two different ways. | 18 rows |
| 3.4 | Every customer with their city, showing `Unknown` instead of NULL. | 20 rows |
| 3.5 | Each employee's total compensation: `salary * (1 + commission_pct)`, treating a missing commission as 0. Highest first. | 16 rows, no NULLs; Karan is `157500.0000` |
| 3.6 | **Predict before running.** How many rows does each return? (a) `WHERE commission_pct <> 0.10` (b) `WHERE NOT (commission_pct = 0.10)` (c) `WHERE commission_pct IS DISTINCT FROM 0.10` | Write your three predictions down first |
| 3.7 | Orders placed online (orders with no sales rep). | 9 rows |
| 3.8 | For the lines of order 3, show `line_value` and `value_per_unit`, written so that a quantity of 0 would give NULL instead of a division-by-zero error. | 3 rows |

**Think about**: in 3.3, the naive `WHERE city <> 'Mumbai'` returns 16 rows. Write down which two
customers are missing and why, using the words TRUE, FALSE and UNKNOWN.

---

## Exercise 4 - Sorting, CASE and built-in functions

**Goal**: Produce deterministic, presentable output.

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | The 5 highest-paid employees. Make the result deterministic even if salaries tie. | 5 rows: ids 1, 2, 7, 3, 14 |
| 4.2 | All products sorted by category id with uncategorised products **first**, then most expensive first within each category. | 20 rows; first row is *Smart Watch Fit* |
| 4.3 | Label each product `premium` (1000 or more), `mid-range` (100 to 999.99) or `budget` (below 100) in a column called `price_band`. | 20 rows: 2 premium, 10 mid-range, 8 budget |
| 4.4 | For each customer show `display_name` as `KUMAR, Amit`, the email in lower case, and the email domain (the part after `@`). Sort by domain. | 20 rows; 4 distinct domains |
| 4.5 | For every order show the date (no time), the year, the month number, the weekday name and the first day of its month. | 30 rows; order 30 is a Tuesday |
| 4.6 | Each employee's completed years of service as of `2025-01-01`. Longest first. | 16 rows; Aarav has 9, Tanvi has 0 |
| 4.7 | Page 2 of the product catalogue, 5 products per page, sorted by name. | 5 rows, starting with *Gaming Laptop X17* |

**Think about**: why does 4.6 use a fixed date instead of `CURRENT_DATE`? What would happen to your
"expected results" next year?

---

## Exercise 5 - Changing data safely: DDL, DML and transactions

**Goal**: Create a table with real constraints, change data, and build the habit of checking before
committing.

ShopSphere wants product reviews. Requirements:

- Each review has a generated id, the product, the customer, a rating from 1 to 5 (required), optional
  text, and a creation timestamp that defaults to now.
- A customer can review a given product **at most once**.
- A review must refer to a real product and a real customer.

**Tasks**

1. Write the `CREATE TABLE product_reviews` statement. Name the uniqueness constraint
   `uq_review_per_customer`.
2. Insert these four reviews **in one statement** and return the generated ids:
   product 1 by customer 1, rating 5, "Light, fast, great battery"; product 4 by customer 2, rating 4,
   no text; product 11 by customer 6, rating 2, "Stopped working after a month"; product 16 by customer 1,
   rating 1, "Too advanced for me".
3. Write five `INSERT`s that each fail for a **different** reason: bad rating, non-existent product,
   duplicate review, missing rating, and supplying your own `review_id`. Read every error message.
4. ShopSphere considers a 10% price rise on Accessories (category 4). First count how many products
   would change. Then, inside a transaction, apply the change, look at the new prices, and **roll back**.
   Prove the prices are unchanged.
5. Change the text of customer 2's review of product 4. Then delete all reviews rated below 3, but
   preview the rows with a `SELECT` before you delete them.
6. Drop the table.

**Acceptance criteria**

- Each of the five bad inserts fails with a different constraint or rule named in the error.
- After the rollback in step 4, Wireless Mouse is still `25.00`.
- After step 5, exactly 2 reviews remain.

---

## Exercise 6 - Debug six broken queries

**Goal**: Diagnose, don't guess. This is the exercise that most resembles real work.

For each query: run it, describe the **symptom** (error or wrong result), write the **root cause in one
sentence**, then fix it.

**A.** "Employees earning more than 1.5 million a year." *(fixed version returns 3 rows)*

```sql
SELECT first_name, salary * 12 AS annual_salary
FROM   employees
WHERE  annual_salary > 1500000;
```

**B.** "Customers in the UK." *(fixed version returns 3 rows)*

```sql
SELECT customer_id, first_name, city
FROM   customers
WHERE  country = "UK";
```

**C.** "Employees who earn no commission." *(fixed version returns 12 rows)*

```sql
SELECT employee_id, first_name, job_title
FROM   employees
WHERE  commission_pct = NULL;
```

**D.** "Indian customers who live in Mumbai or London." *(fixed version returns 2 rows)*

```sql
SELECT customer_id, first_name, city, country
FROM   customers
WHERE  country = 'India' AND city = 'Mumbai' OR city = 'London';
```

**E.** "Each product's stock as a percentage of the 300-unit shelf capacity." *(fixed version: Wireless
Mouse 100.0, USB-C Hub 66.7)*

```sql
SELECT name, stock_qty, stock_qty / 300 * 100 AS pct_of_capacity
FROM   products;
```

**F.** "All orders placed in December 2024." *(fixed version returns 2 rows)*

```sql
SELECT order_id, order_date
FROM   orders
WHERE  order_date BETWEEN '2024-12-01' AND '2024-12-31';
```

**Acceptance criteria**: for each query you have written the symptom, the root cause and the fix.
Compare against [../solutions/exercise-06/explanation.md](../solutions/exercise-06/explanation.md).

---

When you are done, work through [../04-conceptual-practice.md](../04-conceptual-practice.md) and then
[../interview-questions.md](../interview-questions.md).

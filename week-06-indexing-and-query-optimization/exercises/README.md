# Week 06 Exercises - Practical

Seven exercises. Exercise 1 audits the indexes ShopSphere already has. Exercises 2 and 3 read plans and
design indexes on a **million-row** dataset, where the difference between a good and a bad plan is
100x, not 0.1 ms. Exercise 4 rewrites predicates so they can use an index, Exercise 5 replaces OFFSET
with keyset pagination, Exercise 6 shows what happens when the planner's statistics are wrong, and
Exercise 7 tunes two slow pages end to end.

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/).
- **Build the large dataset first.** ShopSphere's 20 customers fit in one page, so every plan is a
  sequential scan and every query takes 0.1 ms. This week also uses the `perf` schema: 100,000
  customers, 1,000,000 orders and 2,000,000 order lines, generated deterministically (the same data on
  every machine). Build it once, in about 10 seconds:

  ```powershell
  .\lab.ps1 bigdata      # Windows
  ./lab.sh bigdata       # macOS / Linux
  ```

  It takes about 280 MB, survives **Reset database** (which rebuilds `public` only), and can be rebuilt
  at any time with the same command, which also removes every index you added to it. Remove it with
  `DROP SCHEMA perf CASCADE;`.
- **Two kinds of task.** Tasks with a value in the *Expected* column are **auto-checked** in the
  [SQL Lab](../../lab/README.md): paste the query and press **Check**, or keep them in
  `my-answers/week-06.sql` (git-ignored) with `-- @task 4.2` above each one and run
  `.\lab.ps1 check my-answers\week-06.sql`. The checker compares *results*, and a slow query returns
  the same rows as a fast one, so the graded tasks run on ShopSphere and the solution explains the
  shape that makes each one fast. Everything on `perf` is measured, not graded: run it with
  `EXPLAIN (ANALYZE, BUFFERS)` and compare with the numbers in the solutions.
- **Timings vary by machine.** Compare plan shapes, row counts and buffers (pages read), which are
  stable, rather than milliseconds. Run a query twice: the first run may read from disk ("read="), the
  second from cache ("hit=").
- **The lab's limits apply.** A statement is cancelled after 10 seconds, and `EXPLAIN ANALYZE` runs
  the statement for real, so wrap anything that writes in `BEGIN; ... ROLLBACK;`.
- **Some statements cannot run in the lab's Run button**, which sends a script as one transaction:
  `CREATE INDEX CONCURRENTLY`, `REINDEX ... CONCURRENTLY` and `VACUUM`. Run them on their own, or with
  `psql` as the learner:
  `docker exec -i sql-practice-db psql -U learner -d sql_practice`.

---

## Exercise 1 - The indexes you already have

**Goal**: Find out, from the system catalog, which indexes exist and which are missing.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | Every index on a table in the `public` schema: `tablename`, `indexname` and its definition (`indexdef`). Use `pg_indexes`. | 21 rows |
| 1.2 | Foreign-key columns in `public` that have **no index starting with that column**: `table_name`, `column_name`, `referenced_table`. | 2 rows: `categories.parent_category_id`, `customers.referred_by_customer_id` |
| 1.3 | Indexes in `public` that do **not** back a primary-key, unique or exclusion constraint (they exist purely for speed): `table_name`, `index_name`. | 7 rows, all named `idx_*` |
| 1.4 | On `perf`: the row count, table size and index size of each table, the indexes it starts with, the distribution of `orders.status`, and the five customers with the most orders. | Not auto-checked; compare with the solution |

**Think about**: PostgreSQL creates an index for every primary key and unique constraint, but never
for a foreign key. Which operations get slow when a foreign-key column has no index? (Hint: it is not
only `SELECT`.)

**Hints**: `pg_constraint` (`contype = 'f'`, `conkey`, `confrelid`) and `pg_index` (`indkey`,
`indrelid`). `indkey[0]` is an index's first column.

---

## Exercise 2 - Read plans

**Goal**: Read an execution plan and say why the planner chose it.

Run every query with `EXPLAIN (ANALYZE, BUFFERS)` on a freshly built `perf` schema (before
Exercise 3 adds indexes). For each one, write down the scan type, the estimated rows against the
actual rows, the buffers, and **why** this is the plan you get.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | `SELECT * FROM perf.orders WHERE order_id = 123456;` | Not auto-checked |
| 2.2 | `SELECT * FROM perf.orders WHERE customer_id = 50000;` (no index on `customer_id` yet). Compare estimated and actual rows. | Not auto-checked |
| 2.3 | `SELECT * FROM perf.orders WHERE order_id BETWEEN 1000 AND 1100;` | Not auto-checked |
| 2.4 | `SELECT * FROM perf.orders ORDER BY order_date DESC LIMIT 10;` What is a "top-N heapsort"? | Not auto-checked |
| 2.5 | Orders per city: join `perf.orders` to `perf.customers` and `GROUP BY city`. Which table is hashed, and what are the Partial and Finalize nodes? | Not auto-checked |
| 2.6 | On ShopSphere: `SELECT * FROM orders WHERE customer_id = 1;` straight after a reset, then again after `ANALYZE orders;`. Why does the plan change? | Not auto-checked |
| 2.7 | Get the plan for an `UPDATE` without changing any data, two different ways. | Not auto-checked |

**Think about**: in 2.2 the planner reads 8,300 pages to return 6 rows. Is that a bad plan, given the
indexes it has? What would make it better?

---

## Exercise 3 - Index design for a workload

**Goal**: Design the smallest set of indexes that makes a given workload fast, and measure what each
one costs.

ShopSphere's busiest queries, all on `perf`:

- **Q1** "My orders": a customer's 20 most recent orders (`order_id`, `order_date`, `status`). Runs on
  every page view. Test it with customer `4242` (30 orders) **and** customer `1` (21,581 orders).
- **Q2** The fulfilment queue: the 50 oldest `pending` orders. Pending orders are 0.5% of the table.
- **Q3** Orders per day for the first week of December 2024.
- **Q4** An account dashboard: one customer's order count per `status`.
- **Q5** "Which orders contain product 777?", which also runs whenever a product is deleted.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Write each query and record its plan, buffers and time with no extra indexes. | Not auto-checked |
| 3.2 | Index Q1. Try an index on `customer_id` alone first, with both test customers. Then find a better one. What happens with the columns in the other order? | Not auto-checked |
| 3.3 | Index Q2 with an index that contains only the rows the queue needs. Compare its size with an index on all statuses. | Not auto-checked |
| 3.4 | Index Q3 with an index that is **under 100 kB**. Why does it work on this table, and on which tables would it not? | Not auto-checked |
| 3.5 | Make Q4 an **index-only scan** without adding a second index that starts with `customer_id`. | Not auto-checked |
| 3.6 | Index Q5. | Not auto-checked |
| 3.7 | List the indexes you built with their size and number of scans, and measure the write cost: the time to insert 100,000 orders with and without your indexes (in a rolled-back transaction). | Not auto-checked |

**Acceptance criteria**

- Q1 reads fewer than 20 buffers and takes under 1 ms for **both** customers.
- Q2 uses an index of about 128 kB.
- Q4's plan says `Index Only Scan` with `Heap Fetches` at or near 0.
- You can say, for each index, which queries it serves and what it costs on every insert.

**Hints**: look up multicolumn indexes and their column order, partial indexes (`WHERE`), BRIN indexes
and `pg_stats.correlation`, `INCLUDE`, and the visibility map (`VACUUM`).

---

## Exercise 4 - Make the predicate SARGable

**Goal**: Write `WHERE` clauses that an index can serve. A predicate is **SARGable** when the indexed
column stands alone on one side of the comparison.

**Part A: on ShopSphere** (auto-checked). Write each query so that it *could* use an index on the
column it filters, even where the table is too small for the planner to bother.

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | Orders placed in March 2024: `order_id`, `order_date`. Do not apply a function to `order_date`. | 2 rows: `18`, `19` |
| 4.2 | Orders placed in December 2024: `order_id`, `order_date`. (`order_date` is a timestamp. Check your answer against the data.) | 2 rows: `29`, `30` |
| 4.3 | The customer who signs in as `neha.gupta@gmail.com`, whatever capitalisation was stored: `customer_id`, `email`. | 1 row: customer `2` |
| 4.4 | Orders handled by employee `9` **or** placed by customer `3`: `order_id`, `customer_id`, `employee_id`. | 8 rows |
| 4.5 | Products whose `name` contains `Pro` anywhere (case-sensitive): `product_id`, `name`. | 3 rows: `1`, `18`, `20` |

**Part B: on perf** (not auto-checked). For each pattern, measure the slow form, fix it, and measure
again.

| # | Task | Expected |
| --- | --- | --- |
| 4.6 | Orders on 2024-06-15 written as `order_date::date = ...`, and orders in June 2024 written with `EXTRACT`. Add an index on `order_date` and rewrite both. | Not auto-checked |
| 4.7 | `SELECT * FROM perf.orders WHERE order_id = 123456.0;` Why does it ignore the primary key? Where would this come from in a real application? | Not auto-checked |
| 4.8 | Find the customer whose email is `user4000@example.com` in any capitalisation, using an index. | Not auto-checked |
| 4.9 | Customers whose email contains `4000` anywhere, using an index. | Not auto-checked |
| 4.10 | `customer_id = 4242 OR order_date >= '2024-12-31 23:00'`: when does the `OR` use indexes, and when does it fall back to a sequential scan? | Not auto-checked |

**Hints**: 4.2 is a classic bug as much as a performance problem. For 4.8, an index can be built on an
expression. For 4.9, look up the `pg_trgm` extension; the learner can install it with
`CREATE SCHEMA IF NOT EXISTS extensions; CREATE EXTENSION IF NOT EXISTS pg_trgm SCHEMA extensions;`
(its operator class is then `extensions.gin_trgm_ops`).

---

## Exercise 5 - Pagination: OFFSET versus keyset

**Goal**: Page through a large result set at constant cost.

ShopSphere's order list shows orders newest first, 5 per page, sorted by `order_date DESC, order_id DESC`
(`order_id` breaks ties, so the order is deterministic). Do **not** use `OFFSET`.

| # | Task | Expected |
| --- | --- | --- |
| 5.1 | Page 1: `order_id`, `order_date`, `customer_id`, `status` of the 5 newest orders. | 5 rows: `30`, `29`, `28`, `27`, `26` |
| 5.2 | The next page: the 5 orders that come after the last row of page 1 (order `26`, placed `2024-09-02 11:45`), using only that row's sort key. | 5 rows: `25` down to `21` |
| 5.3 | The previous page: you are on a page whose first row is order `15` (`2024-01-08 11:11`). Show the 5 orders before it, still newest first. | 5 rows: `20` down to `16` |
| 5.4 | Which index supports this pagination? What changes if one column is sorted `DESC` and the other `ASC`? | Not auto-checked |
| 5.5 | On `perf.orders`, newest first by `order_id`, 20 per page: measure page 1 and page 10,001 with `OFFSET`, then page 10,001 with keyset (the previous page ended at order `800001`). Prove they return the same rows. | Not auto-checked |

**Think about**: what does a user see with `OFFSET` pagination if a new order arrives while they are
on page 3? What can keyset pagination *not* do?

**Hints**: PostgreSQL compares row values: `(a, b) < (x, y)`.

---

## Exercise 6 - When the planner guesses wrong

**Goal**: Find a misestimate in a plan, explain where it comes from, and fix the statistics.

All on `perf`. Compare the estimated `rows=` with the actual `rows=` on every node.

| # | Task | Expected |
| --- | --- | --- |
| 6.1 | Count London customers in the UK (`city = 'London' AND country = 'UK'`), and group customers by `city, country`. How far off are the estimates, and why? Fix them without changing the queries, and show the effect on a join from those customers to their orders. | Not auto-checked |
| 6.2 | Compare the estimated rows for `customer_id = 1` and `customer_id = 50000`. Where does the planner get these numbers? Compare `n_distinct` in `pg_stats` with the real number of distinct customers, and see what a larger statistics target changes. | Not auto-checked |
| 6.3 | In a transaction that you roll back, insert 200,000 `pending` orders with one line each, then run a query that joins pending orders to their lines and products. Read the estimate, run `ANALYZE`, and compare the plans **and** the times. | Not auto-checked |

**Acceptance criteria**

- After your fix for 6.1, the London estimate is within 10% of the actual 4,687 rows and the group
  estimate is 12.
- You can explain why the plan in 6.3 changes after `ANALYZE`, and why the faster plan on your laptop
  is not necessarily the safer plan in production.
- `perf` is left with correct statistics (run `ANALYZE` after the rollback; see the solution for why).

**Hints**: `CREATE STATISTICS`, `pg_stats`, `pg_stats_ext`, `ALTER TABLE ... SET STATISTICS`.

---

## Exercise 7 - Mini-capstone: tune ShopSphere's slow pages

**Goal**: Fix the two pages users complain about, then clean up the index set.

The application builds the **order history** page with one query for a customer's orders and then one
query per order for its lines, and the **admin customer list** with one query for the customers and
one `COUNT` per customer. With 20 customers this is invisible. With 100,000 it is the slowest page in
the product.

| # | Task | Expected |
| --- | --- | --- |
| 7.1 | The order history of customer `1` in **one** query, newest first: `order_id`, `order_date`, `status`, `line_count` (order lines), `item_count` (total quantity) and `order_value` (`quantity * unit_price * (1 - discount)`, rounded to 2 decimals). An order without lines shows `0` and `0.00`. | 4 rows; order `25` has 1 item worth `1804.05` |
| 7.2 | The admin list in **one** query: every customer with `customer_id`, `first_name`, `last_name`, `order_count` and `last_order_date`, including customers who never ordered. | 20 rows; customers `18`, `19`, `20` have `0` orders |
| 7.3 | On `perf`, build customer 1's history page **20 orders at a time** (21,581 orders in total). Compare "paginate, then join the lines" with "join and aggregate everything, then `LIMIT 20`". | Not auto-checked |
| 7.4 | Index review on `perf`: write a query that finds **redundant** indexes (another index on the same table starts with the same columns), and one that lists indexes by number of scans. Test it by adding an index on `orders (customer_id)`. Which of the zero-scan indexes must you keep? | Not auto-checked |
| 7.5 | Compare each `perf` table's size with the size of its indexes. If you ran the rolled-back inserts in Exercises 3 and 6, find the index that has grown and shrink it without blocking writes. | Not auto-checked |

**Acceptance criteria for 7.3-7.5**

- Your history page reads fewer than 200 buffers and runs in a few milliseconds.
- The redundant-index query reports your extra index and nothing that enforces a constraint.
- You can explain why `idx_scan = 0` is not, on its own, enough evidence to drop an index.

**Think about**: in production you would start from `pg_stat_statements`, which ranks every query by
total time. Which query would top that list before your fix: the one that takes 150 ms, or the one
that takes 0.2 ms and runs 21,581 times per page view? (The extension needs a superuser and a server
restart, so the explanation shows how to use it rather than the lab.)

---

When you are done, work through [../04-conceptual-practice.md](../04-conceptual-practice.md) and then
[../interview-questions.md](../interview-questions.md).

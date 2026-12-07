# Week 08 Exercises - Practical

Seven exercises. Exercises 1 and 2 put logic in the database: views, materialised views, functions,
procedures and triggers, with what each one costs. Exercises 3 and 4 secure it: least-privilege roles,
SQL injection in dynamic SQL, and row-level security for a multi-tenant marketplace. Exercise 5
partitions a million-row table, Exercise 6 backs a schema up, restores it and finds the queries worth
fixing, and Exercise 7 is the capstone: a production-shaped marketplace database with its architecture
decision record.

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/).
- **Build the practice schema first.** This week runs on `mkt`, a small marketplace: 3 sellers,
  8 customers, 12 listings and 30,000 orders. Build it from the repository root:

  ```powershell
  Get-Content week-08-production-sql-and-architecture/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
  ```

  ```bash
  docker exec -i sql-practice-db psql -U learner -d sql_practice < week-08-production-sql-and-architecture/setup.sql
  ```

  It ends by printing `mkt ready | 30000 | 58075000.00`. **Rebuild it before every exercise**: the
  exercises add triggers, grants and policies that change how later ones behave. `setup.sql` is a full
  reset: it also drops this week's extra schemas (`mkt_reporting`, `mkt_recovery`, `mkt_live`) and
  restores the default privileges that Exercise 3 changes. **Reset database** does not touch `mkt`.
- **A terminal session.** Most tasks create objects, switch roles and time statements, so work in a
  learner session rather than the lab's editor (whose **Run** wraps everything in one transaction):

  ```powershell
  .\lab.ps1 session      # Windows
  ./lab.sh session       # macOS / Linux
  ```

  Use `\timing on` to time statements and `\x` for wide rows.
- **Practice roles.** The lab has two roles that cannot log in: `shop_app` (the web application) and
  `shop_analyst` (the reporting team). Your learner is a member of both, so `SET ROLE shop_app` lets you
  act as the application and `RESET ROLE` brings you back. They start with no privileges on anything:
  everything they can do, you granted. Check with `SELECT current_user;` when in doubt.
- **Extra data for Exercise 5.** Partitioning needs volume. Exercise 5 uses Week 06's `perf` schema
  (1,000,000 orders); build it once with `.\lab.ps1 bigdata` (or `./lab.sh bigdata`), about a minute.
- **Terminal tools for Exercise 6.** `pg_dump`, `pg_restore` and `pgbench` run inside the database
  container, so nothing needs installing. `pg_stat_statements` must be loaded when the server starts;
  if `SELECT * FROM extensions.pg_stat_statements LIMIT 1` fails, run `.\lab.ps1 up` (or `./lab.sh up`)
  once to recreate the database container with it. Your data is kept.
- **Two kinds of task.** Tasks with a value in the *Expected* column are **auto-checked** in the
  [SQL Lab](../../lab/README.md), on ShopSphere: paste the query and press **Check**, or keep them in
  `my-answers/week-08.sql` with `-- @task 1.1` above each one and run
  `.\lab.ps1 check my-answers\week-08.sql`. Everything else changes the database, depends on timing or
  needs several roles, so it has acceptance criteria instead.

---

## Exercise 1 - Views and materialised views

**Goal**: Use a view as an interface, know what it pins down, and use a materialised view without
serving stale or blocked dashboards.

**Part A: on ShopSphere** (auto-checked). The queries behind two views.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | Monthly revenue for 2024 (`delivered` and `shipped` orders): `month` (a date), `orders` and `revenue` (`quantity * unit_price * (1 - discount)`, rounded to 2 decimals). Sort by month. | 8 rows, from `2024-01-01` (`2`, `572.20`) to `2024-10-01` (`1`, `899.00`) |
| 1.2 | A directory for the support team, without personal data it does not need: `customer_id`, `display_name` (first name, space, last initial and a full stop), `country` and `email_masked` (first letter of the email, `***`, then the domain from `@`, in lower case). Sort by `customer_id`. Then create it as the view `public.support_customer_directory`. | 20 rows; customer `2` is `Neha G.`, `n***@gmail.com` |

**Part B: in `mkt`.**

| # | Task | Expected |
| --- | --- | --- |
| 1.3 | Create `mkt.order_details` (order, date, seller name, listing title, qty, amount, status). Then try: changing the type of `orders.amount` to `numeric(14,2)`; dropping `mkt.listings`; adding a column to `mkt.orders` and listing the view's columns. Write the query that lists every view depending on `mkt.orders`. | Not auto-checked |
| 1.4 | Create `mkt.in_stock_listings` (active listings with stock above 0). Update a listing's stock to `0` through it. Where did the row go? Make the view refuse such updates. | Not auto-checked |
| 1.5 | Create the materialised view `mkt.seller_monthly_sales` (seller, month in UTC, orders, units, revenue; delivered orders). Compare the plan of a query on it with the same query on `mkt.orders`. Insert a delivered order for seller 1 in December 2024: when does the view show it? | Not auto-checked |
| 1.6 | Make the view refreshable without blocking readers. Show, with two sessions, what a plain refresh does to a dashboard query running at the same time, and what the non-blocking one does. | Not auto-checked |

**Acceptance criteria for Part B**

- You can quote the error for each change in 1.3 and say how a migration handles it.
- In 1.4 the update through the plain view succeeds and the row disappears from the view; after your
  fix the same update fails with `new row violates check option`.
- In 1.5 you have buffer counts for both plans, and the order count for seller 1 in December goes from
  `708` to `709` only after a refresh.
- In 1.6 you have seen the `HINT` that the non-blocking refresh needs, and timed the blocked `SELECT`.

**Hints**: `pg_depend`, `pg_rewrite`, `WITH LOCAL CHECK OPTION`, `REFRESH MATERIALIZED VIEW CONCURRENTLY`.

---

## Exercise 2 - Functions, procedures and triggers

**Goal**: Put a rule in the database when it belongs there, and measure what it costs.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | Write `mkt.seller_payout(seller, from, to)`: the delivered order amount less the seller's commission, for a half-open date range, rounded to 2 decimals; `0` for a seller with no orders. Choose its language and volatility. | Not auto-checked |
| 2.2 | Compute the net amount of all 30,000 orders four ways and time each: an inline expression; a `LANGUAGE sql` function; a `LANGUAGE plpgsql` function; a plpgsql function that looks up the commission rate itself. Look at the plan of the SQL function version with `EXPLAIN (VERBOSE)`. | Not auto-checked |
| 2.3 | An audit trail for `mkt.listings`: one generic trigger function that records the table, operation, primary key, old and new row as JSON and who did it, in `mkt.audit_log`. Updates that change nothing are not recorded. Roles that change listings must not be able to edit the trail. | Not auto-checked |
| 2.4 | Keep `listings.updated_at` correct whatever code updates a listing, without a second write. | Not auto-checked |
| 2.5 | Time `UPDATE mkt.orders SET amount = amount + 0.01` (rolled back) with no trigger, with your row-level audit trigger, and with a statement-level trigger using transition tables. | Not auto-checked |
| 2.6 | Write a procedure `mkt.archive_orders(status, before, batch)` that moves matching orders to `mkt.orders_archive` in batches, committing after each. Archive cancelled orders before `2024-07-01`. Then try to commit from a function. | Not auto-checked |

**Acceptance criteria**

- 2.1: `seller_payout(1, '2024-03-01', '2024-04-01')` returns `2319410.16`; an unknown seller returns `0`.
- 2.2: a timing table, and you can explain why the SQL function costs nothing and the lookup version
  costs about 10 times more.
- 2.3: an update, a no-op update, an insert and a delete leave exactly 3 audit rows; `changed_by` names
  the session user, not the function's owner.
- 2.5: a timing table, and an explanation of when a statement-level trigger is (and is not) faster.
- 2.6: 748 orders archived in two batches, 752 cancelled orders left; you can name the three situations
  in which `COMMIT` inside a procedure fails.

**Hints**: `STABLE`, `IMMUTABLE`, `SECURITY DEFINER`, `SET search_path`, `TG_ARGV`, `to_jsonb(OLD)`,
`REFERENCING OLD TABLE AS ... NEW TABLE AS ...`, `FOR UPDATE SKIP LOCKED`. Run the `CALL` in 2.6 from a
terminal session, on its own: inside `BEGIN`, or in the lab editor's multi-statement **Run**, it cannot
commit.

---

## Exercise 3 - Roles, least privilege and SQL injection

**Goal**: Give each role exactly what it needs, prove it cannot do more, and close the injection hole
that a privileged function opens.

**Part A: on ShopSphere** (auto-checked). Audit what exists.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Every role except PostgreSQL's predefined `pg_*` roles: `rolname`, `can_login`, `is_superuser` and `member_of` (an array of the roles it belongs to, sorted). Sort by `rolname`. | 4 rows; `learner` is a member of `{shop_analyst,shop_app}` |
| 3.2 | For every table, view and materialised view in `public`: `table_name`, `owner`, `analyst_can_read` (can `shop_analyst` `SELECT` it?) and `app_can_insert` (can `shop_app` `INSERT` into it?). Sort by `table_name`. | 9 rows, owned by `learner`; both privilege columns `false` everywhere |

**Part B: in `mkt`.**

| # | Task | Expected |
| --- | --- | --- |
| 3.3 | Grant `shop_app` what the shop needs: read listings, customers and orders; read sellers **except their bank details**; place orders; change an order's status (but not its amount); change a listing's price, stock and visibility. Prove each limit as `shop_app`. | Not auto-checked |
| 3.4 | Give `shop_analyst` an orders report (order, date, seller, listing, customer city, qty, amount, status) without any access to `mkt` itself. | Not auto-checked |
| 3.5 | Make every future view in the reporting schema readable by analysts without a grant per view, and stop new functions from being executable by everyone. | Not auto-checked |
| 3.6 | A `SECURITY DEFINER` search function for analysts builds its query by concatenation: `... WHERE title ILIKE '%<term>%' ORDER BY <sort>`. As `shop_analyst`, use it to read every seller's bank account. Then show how a function that uses plain `EXECUTE` lets an attacker change data. Rewrite the search so the attack returns nothing. | Not auto-checked |
| 3.7 | Write the query that lists, for each function in the reporting schema, whether it is `SECURITY DEFINER`, its settings, and who may execute it. Then the audit query every database should run: definer functions that anyone may call, or that do not pin `search_path`. | Not auto-checked |

**Acceptance criteria for Part B**

- As `shop_app`: `SELECT *` from sellers, `UPDATE ... SET amount`, `DELETE` and `CREATE TABLE` in `mkt`
  all fail with `permission denied`; the allowed operations succeed.
- As `shop_analyst`: the report returns `30000` orders worth `58075000.00`, and `mkt.customers` gives
  `permission denied for schema mkt`.
- In 3.6 the attack returns all three IBANs through the unsafe function and 0 rows through yours; an
  injected sort column is rejected; searching for `%` matches no title.
- You can explain why restricting `EXECUTE` limits who can attack a vulnerable function but does not
  fix it.

**Hints**: column-level `GRANT SELECT (col, ...)`, `has_table_privilege`, `ALTER DEFAULT PRIVILEGES`,
`format('%I')`, `EXECUTE ... USING`, `pg_proc.prosecdef`, `pg_proc.proconfig`. Keep the attack inside
this lab: every demo that changes data must restore it.

---

## Exercise 4 - Row-level security for a multi-tenant marketplace

**Goal**: Make it impossible for one seller to see or change another seller's data, even when the
application forgets a `WHERE` clause.

**Part A: on ShopSphere** (auto-checked). A hierarchical access rule, written as a query first.

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | A manager sees the orders handled by themselves and everyone who reports to them, directly or indirectly. For Karan Malhotra (employee `7`): `order_id`, `employee_id`, `handled_by` (first and last name) and `status`. Sort by `order_id`. | 21 rows |

**Part B: in `mkt`, as `shop_app`.** The application connects as one role for every seller and tells
the database which seller is signed in, per transaction.

| # | Task | Expected |
| --- | --- | --- |
| 4.2 | Enable row-level security so that `shop_app` sees only the orders and listings of the seller named in the setting `app.seller_id`. With no seller set, it must see nothing. | Not auto-checked |
| 4.3 | Make sure seller 2 cannot insert a listing for seller 1, or move one of its listings to seller 1. | Not auto-checked |
| 4.4 | How many orders does the learner (the owner) see? Make the owner subject to the policies too, then undo it. | Not auto-checked |
| 4.5 | Create a view of daily sales per seller and grant it to `shop_app`. What does seller 2 see through it? Fix it. Write the query that finds every view in `mkt` with the same problem. | Not auto-checked |
| 4.6 | The application uses a connection pool. Show how setting the seller can leak into the next request, and how to set it so it cannot. | Not auto-checked |
| 4.7 | Seller 2's dashboard shows its 20 most recent orders since `2024-12-01`. Compare the plan before and after adding the right index. | Not auto-checked |

**Acceptance criteria for Part B**

- With no seller set: 0 rows. Seller 2: `10000` orders worth `15990000.00`, listings 5 to 8 only.
  Updating seller 1's order 12345 reports `UPDATE 0`.
- 4.3's forbidden writes fail with `new row violates row-level security policy`.
- 4.5's view shows all three sellers before your fix and only seller 2 after it.
- After 4.6's transaction ends, the next query on the same connection sees 0 rows.
- 4.7: buffer counts before and after; the policy predicate appears in the index condition.
- You can explain why `RESET app.seller_id` leaves the setting as `''` rather than NULL, and what that
  does to a policy that casts it to an integer.

**Hints**: `ENABLE ROW LEVEL SECURITY`, `CREATE POLICY ... USING ... WITH CHECK`,
`current_setting('app.seller_id', true)`, `NULLIF`, `FORCE ROW LEVEL SECURITY`,
`security_invoker`, `set_config(name, value, true)`.

---

## Exercise 5 - Partitioning

**Goal**: Partition a large table, see where it helps and where it hurts, and run retention the way
production systems do.

**Part A: on ShopSphere** (auto-checked). Look at how the data spreads over a partition key first.

| # | Task | Expected |
| --- | --- | --- |
| 5.1 | For each quarter that has orders: `quarter_start` (a date), `orders`, `first_order_id` and `last_order_id`. Sort by `quarter_start`. | 8 rows; `2024-01-01` has `5` orders, ids `15` to `19` |

**Part B: on `perf`** (1,000,000 orders, 2021 to 2024). Leave `perf.orders` itself unchanged.

| # | Task | Expected |
| --- | --- | --- |
| 5.2 | Create `perf.orders_part`, a copy of `perf.orders` partitioned by month on `order_date`, with a primary key, a default partition and an index on `customer_id`. Load it and time the load. Create `perf.orders_flat`, an unpartitioned copy with the same indexes, for comparisons. | Not auto-checked |
| 5.3 | Compare plans on both tables for: one month by date range; the same month with `date_trunc('month', order_date) = ...`; one customer's orders; one order by `order_id`. | Not auto-checked |
| 5.4 | Remove all of 2021: with `DELETE` from `orders_flat` (rolled back) and by dropping partitions from `orders_part`. Measure time and WAL written for each. | Not auto-checked |
| 5.5 | Insert an order dated `2025-01-15`. Where does it go? Now create the January 2025 partition. Fix what goes wrong, without losing the row. | Not auto-checked |
| 5.6 | List the partitions with their bounds and sizes. | Not auto-checked |

**Acceptance criteria for Part B**

- You have seen and can explain the error a primary key on `order_id` alone produces.
- A table of plans and buffer counts from 5.3, with the queries where partitioning helped, did nothing,
  and made things worse.
- A table of time and WAL for both retention methods, and what each leaves behind for `VACUUM`.
- In 5.5 the row ends in `orders_2025_01` and the default partition is empty.

**Hints**: `PARTITION BY RANGE`, `PARTITION OF ... FOR VALUES FROM ... TO ...`, `DEFAULT`, `tableoid::regclass`,
`DETACH PARTITION`, `pg_current_wal_lsn()`, `pg_wal_lsn_diff()`, `\gset`, `pg_inherits`,
`pg_get_expr(relpartbound, oid)`.

---

## Exercise 6 - Backup, restore and observability

**Goal**: Prove a backup works by restoring it, recover from an accident without losing other work,
and find the queries worth fixing from evidence rather than guesswork.

**Part A: on ShopSphere** (auto-checked).

| # | Task | Expected |
| --- | --- | --- |
| 6.1 | A fingerprint per table, to prove two copies are identical: for `customers`, `orders` and `payments`, the `table_name`, `row_count` and `fingerprint` (the MD5 of every row as text, joined with `\|` in primary-key order). Sort by `table_name`. | 3 rows: `customers` `20` `6bb0885f589cad6b8913660e86fb6e4b`, `orders` `30` `19900395da292c63fef6cca9c5433250`, `payments` `29` `7212fd61ee3f2ea7e9fc70ee142e23b9` |

**Part B: backup and restore of `mkt`.** Run these one step at a time: some steps delete data on
purpose.

| # | Task | Expected |
| --- | --- | --- |
| 6.2 | Fingerprint `mkt.orders`. Take a compressed logical backup of schema `mkt` (custom format) inside the database container, and list its contents without restoring anything. | Not auto-checked |
| 6.3 | Restore the backup **next to** the live schema and prove the restored copy is identical. Time the restore. Put everything back. | Not auto-checked |
| 6.4 | A cleanup script deletes all of seller 3's orders by mistake. Recover them from the backup without restoring the database or touching other data, in a way that is safe to run twice. | Not auto-checked |

**Part C: observability.**

| # | Task | Expected |
| --- | --- | --- |
| 6.5 | Reset `pg_stat_statements`, run [../load/dashboard.sql](../load/dashboard.sql) with pgbench (4 clients, 10 seconds), and rank the queries by total time. Which ones are worth fixing, and how can you tell without running `EXPLAIN`? | Not auto-checked |
| 6.6 | Fix them, reset, and run the same workload again. | Not auto-checked |
| 6.7 | Write a health check: cache hit ratio, deadlocks and temporary files; the largest relations; dead tuples; unused indexes; connections by state with the oldest transaction. | Not auto-checked |

**Acceptance criteria**

- 6.3: both copies have `30000` orders and the same fingerprint; `EXCEPT` in both directions returns 0.
- 6.4: `mkt.orders` is back to `30000` orders, `58075000.00`, and its original fingerprint.
- 6.5 and 6.6: a before and after table of transactions per second, mean time and blocks per call.
- You can define RPO and RTO, say which one your restore time measures, and explain what closes the gap
  between the last backup and the accident.

**Hints**: `pg_dump -Fc -n`, `pg_restore -l`, `pg_restore --data-only -t ... -f -`, `ALTER SCHEMA ...
RENAME TO`, `EXCEPT`, `extensions.pg_stat_statements`, `extensions.pg_stat_statements_reset()`,
`pg_stat_database`, `pg_stat_user_tables`, `pg_stat_user_indexes`, `pg_stat_activity`.

---

## Exercise 7 - Capstone: a production-shaped marketplace database

**Goal**: Design, build, verify and defend the database layer for ShopSphere's marketplace.

**Part A: on ShopSphere** (auto-checked). The executive summary that the new platform must reproduce.

| # | Task | Expected |
| --- | --- | --- |
| 7.1 | Revenue (`delivered` and `shipped` lines, after discount, rounded to 2 decimals) by **top-level** category and year, with a subtotal per category and a grand total: `category`, `year`, `revenue`. Products without a category count as `Uncategorised`; label the grand total `All categories`. | 12 rows; grand total `18738.25` |

**Part B: the capstone.** Build a schema `market` with one re-runnable script, for these requirements:

1. A seller must never see or change another seller's orders, listings or requests.
2. A customer must never be charged twice when the app retries a request.
3. Stock must never go negative, under any concurrency.
4. Orders are kept 24 months online; removing old orders must not disturb live traffic.
5. Sellers get a fast dashboard; internal analysts get cross-seller reporting without touching live
   tables.
6. Seller bank details and customer contact data are visible only to services that need them.
7. Every price change can be traced to who made it.

Use `shop_app` for the application and `shop_analyst` for analysts. Generate enough data to make plans
meaningful (the reference uses 20 sellers, 5,000 customers, 400 listings and 300,000 orders in 2024).

| # | Task | Expected |
| --- | --- | --- |
| 7.2 | Write the build script, and a checks script that proves requirements 1, 2, 3, 6 and 7 with assertions, as the real roles, and leaves no data behind. | Not auto-checked |
| 7.3 | Load-test order placement: many clients buying one listing with limited stock, with many requests repeated. | Not auto-checked |
| 7.4 | Capture the plans of the main access paths (seller dashboard, customer history, analyst report) as the roles that run them, and note what each costs. | Not auto-checked |
| 7.5 | List the scheduled jobs the design needs, how often, and what happens if each one stops. | Not auto-checked |
| 7.6 | Write a one-page architecture decision record: for each major decision, the options, the choice, why, and its consequences. | Not auto-checked |

**Acceptance criteria for Part B**

- The build script runs twice in a row without errors.
- The checks script stops on the first broken guarantee (break a policy on purpose to prove it) and
  passes on a fresh build.
- The load test ends with stock at exactly `0`, one order per created request, no duplicate orders, and
  no failed transactions.
- Every plan in 7.4 is explained, including the ones that are not ideal, with the fix you would make.
- The decision record names the trade-offs, not only the benefits.

**Think about**: which of your seven requirements would still hold if the application had an SQL
injection bug? Which would not, and what else would you put in place?

---

When you are done, work through [../04-conceptual-practice.md](../04-conceptual-practice.md) and then
[../interview-questions.md](../interview-questions.md).

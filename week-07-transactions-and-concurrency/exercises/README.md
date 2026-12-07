# Week 07 Exercises - Practical

Seven exercises. Exercise 1 makes a transfer atomic and reconciles ShopSphere's payments. Exercises 2
and 3 reproduce every classic concurrency anomaly with **two sessions at once** and show which
isolation level stops which one. Exercise 4 fixes the lost update under real load, Exercise 5 causes
and cures deadlocks, Exercise 6 builds a job queue that several workers can share, and Exercise 7
builds a checkout that cannot oversell, even when the same request arrives twice.

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/).
- **Build the practice schema first.** This week's races run on a small schema, `txn` (accounts, stock,
  an on-call rota and a job queue). Build it from the repository root, and rebuild it the same way
  whenever you want to start an exercise over:

  ```powershell
  Get-Content week-07-transactions-and-concurrency/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
  ```

  ```bash
  docker exec -i sql-practice-db psql -U learner -d sql_practice < week-07-transactions-and-concurrency/setup.sql
  ```

  It ends by printing `total_balance 2000.00` and `jobs 1000`. **Reset database** does not touch
  `txn`, and `txn` does not depend on `public`.
- **Two sessions.** A race needs two connections, and the lab's **Run** button gives you one per click
  (and wraps the whole script in one transaction). Open **two terminals** and start a learner session
  in each:

  ```powershell
  .\lab.ps1 session      # Windows
  ./lab.sh session       # macOS / Linux
  ```

  Label them so you never type into the wrong one: `\set PROMPT1 'A %x%# '` in the first and
  `\set PROMPT1 'B %x%# '` in the second. `%x` shows `*` while a transaction is open and `!` after an
  error inside one. Steps written **A1, B1, A2...** run in that order, one at a time.
- **Load tests.** Exercises 4 to 7 run scripts from [../load/](../load/) with `pgbench`, which ships
  with PostgreSQL in the database container, so many clients hit the database at the same moment:

  ```powershell
  Get-Content week-07-transactions-and-concurrency/load/sell-naive.sql -Raw | docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 10 -j 2 -t 50 -f -
  ```

  ```bash
  docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 10 -j 2 -t 50 -f - < week-07-transactions-and-concurrency/load/sell-naive.sql
  ```

  `-c` is the number of clients, `-t` the transactions each one runs, `-f -` reads the script from
  standard input, and `-n` skips pgbench's own tables. Your numbers will differ from the solutions'
  (they depend on your machine); the *shape* of the result will not.
- **Two kinds of task.** Tasks with a value in the *Expected* column are **auto-checked** in the
  [SQL Lab](../../lab/README.md), on ShopSphere: paste the query and press **Check**, or keep them in
  `my-answers/week-07.sql` with `-- @task 1.1` above each one and run
  `.\lab.ps1 check my-answers\week-07.sql`. A race cannot be graded by comparing one result set, so
  everything else has acceptance criteria instead.
- **No timeouts in your terminal sessions.** The lab's browser editor cancels statements after 10
  seconds and lock waits after 3. Terminal sessions have no limits, so a session that waits for a lock
  waits until the other one finishes: that is the point. Press **Ctrl+C** to cancel a statement.

---

## Exercise 1 - Atomic transfers

**Goal**: Make a change that touches several rows all-or-nothing, and prove it with an invariant.

**Part A: reconcile ShopSphere** (auto-checked). An order and the payments for it are written by
different parts of the system. A reconciliation query finds where they disagree.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | Orders whose net payments (payments minus refunds) differ from the order value (`quantity * unit_price * (1 - discount)`, rounded to 2 decimals): `order_id`, `status`, `order_value`, `net_paid`, `difference`. Orders without payments count as `0` paid. | 7 rows, all `cancelled`, `returned` or `pending` |
| 1.2 | Control totals for `delivered` and `shipped` orders: the number of `orders`, the total `billed` (order value) and the total `collected` (net payments against those orders). | 1 row: `22`, `18738.25`, `18738.25` |

**Part B: move money and stock** (in `txn`, from a terminal session).

| # | Task | Expected |
| --- | --- | --- |
| 1.3 | Transfer `100.00` from account `1` to account `3` as one transaction, and record it in `txn.transfers`. Show `SUM(balance)` before and after. | Not auto-checked |
| 1.4 | Transfer `150.00` from account `5` (balance `100.00`) to account `2`, **crediting first**. Run it twice: once as two plain statements, once inside `BEGIN ... COMMIT`. Compare `SUM(balance)` after each. In the second run, type one more statement after the error, before `COMMIT`. | Not auto-checked |
| 1.5 | In one transaction, move stock from Mumbai (warehouse `1`) to Bengaluru (`3`): 2 Gaming Laptops (product `2`), 6 Robot Vacuums (`12`) and 10 Espresso Machines (`13`). Lines with enough stock must move; a line without enough stock must be skipped and reported, without undoing the others. | Not auto-checked |
| 1.6 | Start a transaction that sets the Robot Vacuum's `txn.products.stock_qty` to `0`, and end the connection without committing (close the window, or kill it from the other session). What does the table hold afterwards? How do you stop sessions that sit idle inside an open transaction? | Not auto-checked |

**Acceptance criteria for Part B**

- After 1.3, `SUM(balance)` is still `2000.00`, account 1 holds `400.00`, account 3 holds `1000.00`, and
  `txn.transfers` has one row.
- You can explain why the plain-statement run of 1.4 changed `SUM(balance)` and the transactional run
  did not, and what `ERROR: current transaction is aborted` means.
- After 1.5, laptops and vacuums have moved, no espresso machine has, and every product's total across
  warehouses is unchanged.

**Hints**: `SAVEPOINT`, `ROLLBACK TO SAVEPOINT`. In psql, a statement typed outside `BEGIN` commits on
its own (autocommit). `pg_terminate_backend(pid)` ends another session of your own role.

---

## Exercise 2 - Reproduce the anomalies

**Goal**: See each anomaly with your own eyes, in two sessions, at PostgreSQL's default isolation
level (`READ COMMITTED`).

Rebuild `txn` first. For each task, write the timeline as steps (A1, B1, A2...), run it, and record
what each `SELECT` returned.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | **Non-repeatable read.** In one transaction, A reads the Robot Vacuum's stock (`txn.products`, product `12`) twice. Between the two reads, B sells one (sets it to `11`, autocommit). | Not auto-checked |
| 2.2 | **Phantom read.** In one transaction, A counts accounts with `balance >= 300` twice. Between the two counts, B opens account `6` for Sophie Brown with `400.00`. | Not auto-checked |
| 2.3 | **Lost update.** Both sessions sell one Robot Vacuum the way an ORM often does: begin, read the stock, compute `stock - 1` "in the application", write that number back, commit. Interleave the reads before either write. | Not auto-checked |
| 2.4 | **Read skew.** A reads account `1`, then account `2`, in one transaction. Between the two reads, B transfers `100.00` from account 1 to account 2 and commits. What total does A see? | Not auto-checked |
| 2.5 | **Dirty read.** Try to make A see a change B has not committed yet, using `BEGIN ISOLATION LEVEL READ UNCOMMITTED`. | Not auto-checked |

**Acceptance criteria**

- For each of 2.1 to 2.4 you have the two values A saw (or the final stock, for 2.3) and can say which
  rule of `READ COMMITTED` produced them.
- You can explain why 2.3 is a lost update even though neither session saw an error.
- You can explain what PostgreSQL does with `READ UNCOMMITTED`.

**Think about**: 2.3 sells two vacuums and records one. Which real-world bugs look exactly like this?

---

## Exercise 3 - Isolation levels and MVCC

**Goal**: Know which anomalies each isolation level prevents, what the price is, and what is going on
underneath.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Repeat 2.1 to 2.4 with both sessions at `REPEATABLE READ`. Which anomalies disappear? What happens to B in 2.3? | Not auto-checked |
| 3.2 | **Write skew.** Rohan (`3`) and Sneha (`4`) are on call; the rule is that at least one engineer must be. Each, in their own session, counts the engineers on call and, seeing `2`, takes themselves off. Run it at `READ COMMITTED`, `REPEATABLE READ` and `SERIALIZABLE`. Who is on call afterwards? | Not auto-checked |
| 3.3 | Make 3.2 safe **without** `SERIALIZABLE`, in two different ways. | Not auto-checked |
| 3.4 | **Row versions.** Look at the hidden columns `xmin`, `xmax` and `ctid` of account 1 before and after an update, from the updating session and from a second session, while the update is uncommitted and after it commits. | Not auto-checked |
| 3.5 | **A long transaction versus VACUUM.** A opens a `REPEATABLE READ` transaction and reads anything. B updates every row of `txn.jobs`, then runs `VACUUM (VERBOSE) txn.jobs`. Read what `VACUUM` reports. Run `VACUUM` again after A commits. | Not auto-checked |
| 3.6 | A statement page reads each account with its own query (five queries, as an ORM loop would) and adds the balances up. While transfers run in another terminal, the sum is sometimes not `2000.00`. Make it always correct, in a way that can never fail with a serialization error. | Not auto-checked |

**Acceptance criteria**

- You can fill in this table from your own runs, and explain every cell:

  | Anomaly | Read Committed | Repeatable Read | Serializable |
  | --- | --- | --- | --- |
  | Dirty read | | | |
  | Non-repeatable read | | | |
  | Phantom read | | | |
  | Lost update | | | |
  | Read skew | | | |
  | Write skew | | | |

- For 3.2 you have seen SQLSTATE `40001` and know what the application must do when it arrives.
- For 3.5 you can quote the line of `VACUUM` output that proves the old snapshot kept dead rows alive.

**Hints**: `SELECT xmin, xmax, ctid, * FROM ...`, `txid_current()` (or `pg_current_xact_id()`),
`SELECT ... FOR UPDATE`, `SET TRANSACTION ISOLATION LEVEL ... READ ONLY DEFERRABLE`.

---

## Exercise 4 - Fix the lost update

**Goal**: Find the lost update under real load, then fix it four different ways and compare them.

Every run starts from 1,000 Wireless Mice (product `7`). Reset the stock before each run:

```sql
UPDATE txn.products SET stock_qty = 1000, version = 1 WHERE product_id = 7;
```

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | Run [../load/sell-naive.sql](../load/sell-naive.sql) with 10 clients and 50 transactions each (500 sales). What is the final stock, and how many sales were lost? | Not auto-checked |
| 4.2 | Write a version that cannot lose a sale and never sells stock that does not exist, using **one statement**. | Not auto-checked |
| 4.3 | Keep the read-then-write shape, but make it safe with a **pessimistic lock**. | Not auto-checked |
| 4.4 | Make it safe with **optimistic concurrency**, using the `version` column. How many of the 500 attempts succeeded, and how can you tell from the table alone? What must the application do with the others? | Not auto-checked |
| 4.5 | Run the naive script at `REPEATABLE READ`, first as it is, then with pgbench's `--max-tries=100` (which retries serialization failures). | Not auto-checked |
| 4.6 | One Espresso Machine is left (set `stock_qty = 1` for product `13`). In two sessions, both run your 4.2 statement, B while A's transaction is still open. What does each get? | Not auto-checked |

**Acceptance criteria**

- A results table with, for each approach, the final stock, the failed transactions and the
  transactions per second reported by pgbench.
- 4.2 and 4.3 end at exactly `500`. 4.4 loses nothing: the stock sold equals the successful attempts.
- You can say which approach you would use for a stock counter, for a form that a user edits for
  five minutes, and for a multi-row business rule, and why.

---

## Exercise 5 - Deadlocks and blocking

**Goal**: Cause a deadlock, read it, find who is blocking whom, and design deadlocks away.

| # | Task | Expected |
| --- | --- | --- |
| 5.1 | A checkout locks the product rows of an order before updating stock. To avoid deadlocks, every checkout must lock them in the same global order. For each `pending` ShopSphere order, show `order_id` and `lock_order`: its product ids as an array, in the order they must be locked. | 4 rows; order `26` locks `{17,18}` |
| 5.2 | In two sessions: A transfers `50.00` from account 1 to 2, B transfers `20.00` from account 2 to 1. Interleave them so that each holds one row and waits for the other. Read the error, then find the same event in the server log (`docker logs sql-practice-db`). | Not auto-checked |
| 5.3 | While a session is blocked (not deadlocked), write a query, from a third session, that shows each blocked session, the session blocking it, how long it has waited and both queries. | Not auto-checked |
| 5.4 | Run [../load/transfer-random.sql](../load/transfer-random.sql) with 4 clients and 50 transactions each. Count the deadlocks and note the throughput. Then fix the script so that no deadlock is possible, and run it again. | Not auto-checked |
| 5.5 | **The lock queue.** A holds an open transaction that has updated one product. B runs `ALTER TABLE txn.products ADD COLUMN note text`. C runs `SELECT COUNT(*) FROM txn.products`. What is C waiting for? Redo B so that it can never stall the table for longer than 2 seconds. | Not auto-checked |

**Acceptance criteria for 5.2-5.5**

- You can explain each line of the deadlock error, and why PostgreSQL took about one second to report
  it.
- Your 5.3 query names the blocking process for every blocked one (`pg_blocking_pids`).
- Your fixed 5.4 script has 0 deadlock failures and keeps `SUM(balance)` at `2000.00`.
- You can explain why C waits in 5.5 even though A never touched the table's structure.

---

## Exercise 6 - A job queue in SQL

**Goal**: Let several workers take jobs from one table, each job exactly once, without them waiting for
each other.

Reset the queue before each run:

```sql
TRUNCATE txn.job_runs;
UPDATE txn.jobs SET status = 'queued', attempts = 0, locked_by = NULL, locked_at = NULL,
                    finished_at = NULL, last_error = NULL, run_after = now();
```

| # | Task | Expected |
| --- | --- | --- |
| 6.1 | ShopSphere's fulfilment queue is its `pending` orders. Its health as of `2025-01-01 00:00`: the number of `pending_orders`, the `oldest` order date, and `oldest_age` (how long that order has waited, as an interval). | 1 row: `4`, `2024-09-02 11:45:00`, `120 days 12:15:00` |
| 6.2 | Run [../load/worker-naive.sql](../load/worker-naive.sql) as 4 workers with 250 transactions each (1,000 jobs). How many emails were sent twice, and how many jobs are still queued? | Not auto-checked |
| 6.3 | Write a worker that claims one job so that no two workers can get the same job and no worker waits for another. Prove that each of the 1,000 jobs ran exactly once. | Not auto-checked |
| 6.4 | Add `SELECT pg_sleep(0.005);` to your worker (5 ms of "work") and compare 4 workers with plain `FOR UPDATE` against `FOR UPDATE SKIP LOCKED` (4 x 100 jobs). | Not auto-checked |
| 6.5 | **Failures.** A job that fails must be retried later with a growing delay, and marked `failed` after `max_attempts`. A worker that crashed after claiming a job must not leave it `running` forever. Write the statements. | Not auto-checked |
| 6.6 | A nightly clean-up job runs on three application servers, but must never run twice at the same time. Make sure only one instance does the work, without a table for it. | Not auto-checked |

**Acceptance criteria for 6.2-6.6**

- 6.3: `COUNT(*) = COUNT(DISTINCT job_id) = 1000` in `txn.job_runs`, and 0 jobs left `queued`.
- 6.4: you can explain the throughput difference from what each worker waits for.
- 6.5: a job that always fails ends as `failed` with `attempts = 3`, and a job claimed by a dead worker
  is picked up again.
- 6.6: a second session that tries to start the clean-up while the first holds the lock skips it
  immediately.

**Hints**: `FOR UPDATE SKIP LOCKED`, `pg_try_advisory_lock`, `pg_advisory_unlock`.

---

## Exercise 7 - Mini-capstone: a checkout that cannot oversell

**Goal**: Build ShopSphere's checkout so that it is correct under concurrency and under retries.

**Part A: stock allocation on ShopSphere** (auto-checked). Before writing the online version, check
the batch version: which pending orders could ship today, first come, first served?

| # | Task | Expected |
| --- | --- | --- |
| 7.1 | For every line of every `pending` order, oldest order first: `order_id`, `order_date`, `product_id`, `quantity`, `stock_qty`, `demand_so_far` (this product's quantity in this and all earlier pending orders) and `can_fulfil` (whether `demand_so_far` fits in the stock). Sort by `order_date`, `order_id`, `product_id`. | 6 rows; only product `18` cannot be fulfilled |
| 7.2 | One row per `pending` order: `order_id`, `line_count` and `can_ship_complete` (every line can be fulfilled, using the rule in 7.1). | 4 rows; only order `26` cannot ship complete |

**Part B: the online checkout** (in `txn`).

| # | Task | Expected |
| --- | --- | --- |
| 7.3 | Write `txn.checkout(idempotency_key text, account_id int, product_id int, qty int) RETURNS jsonb`. In one transaction it reserves the stock, creates the order and records an `order.placed` event for other systems in an **outbox** table. It returns `{"status": "confirmed", "order_id": ...}` or `{"status": "rejected", "reason": "out_of_stock"}`. Calling it again with the same key returns the first answer without doing anything; the same key with different arguments is an error. | Not auto-checked |
| 7.4 | Set the Espresso Machine (product `13`) to 10 in stock and run [../load/checkout-stress.sql](../load/checkout-stress.sql) with 20 clients and 5 transactions each. Verify the result. | Not auto-checked |
| 7.5 | Write the **outbox relay**: the statement a background process runs to take the next 100 unpublished events, publish them and mark them published, with several relays running safely. Why is delivery "at least once", and what must the consumer do about it? | Not auto-checked |
| 7.6 | In a few sentences: why does the checkout not call the payment provider inside the transaction? Why not use a distributed (two-phase) commit across the shop database and the payment service instead? | Not auto-checked |

**Acceptance criteria for 7.3-7.6**

- After 7.4: stock is `0`, exactly 10 orders and 10 outbox events exist, every key in
  `checkout_requests` has a response, and no key has more than one order.
- Calling `txn.checkout` again with a key from the stress test returns the stored answer, marked as a
  replay, and the order count does not change.
- Reusing a key with a different quantity fails with a clear error.
- Your relay can run in two sessions at once without publishing an event twice in the same pass.

**Think about**: the stock was reserved, but what if the payment is later declined? Where does that
compensation happen, and how does it stay idempotent?

---

When you are done, work through [../04-conceptual-practice.md](../04-conceptual-practice.md) and then
[../interview-questions.md](../interview-questions.md).

# Week 07 Conceptual Practice

Answer each question before revealing the answer. Part B questions are two-session puzzles on the
`txn` schema: predict what each session sees, then run it to check. Rebuild `txn` with `setup.sql`
before Part B, open two learner sessions (`.\lab.ps1 session`), and run the steps in order: A1, B1,
A2... Part C is engineering judgement, the kind of question senior interviews are made of.

---

## Part A - Concept checks

**A1.** What does each letter of ACID guarantee, in one sentence each? Which one is mostly the
application's responsibility?

<details><summary>Answer</summary>

- **Atomicity**: all of a transaction's changes happen, or none do.
- **Consistency**: every committed transaction leaves the database satisfying its declared rules
  (constraints).
- **Isolation**: concurrent transactions do not see each other's partial work, to the degree set by
  the isolation level.
- **Durability**: once `COMMIT` returns, the change survives a crash.

Consistency depends on the application: the database can only enforce rules it has been told about.
"At least one engineer on call" or "the order total equals the sum of its lines" are only guaranteed
if you express them as constraints or enforce them with the techniques of this week.
</details>

**A2.** In PostgreSQL, a statement inside `BEGIN ... COMMIT` fails. What happens to the statements
after it, and to `COMMIT`? How do MySQL and SQL Server differ by default?

<details><summary>Answer</summary>

The transaction enters the aborted state: every further statement fails with `current transaction is
aborted, commands ignored until end of transaction block`, and `COMMIT` performs a `ROLLBACK` (psql
prints `ROLLBACK`). Nothing from the transaction is kept. To continue after an expected error, set a
`SAVEPOINT` before the risky statement and `ROLLBACK TO SAVEPOINT`.

MySQL and SQL Server, by default, roll back only the failed statement and leave the transaction open,
so `COMMIT` keeps the statements that succeeded. Code that does not check every error then commits
half a unit of work. SQL Server's `SET XACT_ABORT ON` makes it abort the whole transaction.
</details>

**A3.** Define non-repeatable read, phantom read and read skew, and say what they have in common.

<details><summary>Answer</summary>

- **Non-repeatable read**: one row read twice in a transaction returns different values.
- **Phantom read**: one query run twice returns a different set of rows (rows inserted or deleted in
  between).
- **Read skew**: two related rows read at different moments form a combination that never existed (one
  side of a transfer before it, the other after).

All three come from a transaction reading at **different points in time**, which is what
`READ COMMITTED` does (a new snapshot per statement). One snapshot per transaction (`REPEATABLE READ`)
removes all three.
</details>

**A4.** Why is the lost update dangerous even though nobody gets an error?

<details><summary>Answer</summary>

Because both transactions succeed and report success. Each read the old value, computed a new value in
the application, and wrote it back; the second write replaced the first. The data is wrong (10 Wireless
Mice sold, stock down by 1) and nothing in any log says so. It typically surfaces weeks later as an
inventory or accounting discrepancy that nobody can reproduce in testing, because it only happens
when two requests overlap. In Exercise 4.1, 450 of 500 sales were lost this way.
</details>

**A5.** What is MVCC, and why does it mean readers and writers do not block each other in PostgreSQL?

<details><summary>Answer</summary>

Multi-version concurrency control: an `UPDATE` writes a new version of the row instead of overwriting
it, and each version records the transaction that created it (`xmin`) and the one that replaced it
(`xmax`). A reader uses its snapshot to pick the version that was committed when the snapshot was
taken. A writer creating a new version does not disturb a reader looking at the old one, so neither
waits. Writers still wait for writers on the same row, because only one new version can follow each
version.
</details>

**A6.** What is the difference between snapshot isolation and serializable? Give an anomaly that one
allows and the other prevents.

<details><summary>Answer</summary>

Snapshot isolation gives each transaction one consistent snapshot and aborts a transaction that tries
to overwrite a row changed since its snapshot. It does not track what transactions **read**, so
**write skew** gets through: two transactions read the same rows and write different ones, breaking a
rule across rows (both on-call engineers go off call). Serializable (PostgreSQL's SSI) also tracks
reads and aborts one transaction of any dangerous read/write cycle, so the outcome always equals some
serial order. In PostgreSQL, `REPEATABLE READ` is snapshot isolation; `SERIALIZABLE` is SSI.
</details>

**A7.** What must an application do when it receives SQLSTATE `40001`? Why is retrying just the
failed statement wrong?

<details><summary>Answer</summary>

Roll back and run the **whole transaction** again from its first statement, with a retry limit and a
small random back-off. The failed statement is not the problem: the transaction's earlier reads came
from a snapshot that is now known to be stale, and the decisions made from them may be wrong. A retry
needs a new snapshot, which only a new transaction gets. Side effects outside the database must not be
inside the retried block, or they repeat once per attempt.
</details>

**A8.** Why does a transaction left open for two hours hurt tables that it never touched?

<details><summary>Answer</summary>

`VACUUM` can only remove row versions that no running snapshot might still need. An open transaction
holds a snapshot (its `backend_xmin`), so every version that became dead after it started is kept, in
every table of the database. Busy tables and their indexes bloat, scans read more pages, and
index-only scans need more heap visits. It also holds whatever locks it took, which can block DDL.
That is why `idle_in_transaction_session_timeout` and alerts on old `xact_start` exist.
</details>

**A9.** How does a deadlock happen, how does PostgreSQL resolve it, and how do you prevent it?

<details><summary>Answer</summary>

Two (or more) transactions each hold a lock the other wants: A locked account 1 and wants 2, B locked
2 and wants 1. After waiting `deadlock_timeout` (1 second), a waiting process checks the wait graph,
finds the cycle and cancels one transaction with `40P01`; the other proceeds. Prevent it by acquiring
locks in one global order (for example ascending primary key, as in
`SELECT ... WHERE id IN (...) ORDER BY id FOR UPDATE`), keeping transactions short, and doing
multi-row changes in single statements where possible. The application still needs to retry `40P01`.
</details>

**A10.** Why does `ALTER TABLE ... ADD COLUMN`, which runs in milliseconds, sometimes take a whole
application down? What is the fix?

<details><summary>Answer</summary>

It needs an `ACCESS EXCLUSIVE` lock, which conflicts with everything, including `SELECT`. If any
transaction holds even a weak lock on the table (a long query, an idle-in-transaction session), the
`ALTER` waits, and locks are granted in queue order, so every new query on the table waits **behind
the `ALTER`**. Connections pile up until the pool is exhausted. The fix: `SET lock_timeout = '2s'`
before the DDL, so it gives up quickly and the queue drains, then retry; and find and end the long
transaction.
</details>

**A11.** What does `SKIP LOCKED` do, and why is it the key to a job queue in SQL?

<details><summary>Answer</summary>

It makes a locking `SELECT` skip rows that another transaction has locked, instead of waiting for
them. Several workers running "lock the first queued job" each get a different job immediately. Without
it, plain `FOR UPDATE` is still correct, but every worker tries to lock the same first row and waits
for the worker ahead of it, so the workers run one at a time. Without any lock, two workers can claim
the same job. `SKIP LOCKED` gives an inconsistent view of the table on purpose, which is right for a
queue and wrong for almost anything else.
</details>

**A12.** What is an idempotency key, and what makes it safe when the same request arrives twice at
the same moment?

<details><summary>Answer</summary>

A unique value the client generates for one logical operation and sends with every retry of it. The
server stores the key, in the same transaction as the work, together with the response; a later request
with the same key gets the stored response instead of a second execution. Concurrent duplicates are
handled by a **unique constraint** on the key: the second `INSERT ... ON CONFLICT DO NOTHING` waits for
the first transaction, then sees the conflict. A "check whether the key exists, then insert" in
application code has the same race as any check-then-act.
</details>

---

## Part B - What does each session see?

Rebuild `txn` before starting. Each puzzle assumes the values from a fresh build unless it says
otherwise; reset account 1 with `UPDATE txn.accounts SET balance = 500 WHERE account_id = 1;` between
puzzles.

**B1.** Default isolation.

```text
A1: BEGIN;
A2: SELECT balance FROM txn.accounts WHERE account_id = 1;
B1: UPDATE txn.accounts SET balance = balance + 50 WHERE account_id = 1;   -- autocommit
A3: SELECT balance FROM txn.accounts WHERE account_id = 1;
A4: COMMIT;
```

<details><summary>Answer</summary>

A2 returns `500.00`, A3 returns `550.00`. At `READ COMMITTED` every statement takes a new snapshot, so
A3 sees B's committed change: a non-repeatable read.
</details>

**B2.** The same steps, but A1 is `BEGIN ISOLATION LEVEL REPEATABLE READ;`.

<details><summary>Answer</summary>

A2 and A3 both return `500.00`. The snapshot was taken at A2 and is used for the whole transaction.
After A4, a new query sees `550.00`.
</details>

**B3.** When is the snapshot taken?

```text
A1: BEGIN ISOLATION LEVEL REPEATABLE READ;
B1: UPDATE txn.accounts SET balance = balance + 50 WHERE account_id = 1;   -- autocommit
A2: SELECT balance FROM txn.accounts WHERE account_id = 1;
A3: COMMIT;
```

<details><summary>Answer</summary>

`550.00`. The snapshot is taken at the transaction's **first statement**, not at `BEGIN`, so B's change
committed before A's snapshot existed. Any statement counts: if A had run `SELECT 1` (or even
`SELECT pg_sleep(1)`) before B1, A2 would return `500.00`. This matters for code that opens a
transaction early and queries much later.
</details>

**B4.** Two updates of the same row.

```text
A1: BEGIN;
A2: UPDATE txn.accounts SET balance = balance + 10 WHERE account_id = 1;
B1: UPDATE txn.accounts SET balance = balance * 2 WHERE account_id = 1 RETURNING balance;
A3: COMMIT;
```

<details><summary>Answer</summary>

B1 waits until A3, then returns `1020.00`: (500 + 10) x 2. When the row it waits for is committed,
`READ COMMITTED` re-reads the newest version and applies `balance * 2` to it. Both changes survive,
because each is computed by the database from the current value. Compare the lost update, where the
new value was computed by the application from an old read.
</details>

**B5.** The re-check applies to the `WHERE` clause too.

```text
A1: BEGIN;
A2: UPDATE txn.accounts SET balance = 50 WHERE account_id = 1;
B1: UPDATE txn.accounts SET version = version + 1 WHERE balance >= 400 RETURNING account_id;
A3: COMMIT;
```

<details><summary>Answer</summary>

B1 waits for A, then returns only account `3` (`UPDATE 1`). It first found accounts 1 (500) and 3 (900)
matching; account 1 was locked by A, so B waited. After A committed, B re-evaluated `balance >= 400`
against the new version (50), which no longer matches, and skipped it. This re-check is what makes
`UPDATE ... WHERE stock_qty >= 1` safe for the last item.
</details>

**B6.** A failed transaction.

```text
A1: BEGIN;
A2: UPDATE txn.accounts SET balance = balance - 100 WHERE account_id = 1;
A3: UPDATE txn.accounts SET balance = balance - 500 WHERE account_id = 5;
A4: COMMIT;
A5: SELECT balance FROM txn.accounts WHERE account_id = 1;
```

<details><summary>Answer</summary>

A3 fails the `balance >= 0` check (account 5 has 100). A4 prints `ROLLBACK`, not `COMMIT`, and A5
returns `500.00`: A2 was undone with everything else. Applications should check the command tag or use
a driver that raises on the failed statement, rather than assuming `COMMIT` succeeded.
</details>

**B7.** Two sessions insert the same primary key.

```text
A1: BEGIN;
A2: INSERT INTO txn.warehouses VALUES (4, 'Pune');
B1: INSERT INTO txn.warehouses VALUES (4, 'Pune');
A3: ROLLBACK;     -- then repeat the puzzle with COMMIT instead
```

<details><summary>Answer</summary>

B1 waits: it cannot know whether the key is taken until A finishes. If A rolls back, B1 succeeds
(`INSERT 0 1`). If A commits, B1 fails with `duplicate key value violates unique constraint`. With
`ON CONFLICT DO NOTHING`, B1 would return `INSERT 0 0` in the second case. Unique checks see
uncommitted rows of other transactions, regardless of snapshots, which is why a unique constraint is
the reliable way to stop duplicates, and why `INSERT ... ON CONFLICT` is the race-free "get or create".
</details>

**B8.** Two workers and a queue.

```text
A1: BEGIN;
A2: SELECT job_id FROM txn.jobs WHERE status = 'queued' ORDER BY job_id LIMIT 1 FOR UPDATE SKIP LOCKED;
B1: SELECT job_id FROM txn.jobs WHERE status = 'queued' ORDER BY job_id LIMIT 1 FOR UPDATE SKIP LOCKED;
B2: SELECT job_id FROM txn.jobs WHERE job_id = 1 FOR UPDATE NOWAIT;
A3: COMMIT;
```

<details><summary>Answer</summary>

A2 returns `1`. B1 returns `2` immediately, skipping the row A holds. B2 fails immediately with
`could not obtain lock on row in relation "jobs"` (SQLSTATE `55P03`). Without `SKIP LOCKED` or `NOWAIT`,
B1 would wait for A3, then return job `1` again under `READ COMMITTED` if A had not changed its
status (or job `2`, if A had marked job 1 as running).
</details>

**B9.** Identities and rollbacks.

```text
A1: BEGIN;
A2: INSERT INTO txn.transfers (from_account, to_account, amount) VALUES (1, 2, 1) RETURNING transfer_id;
A3: ROLLBACK;
A4: INSERT INTO txn.transfers (from_account, to_account, amount) VALUES (1, 2, 1) RETURNING transfer_id;
```

<details><summary>Answer</summary>

A2 returns `1`, A4 returns `2`. Sequences (behind identity columns) are **not** transactional: a value,
once handed out, is never given back, so that concurrent inserts never wait for each other. Gaps in ids
are normal and must never be used to detect missing rows or as invoice numbers that must be gap-free
(that needs a counter row updated in the same transaction, which serialises those inserts).
</details>

**B10.** Write skew, predicted. Rohan (3) and Sneha (4) are on call. Both sessions run, at
`REPEATABLE READ`:

```text
A1: BEGIN ISOLATION LEVEL REPEATABLE READ;
A2: SELECT COUNT(*) FROM txn.on_call WHERE on_call;                 -- 2
B1: BEGIN ISOLATION LEVEL REPEATABLE READ;
B2: SELECT COUNT(*) FROM txn.on_call WHERE on_call;                 -- 2
A3: UPDATE txn.on_call SET on_call = false WHERE employee_id = 3;
B3: UPDATE txn.on_call SET on_call = false WHERE employee_id = 4;
A4: COMMIT;
B4: COMMIT;
```

What changes at `SERIALIZABLE`?

<details><summary>Answer</summary>

At `REPEATABLE READ` both commit and nobody is on call. The two updates touch different rows, so
there is no write conflict for snapshot isolation to detect. At `SERIALIZABLE`, one of the commits (or
B3) fails with `could not serialize access due to read/write dependencies among transactions`: each
transaction read a row the other wrote, which SSI recognises as a dangerous cycle. The failed
transaction retries, counts 1, and keeps its engineer on call.
</details>

---

## Part C - Judgement

**C1.** A colleague proposes running the whole application at `SERIALIZABLE` "so we never have to
think about concurrency again". What do you tell them?

<details><summary>Answer</summary>

It is a defensible choice, not a free one. It does remove the need to reason about anomalies, provided
that **every** transaction runs at `SERIALIZABLE` (SSI protects only transactions that all use it) and
the application retries `40001` around whole transactions, with nothing non-transactional inside the
retry. Costs: tracking overhead, false-positive aborts (more under load, and on hot rows), wasted work
on retries, and the need for short transactions. Read-only transactions should be declared
`READ ONLY` (and long ones `DEFERRABLE`). For hot counters, a single atomic `UPDATE` is still better:
it never aborts. A team that cannot guarantee retry handling everywhere is better served by
`READ COMMITTED` plus explicit, reviewed patterns (atomic statements, `FOR UPDATE`, constraints).
</details>

**C2.** An admin page lets staff edit a product's description and price. Edits take a few minutes,
and two staff members sometimes edit the same product. Which concurrency control do you use, and how
does the user experience it?

<details><summary>Answer</summary>

Optimistic concurrency. A lock cannot be held while someone types: it would block every other writer
for minutes and leak if the browser closes. Read the `version` (or `updated_at`) with the form, and
save with `UPDATE ... SET ..., version = version + 1 WHERE product_id = :id AND version = :version`.
`UPDATE 0` means someone else saved first: show "this product was changed by someone else", with their
values, and let the user merge or reload. Over HTTP, the same idea is an `ETag` on the `GET` and
`If-Match` on the `PUT`, answered with `412 Precondition Failed`.
</details>

**C3.** A flash sale: 1,000 units of one product, 50,000 buyers in the first minute. The current
checkout does `SELECT ... FOR UPDATE` on the product row, then several more queries, then `COMMIT`.
What goes wrong, and how would you redesign it?

<details><summary>Answer</summary>

Every checkout serialises on one row lock, held for the whole transaction including every round trip
after the lock. Throughput is one checkout per transaction duration, so latency explodes, connections
pile up waiting for the lock, and the pool runs out. Redesign:

- Reserve stock with one atomic statement as the **first write**
  (`UPDATE ... SET stock = stock - :qty WHERE id = :id AND stock >= :qty`), and keep the transaction
  short: no external calls, nothing after the reservation that can be done later.
- Spread the hot row: split the stock into N buckets (rows) and decrement a random bucket with stock
  left, so N checkouts proceed in parallel.
- Reject early once stock is gone (a cached "sold out" flag), so the database does not see 49,000
  doomed attempts.
- For extreme cases, put a queue or token system in front, and treat the database as the final, atomic
  arbiter.
- Payment happens after the reservation, through the outbox; an expired or declined payment
  releases the reservation (a compensating action).
</details>

**C4.** A nightly report takes 40 minutes and runs on the primary database. Since it started, the
`orders` table has grown from 2 GB to 6 GB although the row count barely changed. Explain the
connection and fix it.

<details><summary>Answer</summary>

The report runs in one long transaction (or one long query), holding a snapshot for 40 minutes. During
that time `VACUUM` cannot remove any row version that died after the snapshot was taken, in any table.
`orders` is updated constantly (status changes), so dead versions pile up, and the space they occupy
is reused only after they are vacuumed, so the file grows. Fixes, in order: run the report on a
replica (with `hot_standby_feedback` off, or accept query cancellations) or on a warehouse copy; make
it faster or split it into smaller transactions if it does not need one snapshot; monitor transaction
age. To shrink the bloated table, use `pg_repack` (online) rather than `VACUUM FULL`, which takes an
`ACCESS EXCLUSIVE` lock.
</details>

**C5.** Your service writes an order to PostgreSQL and then publishes `order.placed` to Kafka. Once a
month, the warehouse never hears about an order. Once a month, it hears about an order that does not
exist. Explain both, and design the fix.

<details><summary>Answer</summary>

- **Missing event**: the process committed the order and crashed (or Kafka was unreachable) before
  publishing. The commit and the publish are two separate actions with no atomicity between them.
- **Phantom order**: the code published inside the transaction, then the transaction rolled back (a
  constraint failure, a deadlock, a timeout after the publish).

Fix: the **transactional outbox**. Write the event into an `outbox` table in the same transaction as
the order, so both exist or neither does. A relay process reads unpublished rows
(`FOR UPDATE SKIP LOCKED`, so several relays can run), publishes them, and marks them published.
Publication is then at least once (the relay can crash after publishing and before marking), so the
warehouse consumer deduplicates on the event id with an inbox table. Debezium-style change data capture
reading the WAL is an alternative relay.
</details>

**C6.** Two services each own their database: Orders and Payments. A product manager asks for "a
transaction across both, so an order is never confirmed without a payment". What do you propose?

<details><summary>Answer</summary>

Not a distributed transaction: two-phase commit blocks participants (and their locks) if the coordinator
fails, makes each service's availability depend on the other's, and cannot include an external payment
provider anyway. Propose a **saga** with explicit states: Orders creates the order as `pending_payment`
and reserves stock in one local transaction with an outbox event; Payments charges the card with the
order id as its idempotency key and publishes `payment.captured` or `payment.failed`; Orders moves the
order to `confirmed`, or to `cancelled` with the stock released (a compensation). Every step is
idempotent, every state is visible and valid ("payment pending" is a real status customers can see),
and a timeout job resolves orders stuck in `pending_payment` by asking Payments for the outcome. The
guarantee "never confirmed without a payment" holds, because `confirmed` is only ever set by a
`payment.captured` event.
</details>

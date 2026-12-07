# Week 07 - Transactions and Concurrency

> From "it works when I test it" to "it stays correct when a thousand users hit it at once, and I can
> explain exactly which anomalies my isolation level allows."

## Who this week is for

Anyone who has finished Week 06. Every bug this week is invisible when one person clicks one button,
so you will reproduce each one with **two terminal sessions at once**, then measure it under load with
`pgbench`. If you already write transactional code at work, skim Part 1 of `01-concepts.md`, read Parts
3, 5 and 6 carefully (MVCC, queues, and consistency beyond one transaction), and start with Exercises
3, 6 and 7.

## Learning outcomes

By the end of this week you should be able to:

1. Explain **ACID** precisely: what atomicity, consistency, isolation and durability each guarantee, and
   what they do not.
2. Name the concurrency anomalies (dirty read, non-repeatable read, phantom read, lost update, read
   skew, write skew) and reproduce each one in two sessions.
3. Explain the four SQL isolation levels, what PostgreSQL actually does at each one, and how MySQL and
   SQL Server differ.
4. Describe **MVCC**: row versions, `xmin` and `xmax`, snapshots, why readers do not block writers, and
   why a long transaction makes tables bloat.
5. Fix a lost update four ways (an atomic statement, `SELECT ... FOR UPDATE`, a version column,
   `REPEATABLE READ` with retries) and choose between them.
6. Cause, read, diagnose and design away deadlocks; find who is blocking whom; keep DDL from stalling a
   table.
7. Build a job queue in SQL with `FOR UPDATE SKIP LOCKED`, with retries, leases and advisory locks.
8. Design idempotent operations and keep systems consistent without distributed transactions:
   idempotency keys, the transactional outbox, and sagas.

## Time budget

Roughly 10 to 12 hours in total. A suggested split:

- Reading `01-concepts.md`: 3 hours (Parts 1 and 2, then Parts 3 and 4, then Parts 5 and 6)
- Videos from `02-resources.md`: 60 to 90 minutes
- Exercises 1 to 7: 5 hours (the two-session exercises go faster than they look; the load tests take
  seconds each)
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- Weeks 01 to 06 completed. Exercise 7 reuses window functions (Week 04), constraints and functions
  (Week 05) and partial indexes (Week 06).
- The SQL Lab running. This week's races run on a small practice schema, `txn` (five bank accounts,
  three warehouses, an on-call rota and a 1,000-job queue), built in under a second and rebuilt the
  same way whenever you want to start over:

  ```powershell
  Get-Content week-07-transactions-and-concurrency/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
  ```

  ```bash
  docker exec -i sql-practice-db psql -U learner -d sql_practice < week-07-transactions-and-concurrency/setup.sql
  ```

  **Reset database** does not touch `txn`, and `txn` does not depend on `public`.
- Two terminal windows, each with a learner session:

  ```powershell
  .\lab.ps1 session      # Windows
  ./lab.sh session       # macOS / Linux
  ```

- `pgbench`, PostgreSQL's load generator. It ships in the database container; nothing to install.

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | Transactions and ACID, the anomalies, isolation levels and MVCC, locks and deadlocks, queues, and consistency across services. |
| [02-resources.md](02-resources.md) | Verified video lectures, documentation, articles and books. |
| [03-cheatsheet.md](03-cheatsheet.md) | Transaction syntax, the anomaly table, lock recipes, diagnostic queries and dialect differences. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Concept checks, "what does session A see?" puzzles and design questions with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels, including a live design round. |
| [setup.sql](setup.sql) | Builds the `txn` practice schema. |
| [load/](load/) | `pgbench` scripts with the bugs in them, for Exercises 4 to 7. |
| [exercises/](exercises/) | Seven exercises, from an atomic transfer to a checkout that cannot oversell. |
| [solutions/](solutions/) | Runnable solutions, two-session timelines with real output, measured load tests, and explanations. |

## Suggested order

1. Read Part 1 of `01-concepts.md` (transactions and ACID), then do Exercise 1.
2. Read Part 2 (the anomalies), then do Exercise 2.
3. Read Part 3 (isolation levels and MVCC), then do Exercise 3.
4. Read Part 4 (fixing races: atomic statements, locks, deadlocks), then do Exercises 4 and 5.
5. Read Part 5 (queues and advisory locks), then do Exercise 6.
6. Read Part 6 (beyond one transaction), then do Exercise 7.
7. Compare against `solutions/`, then self-test with `04-conceptual-practice.md` and
   `interview-questions.md`.

## How this week is graded

A race condition does not show up in one result set, so result checking cannot grade most of this week.
It mixes two kinds of task:

- **Auto-checked queries** (6 tasks) on ShopSphere: a payment reconciliation and its control totals, the
  global lock order for checkouts, the health of the fulfilment queue, and first-come-first-served stock
  allocation. Check them in the lab as usual.
- **Acceptance criteria** for everything else: an invariant that must hold afterwards
  (`SUM(balance) = 2000.00`, "each job ran exactly once", "stock is 0 and there are exactly 10 orders"),
  the error you must see and explain, or a pgbench result table to compare with the solutions.

## Completion checklist

Tick these off honestly before moving to Week 08.

- [ ] I can explain each letter of ACID, and why "consistency" is mostly the application's job.
- [ ] I know what `ERROR: current transaction is aborted` means and how savepoints help.
- [ ] I have reproduced a non-repeatable read, a phantom, a lost update and read skew in two sessions.
- [ ] I can fill in the anomaly-by-isolation-level table for PostgreSQL from memory, and say where MySQL differs.
- [ ] I have seen a serialization failure (SQLSTATE `40001`) and know the application must retry the whole transaction.
- [ ] I can explain write skew, and fix it without `SERIALIZABLE`.
- [ ] I can explain `xmin`, `xmax` and why a transaction left open for an hour bloats every busy table.
- [ ] I write stock changes as one conditional `UPDATE`, not read-modify-write.
- [ ] I can choose between pessimistic locking, optimistic versioning and `SERIALIZABLE`, for a given case.
- [ ] I can find the blocking session with `pg_blocking_pids`, and I set `lock_timeout` before DDL.
- [ ] I prevent deadlocks by locking rows in one global order.
- [ ] I can build a job queue with `SKIP LOCKED` and explain why plain `FOR UPDATE` serialises the workers.
- [ ] I can design an idempotent API endpoint, and explain the outbox pattern and why two-phase commit is rarely used.
- [ ] I can answer every Level 1 question in `interview-questions.md` out loud, without notes.

## Common traps this week

- Read the stock, subtract in the application, write the number back.
- Assuming the database's default isolation level is `SERIALIZABLE`, or that `REPEATABLE READ` means
  the same thing in every database.
- Catching a serialization failure and retrying only the failed statement instead of the whole
  transaction.
- Leaving a transaction open across an HTTP call, a user think-time or a `sleep`.
- `idle in transaction` sessions from a connection pool that never commits.
- Locking rows in whatever order the request lists them.
- `ALTER TABLE` on a busy table without `lock_timeout`.
- A job queue built from `SELECT ... LIMIT 1` then `UPDATE`, without a lock.
- Retrying a payment call without an idempotency key.
- Publishing a message inside a transaction that may still roll back, or after a commit that may never
  be followed by the publish.

---

Previous: [Week 06 - Indexing and Query Optimisation](../week-06-indexing-and-query-optimization/README.md) |
Up: [Course index](../index/README.md) |
Next: [Week 08 - Production SQL and Architecture](../week-08-production-sql-and-architecture/README.md)

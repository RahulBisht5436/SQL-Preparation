# Week 07 - Transactions and Concurrency

> From "it works when I test it" to "it stays correct when a thousand users hit it at once, and I can
> explain exactly which anomalies my isolation level allows."

> **Status: outline.** The full concepts file, exercises and solutions will follow the format of
> Weeks 01 and 02. Most exercises this week use **two terminal sessions at once** to reproduce real
> race conditions.

## Learning outcomes

1. Explain **ACID** precisely: what atomicity, consistency, isolation and durability each guarantee, and
   what they do not.
2. Name the concurrency anomalies (dirty read, non-repeatable read, phantom read, lost update, write
   skew, read skew) and reproduce each one.
3. Explain the four SQL isolation levels, and what PostgreSQL, MySQL and SQL Server actually implement at
   each level.
4. Describe **MVCC**: row versions, snapshots, and why readers do not block writers.
5. Use row locks (`SELECT ... FOR UPDATE`, `FOR SHARE`, `NOWAIT`, `SKIP LOCKED`) and understand table-level
   lock modes.
6. Diagnose and prevent deadlocks.
7. Choose between pessimistic locking, optimistic concurrency (version columns) and `SERIALIZABLE` with
   retries.
8. Design idempotent operations and safe retry logic.

## Topic outline

### Level 1 - Foundations
- The bank transfer: why two `UPDATE`s must succeed or fail together
- `BEGIN`, `COMMIT`, `ROLLBACK`, `SAVEPOINT`; autocommit
- ACID in plain English, then precisely
- What happens to an open transaction when the connection drops

### Level 2 - Intermediate
- Anomalies with two-session demonstrations on ShopSphere
- Isolation levels: Read Uncommitted, Read Committed (the PostgreSQL default), Repeatable Read,
  Serializable
- The lost-update problem in "read, modify in application, write back" code
- Fixes: atomic updates (`SET stock_qty = stock_qty - 1 WHERE stock_qty > 0`), `SELECT ... FOR UPDATE`,
  optimistic version columns
- Deadlocks: how they happen, how the database detects them, consistent lock ordering
- `INSERT ... ON CONFLICT` (upsert) and race-free "get or create"

### Level 3 - Advanced and senior
- MVCC internals in PostgreSQL: `xmin`/`xmax`, snapshots, dead tuples, `VACUUM`, transaction ID
  wraparound
- MVCC differences: PostgreSQL vs MySQL InnoDB (undo logs, gap locks, next-key locks) vs SQL Server
  (locking by default, optional snapshot isolation)
- Write skew and Serializable Snapshot Isolation (SSI); designing retry loops for serialization failures
- Job queues in SQL with `FOR UPDATE SKIP LOCKED`
- Advisory locks
- Long-running transactions: how they block `VACUUM`, cause bloat, and hold locks that stall DDL
- Lock-queue pile-ups during migrations, and `lock_timeout` / `statement_timeout`
- Idempotency keys for payment APIs; exactly-once effects over at-least-once delivery
- Distributed transactions: why two-phase commit is rarely the answer; sagas and the outbox pattern

## Planned exercises

| # | Exercise | Focus |
| --- | --- | --- |
| 1 | Atomic transfers | Move stock between warehouses; force a failure halfway; prove atomicity |
| 2 | Reproduce the anomalies | Two sessions: non-repeatable read, phantom, lost update |
| 3 | Isolation levels | Run the same race under each level and record what changes |
| 4 | Fix the lost update | Atomic update vs `FOR UPDATE` vs version column; compare behaviour under load |
| 5 | Deadlock lab | Cause a deadlock, read the error and the log, fix it with lock ordering |
| 6 | Job queue | Build a worker queue with `SKIP LOCKED`; run several workers at once |
| 7 | Mini-capstone | Design a concurrency-safe checkout: stock reservation, payment, idempotent retries |

## Planned interview questions

- Explain ACID
- What are isolation levels, and which anomalies does each prevent?
- What is a deadlock, and how do you prevent one?
- Optimistic vs pessimistic locking
- Senior: how does MVCC work, and what does `VACUUM` do?
- Senior: two users buy the last item at the same moment; walk through every way to make that safe
- Staff: consistency across microservices without distributed transactions

## Starter resources

| Resource | Type | Link |
| --- | --- | --- |
| Relational Database ACID Transactions (Explained by Example) - Hussein Nasser | Video | https://www.youtube.com/watch?v=pomxJOFVcQs |
| "Transactions: myths, surprises and opportunities" - Martin Kleppmann (Strange Loop) | Talk | https://www.youtube.com/watch?v=5ZjhNTM8XU8 |
| PostgreSQL docs: transaction isolation | Docs | https://www.postgresql.org/docs/current/transaction-iso.html |
| PostgreSQL docs: explicit locking | Docs | https://www.postgresql.org/docs/current/explicit-locking.html |
| PostgreSQL docs: concurrency control (MVCC) | Docs | https://www.postgresql.org/docs/current/mvcc.html |
| PostgreSQL docs: routine vacuuming | Docs | https://www.postgresql.org/docs/current/routine-vacuuming.html |
| *Designing Data-Intensive Applications*, chapter 7 (Transactions) | Book | O'Reilly |

---

Previous: [Week 06](../week-06-indexing-and-query-optimization/README.md) | Up: [Course index](../index/README.md) |
Next: [Week 08 - Production SQL and Architecture](../week-08-production-sql-and-architecture/README.md)

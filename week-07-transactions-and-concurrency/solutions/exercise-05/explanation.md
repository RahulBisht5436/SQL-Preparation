# Exercise 5 - Deadlocks and blocking: explanation

## Blocking is normal; deadlock is a cycle

Two transactions that want the same row lock take turns: the second **waits** until the first commits
or rolls back. That is blocking, and it is how correctness is preserved. A **deadlock** is a cycle of
waits: A waits for B while B waits for A, so neither can ever proceed. No amount of waiting resolves
it, so the database must break the cycle by aborting one of the transactions.

```mermaid
flowchart LR
    A["Transaction A<br/>holds account 1"] -- "waits for account 2" --> B["Transaction B<br/>holds account 2"]
    B -- "waits for account 1" --> A
```

## 5.1: one global lock order

A cycle needs two transactions to acquire locks in different orders. If every transaction acquires
its locks in the **same global order** (here, ascending `product_id`), the transaction holding the
"highest" lock never waits for a lower one, so a cycle is impossible. `array_agg(... ORDER BY ...)`
shows the order each checkout must follow, and the real checkout applies it with
`ORDER BY product_id FOR UPDATE` before touching any row.

The order must be global and stable: sorted ids, never "the order the items were added to the cart".

## 5.2: reading the deadlock error

- `Process 9565 waits for ShareLock on transaction 13478`: a row lock in PostgreSQL is implemented by
  waiting for the **transaction** that holds the row to finish, so the message names transactions, not
  rows.
- `blocked by process 9572`, and the next line closes the cycle.
- `CONTEXT: while updating tuple (6,4) in relation "accounts"`: the physical row (`ctid`) the victim
  wanted.
- The server log adds the statements each process was running. In production, alert on
  `deadlock detected` in the logs; the error the application sees often omits the other session's
  query.

PostgreSQL does not check for deadlocks on every wait (that would be expensive). A waiting session
checks once its wait exceeds `deadlock_timeout` (1 second by default), which is why the error took
about a second. The victim gets SQLSTATE `40P01` and its whole transaction is rolled back; the survivor
continues as if nothing happened. The total stayed at 2000.00 because the victim's half-done transfer
was rolled back completely.

## 5.3: finding the blocker

`pg_blocking_pids(pid)` returns the sessions a process is waiting for, straight from the lock manager.
Joining it back to `pg_stat_activity` gives a "who blocks whom" view with the blocker's state and
transaction age. The most common finding in production is a blocker in state
**`idle in transaction`**: it did some work, holds its locks, and is waiting for the application, which
is waiting for something else (an HTTP call, a user, a bug). The usual cure is fixing the application;
the emergency cure is `pg_terminate_backend`, which rolls its transaction back.

Turning on `log_lock_waits` makes PostgreSQL log any lock wait longer than `deadlock_timeout`, which
finds blocking problems before they become incidents.

## 5.4: the cost of deadlocks under load

| Run (4 clients x 50 transfers) | Deadlocks | Throughput |
| --- | --- | --- |
| Random lock order | 13 (6.5%) | 17 tps |
| Random order, `--max-tries=10` | 0 failures, 6 retries | 38 tps |
| Ordered locks (`ORDER BY account_id FOR UPDATE`) | 0 | 870 tps |

The failure rate understates the damage. Every deadlock first makes both sessions wait a full second,
and other sessions queue behind them, so throughput fell by a factor of 50. Retries hide the errors
from users but not the waiting. With 10 clients and 200 transfers each, the random version ran for over
four minutes. The real fix removes the cycle: lock both rows in one statement, in id order, then update
them in whatever order the business logic likes.

Other ways to reduce deadlocks, in order of preference:

1. Consistent lock ordering (this exercise).
2. Fewer locks: one atomic statement instead of read-then-write (Exercise 4).
3. Shorter transactions: less time holding locks means fewer overlaps.
4. Coarser locks for a rare operation (lock a parent row, or an advisory lock), trading concurrency for
   simplicity.
5. Retry on `40P01` anyway: deadlocks can also come from foreign keys, triggers and index pages, so
   the application should treat `40P01` like `40001` and retry the whole transaction.

## 5.5: the lock queue that takes a site down

`ALTER TABLE ... ADD COLUMN` without a default is metadata-only and finishes in milliseconds once it has
its `ACCESS EXCLUSIVE` lock. The danger is the **wait**. Lock requests queue in order, and a waiting
exclusive request blocks every later request on that table, including plain `SELECT`s that the
long-running transaction would never have blocked. One forgotten open transaction plus one innocent
migration equals every query on the table hanging, connection pools filling up and the application
going down.

The defence is to make DDL fail fast instead of waiting:

```sql
SET lock_timeout = '2s';
ALTER TABLE txn.products ADD COLUMN note text;   -- fails with 55P03 rather than stalling the table
```

and to retry it in a loop, a few seconds apart, until it gets in. Migration tools in serious shops do
this for every DDL statement, alongside `statement_timeout`, and check `pg_stat_activity` for long
transactions before starting. Week 05's safe-migration rules (and `CREATE INDEX CONCURRENTLY`) exist for
the same reason.

## Common mistakes

- Locking rows in "natural" order (cart order, request order) instead of a global key order.
- Treating a deadlock as a database bug, raising `deadlock_timeout`, or disabling retries.
- Killing the blocked session instead of the blocker.
- Running migrations without `lock_timeout`, or during a long-running report.

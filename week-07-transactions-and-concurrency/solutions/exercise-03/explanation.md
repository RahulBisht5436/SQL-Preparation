# Exercise 3 - Isolation levels and MVCC: explanation

## The matrix, from your own runs (PostgreSQL)

| Anomaly | Read Committed | Repeatable Read | Serializable |
| --- | --- | --- | --- |
| Dirty read | Prevented | Prevented | Prevented |
| Non-repeatable read | **Happens** | Prevented | Prevented |
| Phantom read | **Happens** | Prevented | Prevented |
| Lost update (read, then write back) | **Happens, silently** | Prevented: error `40001` | Prevented: error `40001` |
| Read skew | **Happens** | Prevented | Prevented |
| Write skew | **Happens** | **Happens** | Prevented: error `40001` |

Two things in this table surprise people who learned isolation from the SQL standard:

- The standard allows phantoms at `REPEATABLE READ`. PostgreSQL's `REPEATABLE READ` is really
  **snapshot isolation**: the whole transaction reads one snapshot, taken at its first statement, so
  phantoms cannot appear.
- Snapshot isolation is still not serializable: **write skew** gets through. Only `SERIALIZABLE`
  (Serializable Snapshot Isolation, SSI) catches it.

## 3.1: REPEATABLE READ prevents by aborting

At `REPEATABLE READ`, B's `UPDATE` in 2.3 waited for A, then failed with
`could not serialize access due to concurrent update`. B's snapshot said the stock was 12, but a newer
committed version existed; writing on top of a version you cannot see would be a lost update, so
PostgreSQL refuses. The error has SQLSTATE `40001` (`serialization_failure`), and the fix is always the
same: **roll back and run the whole transaction again**, from the first read. Retrying only the failed
statement would reuse the stale snapshot.

That moves responsibility to the application. A transaction that can get `40001` needs a retry loop
around the *entire* unit of work, with a limit and a little random back-off:

```text
for attempt in 1..5:
    try:
        BEGIN ISOLATION LEVEL REPEATABLE READ (or SERIALIZABLE)
        ... reads and writes ...
        COMMIT
        return
    except SQLSTATE 40001 or 40P01:
        ROLLBACK
        sleep(random(0, 2^attempt) ms)
raise "gave up"
```

Anything non-transactional inside the loop (sending an email, calling a payment API) would run once per
attempt, so it does not belong there. Exercise 7 puts such effects in an outbox instead.

## 3.2: write skew

Each transaction read the same rows (both engineers on call), and each wrote a **different** row. No
two writes touch the same row, so there is no lock conflict and no "concurrent update" for
`REPEATABLE READ` to detect. Each transaction was correct alone; together they broke a rule that
spans rows. Other classic cases: two doctors booking the last slot in different rows, two users
claiming the same username in a system without a unique constraint, two withdrawals from accounts that
share a combined overdraft limit.

`SERIALIZABLE` tracks what each transaction **read** (with predicate locks, `SIReadLock` in `pg_locks`)
as well as what it wrote. It noticed the cycle "A read what B wrote, and B read what A wrote" and
cancelled B with `read/write dependencies among transactions`. The guarantee is strong: if every
transaction runs at `SERIALIZABLE` and is retried on `40001`, the result is the same as some serial
order. The cost is retries, some false positives (it tracks reads in pages and relations as well as
rows), and the rule that **every** participating transaction must use `SERIALIZABLE`.

## 3.3: preventing write skew without SERIALIZABLE

Both fixes turn an invisible read-write conflict into a visible lock conflict:

1. **Lock what you read** (`SELECT ... FOR UPDATE`). B waits on A's locks, and after A commits,
   `READ COMMITTED` re-checks the locked rows against the `WHERE` clause: Rohan's row no longer
   matches, so B counts 1. This works when the rows the rule depends on already exist. It cannot lock
   rows that do not exist yet (the phantom problem), so it does not fix "no two bookings may overlap".
2. **Materialise the conflict**: make every transaction that could break the rule take the same lock
   first, either an advisory lock on an agreed key or a row lock on a parent row (the team, the
   room-day, the account). It is simple and works for inserts too, but every code path must remember
   to take the lock.

The third and best option, when it exists, is a **constraint**: a `UNIQUE` index or an `EXCLUDE`
constraint (Week 05) is checked against all committed and in-progress rows, regardless of snapshots.
"No overlapping bookings" should be an exclusion constraint, not application code.

## 3.4: MVCC in four columns

Every row version (a **tuple**) carries `xmin`, the transaction that created it, and `xmax`, the
transaction that deleted or replaced it (0 if none). An `UPDATE` never overwrites in place: it writes a
new version (new `ctid`, the physical position) and stamps the old one's `xmax`. Each snapshot decides
which version it can see from those two numbers and the list of transactions that were in progress
when it was taken:

- A saw its own new version (`xmin` = its own transaction).
- B saw the old version: its `xmax` belongs to a transaction that had not committed, so to B the row
  was not deleted yet.
- After A committed, B's next statement took a new snapshot and saw the new version.

This is why **readers never block writers and writers never block readers** in PostgreSQL: they
simply look at different versions. Writers still block writers on the same row (Exercise 2.3).

## 3.5: the price of MVCC, and the long transaction

Old versions must be removed eventually. `VACUUM` (usually run by autovacuum) removes versions that no
snapshot can still see. A's open transaction held a snapshot older than B's update, so all 1,000 old
versions of `txn.jobs` were "dead but not yet removable". After A committed, the next `VACUUM` removed
them.

In production, one forgotten session (a script with an open transaction, a BI tool, a replica
running a long query with `hot_standby_feedback` on) holds back cleanup for **every table in the
database**. Tables and indexes bloat, queries slow down, and in the extreme, transaction ID wraparound
protection forces aggressive vacuuming. Monitor `pg_stat_activity.backend_xmin` and `xact_start`, alert
on transactions older than a few minutes, and set `idle_in_transaction_session_timeout`.

## 3.6: consistent multi-query reads

At `READ COMMITTED`, each of the five queries took its own snapshot; when a transfer committed between
two of them, the page counted the transferred money twice or not at all (8 of 40 runs were off). In one
`REPEATABLE READ` transaction all five queries share a snapshot, so the sum is always a total that
really existed.

A **read-only** transaction at `REPEATABLE READ` can never get `40001`, because only writes conflict.
At `SERIALIZABLE`, a read-only transaction can still be cancelled; `SERIALIZABLE READ ONLY DEFERRABLE`
waits (usually briefly) for a snapshot that is guaranteed safe and then never fails, which is the right
mode for long reports and exports. `pg_dump` uses it.

## Other databases

| Database | Default | What its levels really do |
| --- | --- | --- |
| PostgreSQL | Read Committed | RR is snapshot isolation (no phantoms; lost updates abort); Serializable is SSI |
| MySQL InnoDB | Repeatable Read | Plain reads use one snapshot, but `UPDATE` and locking reads see the latest committed row, so a read-then-write **lost update is not detected** at RR; gap and next-key locks block inserts into ranges that locking reads touched |
| SQL Server | Read Committed with locks (readers wait for writers) | `READ_COMMITTED_SNAPSHOT` makes it behave like PostgreSQL's RC (on by default in Azure SQL Database); `SNAPSHOT` isolation aborts conflicting updates (error 3960); Serializable uses range locks |
| Oracle | Read Committed | Its "Serializable" is snapshot isolation, so write skew is possible |

The names are the same; the guarantees are not. When an interviewer asks "what does Repeatable Read
prevent?", the senior answer starts with "in which database?".

## Common mistakes

- Retrying only the failed statement after `40001` instead of the whole transaction.
- Using `SERIALIZABLE` in some code paths and not others: SSI only protects transactions that all run
  at `SERIALIZABLE`.
- Fixing write skew with `FOR UPDATE` when the rule depends on rows that might be inserted.
- Leaving a psql session or a notebook open inside a transaction for hours.

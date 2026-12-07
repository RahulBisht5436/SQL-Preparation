# Exercise 2 - Reproduce the anomalies: explanation

## The one rule behind all four results

In PostgreSQL's default isolation level, `READ COMMITTED`, **each statement sees a snapshot of the data
as committed at the moment that statement started**. Two statements in the same transaction can see
two different databases. Every anomaly in this exercise follows from that sentence.

| Task | What A saw | Name |
| --- | --- | --- |
| 2.1 | 12, then 11 | Non-repeatable read: a row changed between two reads |
| 2.2 | 3, then 4 | Phantom read: the *set* of rows matching a condition changed |
| 2.3 | Final stock 11 after two sales | Lost update: one write silently overwrote another |
| 2.4 | 500.00 + 400.00 = 900.00 | Read skew: two reads from different moments, never true together |
| 2.5 | 12, never B's 0 | No dirty read: PostgreSQL never shows uncommitted data |

## 2.1 and 2.2: are these bugs?

Not on their own. They become bugs when code reads, decides, and then reads again expecting the same
answer: a report that prints a total and then the rows that make it up, or a check ("is there stock?")
followed by a second read that drives the action. The fix is either to read once, or to read at
`REPEATABLE READ` so the whole transaction uses one snapshot (Exercise 3).

Phantoms are the set-level version: you cannot lock a row that does not exist yet, so row locks alone
never prevent them. Preventing phantoms needs a snapshot (`REPEATABLE READ` in PostgreSQL), predicate
locks (`SERIALIZABLE`), or a constraint that makes the conflicting insert fail.

## 2.3: the lost update, step by step

1. Both sessions read 12. Plain `SELECT` takes no locks, so nothing stops this.
2. A updates the row to 11 and holds a **row lock** until it commits.
3. B's `UPDATE` waits for that lock. Writers do block writers on the same row, even under MVCC.
4. A commits. B's update proceeds. In `READ COMMITTED`, an `UPDATE` that waited re-reads the latest
   committed version of the row before applying its change. But B's change is the constant `11`,
   computed from the stale read in step 1, so re-reading the row changes nothing.
5. Two vacuums sold, one recorded. Nobody received an error.

This is the most common concurrency bug in web applications, because it is exactly what an ORM does by
default: load the object, change an attribute in memory, save it. It appears as stock that drifts from
reality, counters that undercount (likes, views, seat bookings) and balances that "lose" a deposit.
Exercise 4 measures how bad it gets under load (on a laptop, about 90% of updates were lost) and fixes
it four ways.

Note what does *not* help: wrapping the code in a transaction. Both sessions here were inside
transactions. Atomicity says each transaction is all-or-nothing; it says nothing about two
transactions overwriting each other.

## 2.4: read skew and why reports need one snapshot

A's two reads were each correct when they ran, but they came from different snapshots, one before the
transfer and one after. Any report, export or backup that reads several tables or rows at
`READ COMMITTED` can produce totals that never existed. The fix is to read everything in one snapshot:
`BEGIN ISOLATION LEVEL REPEATABLE READ` (Exercise 3.6). `pg_dump` does exactly this, which is why a dump
is consistent even while the application keeps writing.

## 2.5: READ UNCOMMITTED is accepted and ignored

The SQL standard allows dirty reads at `READ UNCOMMITTED`. PostgreSQL accepts the syntax, reports
`read uncommitted` in `SHOW transaction_isolation`, and behaves exactly like `READ COMMITTED`. MVCC keeps
the old committed version of every row until no one needs it, so readers can always be given committed
data at no extra cost. SQL Server is different: at `READ UNCOMMITTED` (or with the `NOLOCK` hint) it
really does return uncommitted rows, including rows that are later rolled back.

## Common mistakes

- Running both "sessions" in the lab's **Run** button. Each Run is a separate connection that finishes
  before the next starts, so nothing overlaps. Two terminals are required.
- Typing B's step before A's earlier step has finished. When a statement waits, leave it waiting and
  switch windows; the timeline depends on it.
- Concluding "PostgreSQL has no dirty reads, so it has no concurrency bugs". 2.3 and 2.4 happened at the
  default level with no error.

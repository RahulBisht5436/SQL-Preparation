# Exercise 4 - Fix the lost update: explanation

## Why the naive script loses 90% of its sales

Ten clients run the same three steps as fast as they can. Most of the time several of them have read
the same stock value before any of them writes, so they all write the same "value minus one". Only the
order of the writes is serialised (by the row lock), not the reads that the writes were computed from.
On this laptop 500 sales left the stock at 950: one sale in ten was recorded. The exact number depends
on timing; the fact that it is wrong does not. No client saw an error.

A test suite that runs one request at a time will never find this. A load test with a check of the
final state (here, "stock = 1000 - sales") finds it in seconds.

## The four fixes

| Approach | How it prevents the lost update | Result | Best for |
| --- | --- | --- | --- |
| Atomic `UPDATE ... SET x = x - 1 WHERE x >= 1` | Read, check and write happen in one statement, under the row lock | 500, no failures | Counters, stock, balances: anything expressible as one statement |
| `SELECT ... FOR UPDATE`, then `UPDATE` | The read takes the row lock, so the next reader waits for the new value | 500, no failures | Logic that must run in the application between read and write; short transactions only |
| Optimistic: `WHERE version = :read_version` | The write fails (`UPDATE 0`) if anyone changed the row since it was read | 54 won, 446 must retry; nothing lost | Long "think time" (a user editing a form), low contention, stateless HTTP APIs |
| `REPEATABLE READ` or `SERIALIZABLE` + retry | The database aborts the later writer with `40001` | Correct, but 449 failures without retries | Complex multi-row rules where you cannot easily say what to lock |

### Atomic update: the default answer

`stock_qty = stock_qty - 1` is computed from the row version the `UPDATE` is about to change, after it
has the lock. Under `READ COMMITTED`, a waiting `UPDATE` re-reads the latest committed version and
re-checks its `WHERE` clause before applying (4.6 shows it: B waited, re-checked `stock_qty >= 1` against
0, and updated nothing). So the statement is both race-free and oversell-proof, with one round trip
and no extra locks. `RETURNING` gives the application the new value.

Most ORMs can do this (`F('stock_qty') - 1` in Django, `update_counters` in Rails,
`UPDATE ... SET x = x - 1` in JPQL), but none of them does it by default.

### Pessimistic locking

`FOR UPDATE` makes the read itself exclusive. It is correct and simple, and it is the right tool when
the decision needs data from several rows, or code that cannot be pushed into SQL. Its costs:

- Every buyer of a popular product queues behind the lock holder, so the transaction must be short: no
  network calls, no user interaction, nothing slow between `SELECT ... FOR UPDATE` and `COMMIT`.
- Locking several rows invites deadlocks unless they are always locked in the same order (Exercise 5).
- `FOR NO KEY UPDATE` is a weaker lock that does not block inserts of rows referencing this one through
  a foreign key; use it when you are not changing the key. (A plain `UPDATE` of non-key columns takes
  exactly this lock.)

### Optimistic concurrency

No lock is held while the user (or the service) thinks; the write carries the version it was based on
and fails if that version is stale. This is the standard pattern for HTTP APIs (an `ETag` header plus
`If-Match`, answered with `412 Precondition Failed`) and for editing screens ("this record was changed
by someone else").

Under heavy contention on one row it degrades badly: 446 of 500 attempts lost the race. Each would be
retried, and retries compete again. The proof of correctness is in the table itself: every success
incremented `version` once and sold one unit, so `version - 1 = 1000 - stock_qty`.

Some ORMs support it directly (JPA `@Version`, Rails `lock_version`, Entity Framework concurrency
tokens). PostgreSQL's hidden `xmin` column is sometimes used as a free version number; it works, but it
also changes on updates you did not intend to count, and after `VACUUM FULL` or a restore.

### Isolation level plus retries

`REPEATABLE READ` turned the silent lost update into a loud `40001`, which is progress: nothing was
lost. But with ten clients fighting over one row, 90% of transactions failed, and even 100 retries each
left 12 failures. Retry-based approaches assume conflicts are **rare**. They are excellent for complex
transactions over many rows where collisions are unlikely, and poor for a single hot row, where the
atomic update wins outright.

## Choosing

- A counter, a stock level, a balance: **atomic update**, always.
- A record a person edits in a form: **optimistic** version check, and show a conflict message.
- A multi-step decision on a few rows that must stay consistent: **`FOR UPDATE`** in a short
  transaction, locking in a consistent order.
- Rules spanning many rows, or rows that do not exist yet: a **constraint** if one can express the
  rule; otherwise **`SERIALIZABLE` with a retry loop** around the whole transaction.

## Common mistakes

- Wrapping the naive code in a transaction and believing it is fixed (4.1 already used a transaction).
- Adding `FOR UPDATE` to the read but doing slow work (an HTTP call) before the commit.
- Implementing optimistic locking without checking the affected row count, so conflicts are ignored.
- Retrying only the failed statement after `40001` instead of the whole transaction.
- Relying on `CHECK (stock_qty >= 0)` alone: it stops negative stock, but not lost updates, which never
  go negative.

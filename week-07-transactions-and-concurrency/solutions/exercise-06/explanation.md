# Exercise 6 - A job queue in SQL: explanation

## 6.1: measure the queue by its age

The useful health numbers for any queue are its **depth** (how many items wait) and its **age** (how
long the oldest item has waited). Age is what users feel and what alerts should fire on. ShopSphere's
fulfilment queue has only 4 orders, but the oldest has waited 120 days, which says the queue is not
being worked at all. The fixed `TIMESTAMP '2025-01-01 00:00'` keeps the answer gradable; a real
dashboard uses `now()`.

## 6.2: why the naive worker sends emails twice

The naive worker reads "the oldest queued job" with a plain `SELECT`, which takes no lock, and marks it
afterwards. Four workers running in parallel often read the same job before any of them has marked it,
so they all run it. Its `UPDATE` does not re-check `status = 'queued'` either, so nothing stops the
second claim. Result: 616 jobs ran more than once and 616 jobs never ran, with every transaction
"successful". This is the lost update again, wearing a queue costume.

Adding `AND status = 'queued'` to the `UPDATE` turns duplicates into misses: the losing workers update 0
rows and must try again, often colliding again on the next head-of-queue row. The real fix makes the
claim itself exclusive.

## 6.3: FOR UPDATE SKIP LOCKED

`FOR UPDATE` locks the rows the `SELECT` returns. `SKIP LOCKED` tells it to pass over rows another
transaction has already locked instead of waiting for them. So each worker locks a different job,
nobody waits, and the `UPDATE` in the same statement marks the job as taken. The result: 1,000 runs of
1,000 distinct jobs, faster than the broken version.

Design notes for a production queue:

- **Index only the queued rows.** `CREATE INDEX ... (job_id) WHERE status = 'queued'` stays small no
  matter how many finished jobs accumulate, and gives the claim an index scan that stops at the first
  unlocked row.
- **Delete or archive finished jobs.** A queue table that grows forever gets slower to vacuum.
  Partitioning by day and dropping old partitions (Week 08) is the clean way to do it at scale.
- **Order is approximate.** With several workers, jobs start roughly in `job_id` order, but finish in
  any order. If two jobs must run in sequence (both about the same order), give them the same key and
  claim by key, or make the jobs idempotent so the order does not matter.

## 6.4: why SKIP LOCKED is four times faster

With plain `FOR UPDATE`, all four workers target the same head-of-queue row. One holds it for the
duration of its transaction (here, 5 ms of work); the other three wait. When it commits, the waiters
re-check the row, find it no longer queued, skip it and lock the next one, where they collide again.
The workers effectively run one at a time: 141 jobs per second, against 543 with `SKIP LOCKED`, nearly
4 times more with 4 workers. Both versions were correct; only one of them scales.

## 6.5: leases, retries and dead letters

There are two ways to hold a job while working on it:

| Pattern | How it works | Strength | Weakness |
| --- | --- | --- | --- |
| Hold the lock | Claim with `FOR UPDATE SKIP LOCKED` and keep the transaction open while working; commit at the end | A crashed worker's transaction rolls back, so the job returns to the queue automatically | One open transaction and connection per running job; long jobs hold back `VACUUM` (Exercise 3.5) |
| Lease (this solution) | The claim commits `status = 'running'` with `locked_at`; the work runs outside any transaction; a second transaction records the outcome | Short transactions; works for jobs lasting minutes | Needs a reaper for expired leases, and a job can run twice if a worker is only slow, not dead |

The lease pattern needs three rules:

1. **Back-off with a limit.** Each failure schedules the job later (`run_after` = 30 s, 1 min, 2 min...)
   and, after `max_attempts`, marks it `failed` with `last_error` for a person to look at (a **dead
   letter**). Without a limit, a poison job retries forever.
2. **Only the owner may finish a job.** `WHERE locked_by = :worker` means a worker whose lease was
   reclaimed cannot overwrite the new owner's result.
3. **Leases longer than the slowest job.** If the reaper reclaims a job that is still running, it runs
   twice.

Point 3 is why queue consumers must be **idempotent** no matter what: a job can always run more than
once (a worker can crash after sending the email but before marking the job done). Record an
idempotency key with the side effect (the email provider's message id, a unique constraint on
"order 42 confirmation sent") so a repeat does no harm. Exactly-once *delivery* does not exist across a
network; exactly-once *effects* are built from at-least-once delivery plus idempotent consumers.

## 6.6: advisory locks

An advisory lock is a lock on a number that means whatever your application decides it means. The
database enforces nothing about tables; it only guarantees that two sessions cannot hold the same key at
once. `pg_try_advisory_lock` returns immediately with `true` or `false`, so the second cron instance
skips the job instead of queueing behind the first.

- **Session-level** locks (`pg_advisory_lock`) last until unlocked or until the connection closes. A
  crashed process releases its lock automatically, which is the reason to prefer this over a "lock row"
  in a table.
- **Transaction-level** locks (`pg_advisory_xact_lock`) release at commit or rollback, and are the only
  safe kind behind a connection pooler in transaction mode, where consecutive transactions may run on
  different server connections.
- The key is a `bigint` (or two `int`s). `hashtext('...')` turns a readable name into one; collisions are
  unlikely but possible, so large systems reserve ranges of keys per purpose.

## When not to use the database as a queue

A `SKIP LOCKED` queue comfortably handles thousands of jobs per second and has a property dedicated
brokers lack: the job is created **in the same transaction** as the data change that caused it, so
there is never an order without its confirmation job, or a job for an order that rolled back. Move to a
dedicated broker (RabbitMQ, SQS, Kafka) when you need fan-out to many consumers, very high throughput,
long retention or cross-team streaming, and even then the outbox pattern (Exercise 7) usually stays.

## Common mistakes

- Selecting the next job without a lock, then updating it.
- `FOR UPDATE` without `SKIP LOCKED`: correct, but serialises the workers.
- Keeping a transaction open for the whole job when jobs take minutes.
- No attempt limit, so one poison message retries forever.
- Assuming a job runs exactly once and making the consumer non-idempotent.

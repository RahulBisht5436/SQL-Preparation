# Week 07 Concepts - Transactions and Concurrency

A query that is correct for one user can be wrong for two. This week is about what happens when many
sessions read and write the same rows at the same moment: what the database guarantees, what it
leaves to you, and the patterns that keep data correct under load and under retries. Each part starts
in plain English, then gets precise, then looks at production systems.

Every behaviour in this file was reproduced on the lab's PostgreSQL 17 with two sessions, and every
number was measured with `pgbench` on the `txn` practice schema (see the [README](README.md) to build
it). Your timings will differ; the outcomes will not.

---

# Part 1 - Transactions and ACID

## 1. In plain English: why transactions exist

Moving 100 from account 1 to account 3 is two writes: take 100 from one, add 100 to the other. If the
server crashes between them, or the second write fails a check, money has vanished. If someone reads
both balances between the two writes, they see a total that never existed.

A **transaction** groups several statements into one unit that either happens completely or not at
all, and that other sessions see either before or after, never halfway. In SQL:

```sql
BEGIN;
UPDATE txn.accounts SET balance = balance - 100 WHERE account_id = 1;
UPDATE txn.accounts SET balance = balance + 100 WHERE account_id = 3;
INSERT INTO txn.transfers (from_account, to_account, amount) VALUES (1, 3, 100);
COMMIT;
```

If anything fails before `COMMIT`, `ROLLBACK` (or a dropped connection) undoes all of it.

## 2. Autocommit, BEGIN, COMMIT and ROLLBACK

- **Autocommit**: a statement typed outside `BEGIN` is its own transaction and commits immediately.
  This is the default in psql and in most drivers. Two autocommitted `UPDATE`s are two transactions,
  so a failure in the second leaves the first in place. In Exercise 1.4, crediting account 2 before
  debiting account 5 (which had too little money) created 150 out of nothing: the total went from
  2,000 to 2,150.
- **`BEGIN` ... `COMMIT`**: everything in between is one transaction. Inside it, your own changes are
  visible to you and invisible to everyone else until `COMMIT`.
- **`ROLLBACK`** discards everything since `BEGIN`.
- **Aborted state**: in PostgreSQL, after any error inside a transaction, every further statement
  fails with `ERROR: current transaction is aborted, commands ignored until end of transaction block`,
  and `COMMIT` turns into `ROLLBACK`. PostgreSQL will not let you commit half of a failed unit by
  accident. (MySQL and SQL Server, by default, roll back only the failed statement and let the
  transaction continue, which is easier to get wrong.)

Drivers and frameworks wrap this for you (`with conn.transaction():`, `@Transactional`,
`BEGIN ... COMMIT` around a request). Know where your framework starts and ends transactions, because a
transaction that spans an HTTP call or a user's think-time is a bug (section 18).

## 3. Savepoints

A **savepoint** marks a point inside a transaction that you can roll back to without abandoning the
whole transaction:

```sql
BEGIN;
SAVEPOINT line_2;
UPDATE txn.stock SET qty = qty - 2 WHERE warehouse_id = 1 AND product_id = 2;
-- error? ROLLBACK TO SAVEPOINT line_2; and carry on with the next line
RELEASE SAVEPOINT line_2;
COMMIT;
```

Exercise 1.5 moved three stock lines in one transaction and skipped the one that broke a check
constraint, without losing the other two. Drivers use savepoints to implement "nested transactions".
They are not free in PostgreSQL: each one is a subtransaction, and hundreds of them in one transaction
(a savepoint per row in a loop) can slow the whole server down. Use them for a handful of
"try this part" steps, not per row.

## 4. ACID, precisely

| Letter | Plain English | Precisely | What it does **not** promise |
| --- | --- | --- | --- |
| **Atomicity** | All or nothing | On error, crash or `ROLLBACK`, every change of the transaction is undone. | That anything outside the database (an email, an API call) is undone. |
| **Consistency** | The rules still hold | Every committed transaction moves the database from one valid state to another, as defined by its constraints. | Rules you did not declare. The database enforces `CHECK`, `UNIQUE`, foreign keys; "at least one engineer on call" is yours. |
| **Isolation** | Concurrent transactions do not interfere | Each transaction behaves *as if* it ran alone, to the degree set by the isolation level. | Full isolation at the default level. Most databases default to Read Committed (Part 3). |
| **Durability** | Committed means saved | Once `COMMIT` returns, the change survives a crash. PostgreSQL writes it to the write-ahead log (WAL) and flushes it to disk first. | Survival of a lost disk or data centre. That needs replicas and backups (Week 08). |

Two senior points:

- **Consistency is mostly the application's job.** The database can only enforce invariants it knows
  about. Every rule you can express as a constraint, express as a constraint (Week 05); the rest
  needs the techniques in Parts 3 and 4.
- **Isolation is a dial, not a switch**, and the default is not the strongest setting. Most of this
  week is about that dial.

## 5. Durability and what happens on a crash

PostgreSQL appends every change to the **WAL** before it changes data pages, and at `COMMIT` waits
until the WAL record is on disk (`fsync`). After a crash, it replays the WAL from the last checkpoint.
Uncommitted work has no commit record, so it is simply never seen.

The same applies to a connection that disappears: in Exercise 1.6, a session that set the vacuum's
stock to 0 and was killed before committing left the stock unchanged. The opposite case is the
dangerous one: a client that is still connected but has stopped talking, **idle in transaction**,
holding locks and an old snapshot indefinitely. `idle_in_transaction_session_timeout` ends such
sessions; set it on application roles.

`synchronous_commit = off` lets `COMMIT` return before the WAL flush: much faster, and a crash can lose
the last fraction of a second of commits (never corrupt data). It is a reasonable choice for, say,
click tracking, and never for payments.

---

# Part 2 - The anomalies

## 6. In plain English: what goes wrong with two users

Two people open the same shared spreadsheet, both see "12 vacuums in stock", both sell one and type
"11". The sheet says 11; 10 are in the warehouse. Nobody saw an error. Databases are subject to the same
problems, and the anomalies below are their names. Each one was reproduced in Exercise 2 with two
sessions, A and B, at PostgreSQL's default level.

## 7. Dirty read

A reads a change that B has made but not committed. If B rolls back, A acted on data that never
existed.

**PostgreSQL never allows dirty reads**, at any level. `READ UNCOMMITTED` is accepted as syntax and
behaves exactly like `READ COMMITTED` (Exercise 2.5: A still read 12). SQL Server and MySQL do
allow dirty reads at `READ UNCOMMITTED`, and SQL Server's `WITH (NOLOCK)` hint is the same thing: it
can also return rows twice or skip them during page splits. Treat `NOLOCK` in a code review as a bug.

## 8. Non-repeatable read and phantom read

- **Non-repeatable read**: A reads a row twice in one transaction and gets different values, because B
  updated and committed in between (12, then 11, in Exercise 2.1).
- **Phantom read**: A runs the same query twice and gets a different *set* of rows, because B inserted
  or deleted matching rows in between (3 accounts with `balance >= 300`, then 4, in Exercise 2.2).

Both happen at `READ COMMITTED` because **each statement takes a new snapshot** of committed data. That
is often fine (a page showing the latest stock), and wrong whenever a transaction makes a decision from
two reads that must agree.

## 9. Lost update

Both sessions read a value, compute a new one in the application, and write it back. The second write
overwrites the first:

```mermaid
sequenceDiagram
    participant A as Session A
    participant DB as products (stock 12)
    participant B as Session B
    A->>DB: SELECT stock_qty  → 12
    B->>DB: SELECT stock_qty  → 12
    A->>DB: UPDATE SET stock_qty = 11
    A->>DB: COMMIT
    B->>DB: UPDATE SET stock_qty = 11 (waits for A, then runs)
    B->>DB: COMMIT
    Note over DB: Two sold, stock says 11. No error anywhere.
```

This is the most common concurrency bug in real applications, because it is the natural shape of ORM
code: `product = repo.get(7); product.stock -= 1; repo.save(product)`. Under load it is dramatic: in
Exercise 4.1, 10 clients made 500 sales of the Wireless Mouse and the stock fell from 1,000 to only
**950**. 450 sales were lost.

## 10. Read skew and write skew

- **Read skew**: A reads two related rows at different moments and sees a combination that never
  existed. A read account 1 (500), B moved 100 from account 1 to account 2 and committed, then A read
  account 2 (400): A's total was 900 instead of 800 (Exercise 2.4). A report built from several queries
  has this problem: in Exercise 3.6, 8 of 40 statement pages built from five per-account queries during
  live transfers showed the wrong total.
- **Write skew**: two transactions read the same data, make a decision from it, and each write
  **different** rows, together breaking a rule that spans rows. Rohan and Sneha are on call; the rule
  is "at least one must be". Each counts 2 on call and takes themselves off. Nobody is on call
  (Exercise 3.2). Because the writes touch different rows, no lock ever conflicts.

Write skew is the anomaly people forget, and it is behind double bookings, overdrafts across linked
accounts, and duplicate usernames in systems without a unique constraint.

---

# Part 3 - Isolation levels and MVCC

## 11. The four standard levels

The SQL standard defines four levels by which anomalies they forbid. PostgreSQL implements them like
this (Exercise 3 built this table from real runs):

| Anomaly | Read Committed (default) | Repeatable Read | Serializable |
| --- | --- | --- | --- |
| Dirty read | Prevented | Prevented | Prevented |
| Non-repeatable read | Happens | Prevented | Prevented |
| Phantom read | Happens | Prevented | Prevented |
| Lost update (read, then write back) | **Happens silently** | Prevented: error `40001` | Prevented: error `40001` |
| Read skew | Happens | Prevented | Prevented |
| Write skew | Happens | **Happens** | Prevented: error `40001` |

`READ UNCOMMITTED` is treated as `READ COMMITTED`. Set the level per transaction:

```sql
BEGIN ISOLATION LEVEL REPEATABLE READ;
-- or, as the first statement after BEGIN:
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
```

The pattern to notice: the stronger levels do not make transactions wait their turn. They let them run
and then **abort** one of them with SQLSTATE `40001` (`serialization_failure`). Choosing a stronger
level means writing retry code (section 15).

## 12. MVCC: row versions instead of read locks

PostgreSQL uses **multi-version concurrency control**. An `UPDATE` never overwrites a row in place: it
writes a **new version** of the row and marks the old one as replaced. Every version carries two hidden
columns:

- `xmin`: the transaction that created this version.
- `xmax`: the transaction that deleted or replaced it (0 if nobody has).

```mermaid
flowchart LR
    V1["Version 1<br/>balance 500<br/>xmin 900, xmax 951"] -->|"UPDATE by txn 951"| V2["Version 2<br/>balance 400<br/>xmin 951, xmax 0"]
    S1["Snapshot taken before 951 committed"] -.->|"sees"| V1
    S2["Snapshot taken after 951 committed"] -.->|"sees"| V2
```

A **snapshot** records which transactions had committed when it was taken. To decide whether you can
see a version, PostgreSQL checks: did `xmin` commit before my snapshot, and has `xmax` not? In Exercise
3.4, while A's update was uncommitted, A saw its new version and B saw the old one; after A committed,
B's next statement saw the new one.

The consequences:

- **Readers never block writers, and writers never block readers.** They look at different versions.
  Writers do block writers on the same row: the second `UPDATE` waits until the first transaction ends.
- **Isolation levels differ only in when snapshots are taken.** `READ COMMITTED` takes a new snapshot
  for every statement; `REPEATABLE READ` and `SERIALIZABLE` take one at the transaction's first
  statement and keep it.
- **Old versions pile up** and have to be cleaned (section 14).

## 13. Read Committed in detail: the re-check

When an `UPDATE` at `READ COMMITTED` finds that its target row is being changed by another transaction,
it waits. When that transaction commits, PostgreSQL does not fail: it **re-reads the newest version of
that row and re-evaluates the `WHERE` clause** against it.

That is what makes a single conditional statement safe:

```sql
UPDATE txn.products SET stock_qty = stock_qty - 1
WHERE  product_id = 13 AND stock_qty >= 1;
```

In Exercise 4.6, with one Espresso Machine left, A ran this and B ran it while A's transaction was
still open. B waited; when A committed, B re-checked `stock_qty >= 1` against the new version (0) and
reported `UPDATE 0`. One sale, no oversell, no error. The same rule is what made the lost update in
section 9 possible: the re-check only applies to the row being updated, not to values the application
read earlier and carried over in a variable.

## 14. Repeatable Read is snapshot isolation

PostgreSQL's `REPEATABLE READ` is **snapshot isolation**: the whole transaction reads from one
snapshot. That is stronger than the standard asks for (it also prevents phantoms), and it has a rule
for writes: if you try to update a row that someone else changed and committed after your snapshot
was taken, you get

```text
ERROR:  could not serialize access due to concurrent update
```

because writing over a version you could not see would be a lost update. In Exercise 4.5, the naive
read-then-write script at `REPEATABLE READ` lost nothing, but **449 of 500** transactions failed. With
pgbench retrying them (`--max-tries=100`), 2,566 retries were needed and 12 still gave up. Snapshot
isolation turns a silent bug into a loud one; it does not make contention go away.

What snapshot isolation does **not** catch is write skew: the on-call engineers each wrote a different
row, so there was no concurrent update to detect (Exercise 3.2).

**Read-only reports**: a `REPEATABLE READ READ ONLY` transaction sees one consistent snapshot and can
never get a serialization error, since only writes conflict. It is the fix for read skew in reports
(Exercise 3.6: 0 wrong totals out of 40).

## 15. Serializable and retries

`SERIALIZABLE` in PostgreSQL (since 9.1) is **Serializable Snapshot Isolation (SSI)**. On top of
snapshot isolation, it tracks what each transaction **read** (predicate locks, shown as `SIReadLock` in
`pg_locks`) and looks for dangerous cycles: "A read something B wrote, and B read something A wrote".
When it finds one, it cancels a transaction:

```text
ERROR:  could not serialize access due to read/write dependencies among transactions
DETAIL: Reason code: Canceled on identification as a pivot, during write.
```

The guarantee: if **every** transaction runs at `SERIALIZABLE` and failed ones are retried, the result
equals some one-at-a-time order. You no longer need to reason about anomalies at all. The costs are
tracking overhead, some false positives (it tracks reads at page and table granularity too) and
retries. A transaction at a lower level is not protected, so the rule is "all or none".

Every transaction that can get `40001` (or the deadlock code `40P01`) needs a retry loop around the
**whole** unit of work, because the snapshot it read is stale:

```text
for attempt in 1..5:
    try:
        BEGIN ISOLATION LEVEL SERIALIZABLE
        ... all reads and writes ...
        COMMIT
        return
    except SQLSTATE 40001 or 40P01:
        ROLLBACK
        sleep(random(0, 2^attempt) ms)      # jitter, so the retries do not collide again
raise "gave up"
```

Nothing non-transactional (emails, API calls) may happen inside the loop, because it would run once per
attempt.

## 16. The price of MVCC: VACUUM and long transactions

Old row versions must be removed once no snapshot can see them. **`VACUUM`** does that, and
**autovacuum** runs it automatically when enough rows of a table have changed. It marks the space as
reusable (the file rarely shrinks), updates the visibility map (Week 06's index-only scans) and freezes
old rows.

A long-running transaction holds an old snapshot, and nothing newer than it can be cleaned **in any
table of the database**. In Exercise 3.5, while A held a `REPEATABLE READ` transaction open, B updated
all 1,000 jobs and `VACUUM` reported `1000 are dead but not yet removable`; after A committed, it
reported `1000 removed`. In production, the forgotten session is a BI tool, a notebook, a migration
script waiting for input, or a replica running a long query with `hot_standby_feedback` on. Tables
and indexes bloat and every query slows down.

**Transaction ID wraparound**: transaction IDs are 32-bit counters. To keep comparing them correctly,
`VACUUM` must "freeze" old rows before the counter wraps around (about 2 billion transactions).
If freezing falls far enough behind, PostgreSQL first runs aggressive anti-wraparound vacuums and,
in the extreme, refuses new transactions until a vacuum completes. It is rare, but it has taken down
large companies' databases, almost always because a long transaction or a misconfigured autovacuum
stopped freezing for weeks.

What to do:

- Keep transactions short. Never wait for a user or a network call inside one.
- Set `idle_in_transaction_session_timeout` for application roles.
- Alert on `now() - xact_start` in `pg_stat_activity` above a few minutes, and on
  `age(datfrozenxid)` in `pg_database`.

## 17. Other databases

| Database | Default | What its levels really do |
| --- | --- | --- |
| PostgreSQL | Read Committed | RR is snapshot isolation (no phantoms; lost updates abort); Serializable is SSI |
| MySQL InnoDB | Repeatable Read | Plain reads use one snapshot, but `UPDATE` and locking reads see the latest committed row, so a read-then-write lost update is **not** detected at RR. Gap and next-key locks block inserts into ranges a locking read touched. Old versions live in undo logs rather than in the table. |
| SQL Server | Read Committed, with locks (readers wait for writers) | `READ_COMMITTED_SNAPSHOT` makes it behave like PostgreSQL's RC (on by default in Azure SQL Database); `SNAPSHOT` isolation aborts conflicting updates (error 3960); Serializable uses range locks |
| Oracle | Read Committed | Its "Serializable" is snapshot isolation, so write skew is possible |

The names are the same; the guarantees are not. When an interviewer asks "what does Repeatable Read
prevent?", the senior answer starts with "in which database?". Martin Kleppmann's
[Hermitage](https://github.com/ept/hermitage) project tests each anomaly in each database.

---

# Part 4 - Fixing races: statements, locks and deadlocks

## 18. Four ways to fix a lost update

Exercise 4 fixed the 1,000-mouse race four ways. Each run was 10 clients x 50 sales; the stock must end
at 500.

| Approach | How | Final stock | Failed | Notes |
| --- | --- | --- | --- | --- |
| Naive read, then write | `SELECT`, compute, `UPDATE SET stock = :value` | 950 | 0 | 450 sales silently lost |
| **Atomic statement** | `UPDATE ... SET stock_qty = stock_qty - 1 WHERE ... AND stock_qty >= 1` | 500 | 0 | One round trip, no lock held across statements |
| **Pessimistic lock** | `SELECT ... FOR UPDATE`, then `UPDATE` | 500 | 0 | Others wait; the lock is held until `COMMIT` |
| **Optimistic version** | `UPDATE ... SET version = version + 1 WHERE version = :read_version` | 946 | 0 | Nothing lost, but only **54** of 500 attempts won; the rest got `UPDATE 0` and must retry or report a conflict |
| Repeatable Read | Naive script at `REPEATABLE READ` | 949 | 449 | Nothing lost (the 51 that committed sold 51), but nearly everything aborted |

How to choose:

- **A counter or a quantity**: one atomic, conditional statement. It is the fastest and simplest, and
  the condition (`stock_qty >= 1`) enforces the business rule at the same time. Back it with a
  `CHECK (stock_qty >= 0)` constraint as a safety net.
- **Logic that must read, decide, then write several things** (a checkout that reads prices, stock and
  a customer's credit): `SELECT ... FOR UPDATE` on the rows the decision depends on, in a short
  transaction.
- **A record a user edits for minutes** (a product page in an admin tool): optimistic concurrency.
  You cannot hold a lock while someone types. Read `version` with the form, update with
  `WHERE version = :version`, and on `UPDATE 0` show "someone else changed this; reload". HTTP's
  `ETag` and `If-Match` headers are the same idea.
- **Complex rules across many rows**, or a team that cannot reason about every race: `SERIALIZABLE`
  everywhere, with a retry loop.

The optimistic result deserves a second look: under heavy contention on one row, optimistic
concurrency wastes most of its work. It shines when conflicts are rare.

## 19. Row locks

```sql
SELECT ... FOR UPDATE;              -- I will update or delete these rows; everyone else waits
SELECT ... FOR NO KEY UPDATE;       -- I will update them but not their key (what UPDATE takes)
SELECT ... FOR SHARE;               -- nobody may change them until I finish; others may share
SELECT ... FOR KEY SHARE;           -- nobody may delete them or change their key (foreign key checks)
SELECT ... FOR UPDATE NOWAIT;       -- fail immediately instead of waiting
SELECT ... FOR UPDATE SKIP LOCKED;  -- skip rows someone else holds (queues, Part 5)
```

Row locks are held **until the transaction ends**; there is no way to release one early. PostgreSQL
stores them in the row itself (in `xmax`), so locking a million rows does not fill a lock table and
never escalates to a table lock, unlike SQL Server.

`FOR KEY SHARE` explains a classic surprise: inserting an order line takes a `KEY SHARE` lock on the
referenced product (the foreign key check), which blocks a concurrent `DELETE` of that product but not
an ordinary `UPDATE` of its price.

## 20. Table locks and the lock queue

Every statement also takes a table-level lock. Most are weak and compatible with each other:

| Lock mode | Taken by | Conflicts with |
| --- | --- | --- |
| `ACCESS SHARE` | `SELECT` | `ACCESS EXCLUSIVE` only |
| `ROW EXCLUSIVE` | `INSERT`, `UPDATE`, `DELETE`, `MERGE` | `SHARE` and stronger |
| `SHARE UPDATE EXCLUSIVE` | `VACUUM`, `ANALYZE`, `CREATE INDEX CONCURRENTLY` | Itself and stronger |
| `SHARE` | `CREATE INDEX` (not concurrently) | Writes |
| `ACCESS EXCLUSIVE` | Most `ALTER TABLE`, `DROP`, `TRUNCATE`, `VACUUM FULL` | **Everything, including `SELECT`** |

The dangerous part is the **lock queue**. Locks are granted in arrival order:

```mermaid
sequenceDiagram
    participant A as A (open transaction)
    participant T as txn.products
    participant B as B (ALTER TABLE)
    participant C as C, D, E... (SELECT)
    A->>T: UPDATE one row (holds ROW EXCLUSIVE)
    B->>T: wants ACCESS EXCLUSIVE, waits for A
    C->>T: wants ACCESS SHARE, waits behind B
    Note over T: Every query on the table now waits for A to finish
```

`ALTER TABLE ... ADD COLUMN` takes milliseconds to run, but while it waits for A, every new query on
the table queues behind it. With a connection pool, that is an outage in seconds. The fix is to make
DDL give up quickly and retry:

```sql
SET lock_timeout = '2s';
ALTER TABLE txn.products ADD COLUMN note text;
-- ERROR: canceling statement due to lock timeout  → the queue drains; retry later
```

Exercise 5.5 reproduced this: C waited behind B, B failed after 2 seconds, and C completed.

## 21. Deadlocks

A deadlock is a cycle of waits: A holds row 1 and wants row 2, B holds row 2 and wants row 1.

```mermaid
flowchart LR
    A["Session A<br/>holds account 1"] -->|"waits for"| R2["account 2"]
    B["Session B<br/>holds account 2"] -->|"waits for"| R1["account 1"]
    R2 -.->|"held by"| B
    R1 -.->|"held by"| A
```

Neither can proceed, so waiting is pointless. PostgreSQL checks for cycles after a session has waited
`deadlock_timeout` (1 second by default), and cancels one of them:

```text
ERROR:  deadlock detected
DETAIL: Process 812 waits for ShareLock on transaction 1043; blocked by process 815.
        Process 815 waits for ShareLock on transaction 1042; blocked by process 812.
HINT:   See server log for query details.
CONTEXT: while updating tuple (0,1) in relation "accounts"
```

The cancelled transaction gets SQLSTATE `40P01` and must be retried; the other proceeds. A deadlock is
not data corruption, but each one costs a second of waiting and a retry, and under load they compound.
In Exercise 5.4, 4 clients doing 50 random transfers each hit **13 deadlocks** at 17 transactions per
second. With the same work at 10 clients x 200, the run took over four minutes.

**The fix is a global lock order**: every transaction that locks several rows locks them in the same
order (for example ascending primary key). A cycle then cannot form. The fixed transfer script first
ran `SELECT 1 FROM txn.accounts WHERE account_id IN (:a, :b) ORDER BY account_id FOR UPDATE`, and got
**0 deadlocks at 870 transactions per second**, about 50 times faster. Other ways to reduce deadlocks:
keep transactions short, touch fewer rows, and update in one statement where possible.

## 22. Finding who blocks whom

```sql
SELECT blocked.pid                    AS blocked_pid,
       now() - blocked.query_start    AS waiting_for,
       blocked.query                  AS blocked_query,
       blocking.pid                   AS blocking_pid,
       blocking.state                 AS blocking_state,
       blocking.query                 AS blocking_query
FROM   pg_stat_activity AS blocked
JOIN   LATERAL unnest(pg_blocking_pids(blocked.pid)) AS b(pid) ON true
JOIN   pg_stat_activity AS blocking ON blocking.pid = b.pid;
```

`pg_blocking_pids` does the hard work of reading `pg_locks`. If the blocker is `idle in transaction`,
it is usually an application that forgot to commit. `pg_cancel_backend(pid)` cancels its current
query; `pg_terminate_backend(pid)` ends the session and rolls its transaction back. A regular role
can do this only to its own sessions (or with the `pg_signal_backend` role).

---

# Part 5 - Queues and advisory locks

## 23. A job queue in a table

Many systems need a queue: emails to send, images to resize, webhooks to deliver. If the jobs already
live in PostgreSQL, a table can be the queue, with no extra infrastructure, and with the huge advantage
that enqueuing a job commits atomically with the business change that caused it.

The naive worker is broken:

```sql
SELECT job_id FROM txn.jobs WHERE status = 'queued' ORDER BY job_id LIMIT 1;   -- two workers get the same id
UPDATE txn.jobs SET status = 'running' WHERE job_id = :id;
```

In Exercise 6.2, 4 naive workers made 1,000 runs but processed only **384 distinct jobs**: 616 emails
were sent twice and 616 jobs were still queued.

Adding `FOR UPDATE` makes it correct but serial: every worker tries to lock the *same* first row, so
they queue behind each other. **`SKIP LOCKED`** makes each worker skip rows that another worker holds
and take the next free one:

```sql
UPDATE txn.jobs
SET    status = 'running', attempts = attempts + 1, locked_by = :worker, locked_at = now()
WHERE  job_id = (SELECT job_id FROM txn.jobs
                 WHERE  status = 'queued' AND run_after <= now()
                 ORDER  BY job_id
                 LIMIT  1
                 FOR UPDATE SKIP LOCKED)
RETURNING job_id, payload;
```

With 5 ms of work per job, 4 workers with plain `FOR UPDATE` reached 141 jobs per second (28 ms
latency) and with `SKIP LOCKED` 543 (7 ms). A partial index on queued jobs
(`WHERE status = 'queued'`) keeps finding the next job fast as finished jobs accumulate.

## 24. Retries, leases and dead workers

A production queue needs three more things, all built in Exercise 6.5:

- **Retry with back-off**: on failure, set `status = 'queued'` and `run_after = now() + interval` that
  grows with `attempts` (30 seconds, 1 minute, ...), and `status = 'failed'` after `max_attempts`.
- **Leases**: a worker that crashes after claiming a job leaves it `running`. A reaper resets jobs whose
  `locked_at` is older than the longest a job should take. This means a job can run twice (the first
  worker might be slow, not dead), so **jobs must be idempotent**.
- **Short transactions**: claim and commit, do the work outside a transaction, then record the result.
  Holding the row lock for the whole job is simpler but keeps a transaction open for as long as the
  job runs, with all the problems of section 16.

A table queue is a good fit up to thousands of jobs per second. Beyond that, or for fan-out to many
consumers, use a broker (Kafka, RabbitMQ, SQS), usually fed by an outbox (section 27).

## 25. Advisory locks

An **advisory lock** is a lock on a number that means whatever your application decides it means. The
database does not attach it to any row:

```sql
SELECT pg_try_advisory_lock(hashtext('nightly-cleanup'));   -- true: you have it; false: someone else does
-- ... do the work ...
SELECT pg_advisory_unlock(hashtext('nightly-cleanup'));
```

- **Session-level** locks (`pg_advisory_lock`, `pg_try_advisory_lock`) last until unlocked or until the
  session ends. They stack: locking twice in one session needs two unlocks.
- **Transaction-level** locks (`pg_advisory_xact_lock`) are released at `COMMIT` or `ROLLBACK`, which
  is harder to get wrong.

Typical uses: "only one instance of this cron job at a time" (Exercise 6.6), serialising migrations,
and making write skew impossible by having every code path that could break a rule take the same lock
first (Exercise 3.3). Be careful with connection poolers in transaction mode (PgBouncer): a
session-level lock taken on one server connection may be released or held by a different client.

---

# Part 6 - Beyond one transaction

## 26. Idempotency: exactly-once effects

Networks fail in the worst possible place: the client sends "place order", the server commits, and the
response is lost. The client cannot tell whether the order exists, so it retries. Without protection,
the customer is charged twice.

Exactly-once **delivery** is impossible over an unreliable network. What you can build is an
exactly-once **effect**: the client retries until it gets an answer (at-least-once), and the server
makes the operation **idempotent**, so running it twice has the same effect as once. The standard tool
is an **idempotency key**: the client generates a unique key per logical operation and sends it with
every retry. The server records the key in the same transaction as the work:

```mermaid
flowchart TD
    R["Request with key K"] --> I{"INSERT key K<br/>ON CONFLICT DO NOTHING"}
    I -->|"inserted: first time"| W["Reserve stock, create order,<br/>write outbox event,<br/>store the response"]
    W --> C["COMMIT, return the response"]
    I -->|"conflict: seen before"| S{"Same arguments?"}
    S -->|"yes"| P["Return the stored response"]
    S -->|"no"| E["Error: key reused<br/>for a different request"]
```

The **primary key** on the key column is what makes it safe under concurrency: if two copies of the
same request arrive at the same moment, the second `INSERT` waits for the first transaction, then sees
the conflict. In Exercise 7.4, 100 concurrent calls with 30 different keys produced exactly 10 orders
for 10 units of stock, every key got exactly one stored answer, and none was processed twice.

`INSERT ... ON CONFLICT` is also the race-free "get or create". The alternative,
`SELECT` then `INSERT` if missing, lets two sessions both see "missing", and one then fails with a
unique violation (or, without a unique constraint, inserts a duplicate).

## 27. The transactional outbox

After the order commits, other systems must hear about it: payment capture, the confirmation email,
analytics. Two naive options are both wrong:

- **Publish inside the transaction**: the message goes out, then the transaction rolls back. Other
  systems act on an order that does not exist.
- **Publish after commit**: the process crashes between the commit and the publish. The order exists and
  nobody ever hears about it.

The **outbox pattern** writes the event into an `outbox` table **in the same transaction** as the
order, so both commit or neither does. A separate **relay** reads unpublished events, publishes them
and marks them published:

```mermaid
flowchart LR
    subgraph TX["One database transaction"]
        O["INSERT order"] --> E["INSERT outbox event"]
    end
    TX --> RL["Relay: SELECT ... FOR UPDATE SKIP LOCKED<br/>publish, then mark published"]
    RL --> MQ["Message broker"]
    MQ --> CS["Consumer: dedupe on event_id"]
```

The relay can crash after publishing and before marking, so an event can be published twice: delivery
is **at least once**, and every consumer must deduplicate (an "inbox" table keyed by event id, with
`ON CONFLICT DO NOTHING`). Change data capture tools such as Debezium implement the relay by reading
the WAL instead of polling the table.

## 28. Why not a distributed transaction?

**Two-phase commit (2PC)** coordinates a transaction across several databases: every participant
first *prepares* (promises it can commit), then the coordinator tells all of them to commit.
PostgreSQL supports it (`PREPARE TRANSACTION`, off by default via `max_prepared_transactions = 0`).
It is rarely the answer between services:

- **Blocking**: if the coordinator dies after the prepare, participants hold locks until it comes back.
  A forgotten prepared transaction also blocks `VACUUM`, like a long transaction.
- **Availability**: every participant must be up for anything to commit, so you multiply failure
  probabilities.
- **Reach**: a payment provider's HTTP API cannot take part in your 2PC anyway.

## 29. Sagas: consistency through compensation

A **saga** splits a business process across services into local transactions, each publishing an
event that triggers the next. When a later step fails, earlier steps are undone by **compensating
actions**, not rollback: the stock reservation is released, the payment is refunded, the customer gets
an apology email. Compensations must be idempotent too, because their triggering events can arrive
twice.

For the checkout in Exercise 7: reserve stock, create the order and write `order.placed` to the outbox
in one local transaction; the payment service captures payment and publishes `payment.captured` or
`payment.declined`; on a decline, a local transaction cancels the order and returns the stock. The
system is **eventually consistent**: for a moment, stock is reserved for an order that will be
cancelled. The design question is never "how do I avoid that window?" but "is every intermediate
state valid, visible to the right people, and recoverable?".

## 30. Choosing a strategy

| Situation | Use |
| --- | --- |
| Change a counter or a quantity | One conditional `UPDATE` |
| Read, decide, then write a few rows | `SELECT ... FOR UPDATE` in a short transaction, rows locked in a fixed order |
| A rule over rows that may not exist yet (no double booking) | A `UNIQUE` or `EXCLUDE` constraint, or an advisory or parent-row lock |
| A record edited by a person for minutes | Optimistic concurrency with a version column |
| Many complex rules, many developers | `SERIALIZABLE` everywhere, plus retries |
| A consistent multi-query report | `REPEATABLE READ READ ONLY` |
| Workers sharing a queue | `FOR UPDATE SKIP LOCKED` |
| One instance of a job at a time | An advisory lock |
| A client that may retry | An idempotency key with a unique constraint |
| Telling other systems about a change | The outbox pattern, consumers that deduplicate |
| A process across services | A saga with idempotent compensations, not 2PC |

---

## Key takeaways

1. A transaction makes several changes all-or-nothing and invisible to others until `COMMIT`. In
   PostgreSQL, any error aborts the whole transaction.
2. PostgreSQL's default is `READ COMMITTED`: every statement sees the latest committed data. That allows
   non-repeatable reads, phantoms, read skew, write skew and, most commonly, the lost update.
3. MVCC keeps row versions so that readers and writers do not block each other. The price is
   `VACUUM`, and a long transaction that stops it for the whole database.
4. `REPEATABLE READ` is snapshot isolation; `SERIALIZABLE` is SSI. Both prevent anomalies by
   **aborting** transactions with `40001`, so they require retrying the whole transaction.
5. Fix the lost update with one atomic statement where you can; use `FOR UPDATE` for read-decide-write,
   and version columns for long edits.
6. Deadlocks come from inconsistent lock order. Lock rows in a global order; set `lock_timeout` before
   DDL so it cannot stall a table.
7. `FOR UPDATE SKIP LOCKED` turns a table into a correct, concurrent job queue.
8. Across the network, aim for exactly-once effects: idempotency keys, the outbox, deduplicating
   consumers and sagas, rather than distributed transactions.

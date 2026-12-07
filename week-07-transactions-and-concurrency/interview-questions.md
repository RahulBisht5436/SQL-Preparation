# Week 07 Interview Questions

Answer out loud before opening each answer. Level 1 questions come up in almost every SQL interview;
Level 3 questions are what senior and staff candidates are expected to reason through, usually as an
open discussion rather than a single correct answer.

---

## Level 1 - Fundamentals

**1. What is a transaction?**

<details><summary>Answer</summary>

A group of statements that the database treats as one unit: either all of their changes are applied
or none are, and other sessions see the changes only after the transaction commits. You start one with
`BEGIN`, end it with `COMMIT` (keep the changes) or `ROLLBACK` (discard them). Without an explicit
`BEGIN`, most clients run in autocommit mode: each statement is its own transaction. The classic
example is a bank transfer, where a debit and a credit must happen together.
</details>

**2. Explain ACID.**

<details><summary>Answer</summary>

- **Atomicity**: all or nothing; a failure or rollback undoes every change in the transaction.
- **Consistency**: a committed transaction leaves the data satisfying all declared constraints. Rules
  the database does not know about are the application's job.
- **Isolation**: concurrent transactions do not see each other's partial work. How strictly depends on
  the isolation level, and the default is usually Read Committed, not full isolation.
- **Durability**: once committed, the change survives a crash, because it was written to the
  write-ahead log and flushed to disk before `COMMIT` returned.

A strong answer adds that atomicity does not extend to emails or API calls made during the
transaction.
</details>

**3. What are the isolation levels, and which anomalies does each prevent?**

<details><summary>Answer</summary>

The standard defines four, by the anomalies they forbid:

| Level | Dirty read | Non-repeatable read | Phantom |
| --- | --- | --- | --- |
| Read Uncommitted | possible | possible | possible |
| Read Committed | prevented | possible | possible |
| Repeatable Read | prevented | prevented | possible (standard) |
| Serializable | prevented | prevented | prevented |

Then the important caveat: real databases differ. PostgreSQL never allows dirty reads, its Repeatable
Read prevents phantoms too (it is snapshot isolation) but allows write skew, and its Serializable
prevents everything by aborting transactions. MySQL defaults to Repeatable Read; PostgreSQL, SQL Server
and Oracle default to Read Committed.
</details>

**4. What is a dirty read, a non-repeatable read and a phantom read?**

<details><summary>Answer</summary>

- **Dirty read**: reading another transaction's uncommitted change, which may later be rolled back.
- **Non-repeatable read**: reading the same row twice in a transaction and getting different values,
  because another transaction committed an update in between.
- **Phantom read**: running the same query twice and getting a different set of rows, because another
  transaction inserted or deleted matching rows in between.

A concrete example for each, on a stock or balance, makes the answer stand out.
</details>

**5. What is a lost update, and how do you prevent it?**

<details><summary>Answer</summary>

Two transactions read the same value, each computes a new value in the application, and each writes
it back: the second write overwrites the first, silently. Two buyers, stock 12, both write 11. It
happens at Read Committed in every major database. Prevent it by:

- doing the computation in one statement: `UPDATE ... SET stock = stock - 1 WHERE id = ? AND stock >= 1`;
- locking the row before reading it: `SELECT ... FOR UPDATE`;
- optimistic concurrency: `UPDATE ... WHERE id = ? AND version = ?`, and retrying on 0 rows;
- a stronger isolation level that detects it (PostgreSQL Repeatable Read or Serializable), plus
  retries.
</details>

**6. What is a deadlock, and how do you prevent one?**

<details><summary>Answer</summary>

Two transactions each hold a lock the other needs, so neither can proceed: A locked row 1 and wants
row 2; B locked row 2 and wants row 1. The database detects the cycle (PostgreSQL after
`deadlock_timeout`, 1 second by default) and aborts one transaction with a deadlock error; the
application must retry it. Prevent deadlocks by always locking rows in the same order (for example by
ascending primary key), keeping transactions short, and touching fewer rows per transaction.
</details>

**7. What is the difference between optimistic and pessimistic locking?**

<details><summary>Answer</summary>

**Pessimistic**: lock the data before using it (`SELECT ... FOR UPDATE`), so others wait. Simple and
predictable under high contention, but locks are held for the transaction's duration, which hurts if
transactions are long, and can deadlock. **Optimistic**: do not lock; read a version number, and at
write time update only if the version is unchanged (`WHERE version = ?`). If 0 rows are updated, someone
else won: retry or report a conflict. It costs nothing when conflicts are rare and is the only option
for edits that span user think-time, but wastes work under heavy contention (in a 10-client test on one
row, only 54 of 500 optimistic attempts succeeded).
</details>

**8. What does `SELECT ... FOR UPDATE` do?**

<details><summary>Answer</summary>

It reads rows and locks them as if they were about to be updated: other transactions that try to
update, delete or lock those rows wait until this transaction ends. Plain `SELECT`s are not blocked
(in MVCC databases). It is used for read-decide-write logic. Variants: `NOWAIT` raises an error instead
of waiting; `SKIP LOCKED` skips locked rows (job queues); `FOR SHARE` lets others read-lock but not
modify. The locks last until `COMMIT` or `ROLLBACK`, so the transaction must be short.
</details>

---

## Level 2 - Intermediate

**9. How does MVCC work in PostgreSQL?**

<details><summary>Answer</summary>

Every `UPDATE` writes a new version of the row; the old version stays in place. Each version has
`xmin` (the transaction that created it) and `xmax` (the one that deleted or replaced it). A query
runs against a **snapshot**, a record of which transactions had committed when it was taken, and sees
exactly the versions that were committed and not yet replaced at that moment. Readers and writers
therefore never block each other; only two writers of the same row wait. Old versions become dead and
are removed by `VACUUM` once no snapshot can see them. Read Committed takes a new snapshot per
statement; Repeatable Read and Serializable take one per transaction.
</details>

**10. What does VACUUM do, and why can a long-running transaction cause problems?**

<details><summary>Answer</summary>

`VACUUM` removes dead row versions so their space can be reused, updates the visibility map (which
index-only scans rely on) and freezes old transaction ids to prevent wraparound. Autovacuum runs it
automatically. It can only remove versions that no open snapshot might still need, so one transaction
open for hours holds back cleanup across the whole database: tables and indexes bloat and queries slow
down. In the extreme, freezing falls behind and PostgreSQL forces aggressive anti-wraparound vacuums.
Monitor transaction age in `pg_stat_activity` and set `idle_in_transaction_session_timeout`.
</details>

**11. Two users try to buy the last item at the same moment. Walk through how you make that safe.**

<details><summary>Answer</summary>

The unsafe version reads the stock, checks it in code, then writes. Safe options:

1. **One conditional statement**: `UPDATE products SET stock = stock - 1 WHERE id = ? AND stock >= 1`.
   The second buyer's update waits for the first, re-checks the condition on the new row (stock 0) and
   updates 0 rows: tell them it is sold out. A `CHECK (stock >= 0)` constraint is the safety net.
2. If the checkout must read several things before deciding: `SELECT ... FOR UPDATE` on the product row
   in a short transaction.
3. `SERIALIZABLE` with a retry loop.

Then the parts people forget: the order insert, the stock change and an outbox event go in the same
transaction; the payment call happens outside it; and the request carries an idempotency key, so a
retried "buy" does not buy twice.
</details>

**12. What is write skew? Give an example and a fix.**

<details><summary>Answer</summary>

Two transactions read the same data, make a decision from it, and each update **different** rows, so
no write conflict occurs, but together they break a rule. Example: two on-call doctors each check that
the other is on call, and both go off call. Snapshot isolation (PostgreSQL Repeatable Read, Oracle
Serializable) allows it. Fixes: `SERIALIZABLE` (SSI detects the read/write cycle); lock the rows the
decision depends on with `FOR UPDATE`; make every transaction that could break the rule take the same
lock first (a parent row or an advisory lock); or, best, express the rule as a constraint (`UNIQUE`,
`EXCLUDE`) when possible.
</details>

**13. How do you implement a job queue in SQL?**

<details><summary>Answer</summary>

A `jobs` table with a status, and workers that claim a job with:

```sql
UPDATE jobs SET status = 'running', locked_at = now(), attempts = attempts + 1
WHERE  id = (SELECT id FROM jobs WHERE status = 'queued' AND run_after <= now()
             ORDER BY id LIMIT 1 FOR UPDATE SKIP LOCKED)
RETURNING id, payload;
```

`SKIP LOCKED` lets workers take different jobs without waiting for each other; without any lock, two
workers claim the same job (a naive version sent 616 of 1,000 emails twice in a test). Add: a partial
index on queued jobs, retries with exponential back-off and a `failed` state after a maximum, a lease
timeout so jobs held by crashed workers are requeued, idempotent job handlers (a job can run twice),
and short transactions (claim, commit, work, record the result).
</details>

**14. What happens when two sessions insert the same unique key at the same time?**

<details><summary>Answer</summary>

The second insert waits for the first transaction, because it cannot know whether the key will exist
until the first commits or rolls back. If the first commits, the second fails with a unique violation
(or, with `ON CONFLICT DO NOTHING`, inserts nothing; with `DO UPDATE`, updates the new row). If the
first rolls back, the second succeeds. Unique checks see other transactions' uncommitted rows,
regardless of isolation level, which is why a unique constraint is the reliable way to prevent
duplicates and why "select, then insert if missing" is a race.
</details>

**15. A migration added a column and the whole site went down for a minute. What happened?**

<details><summary>Answer</summary>

`ALTER TABLE ... ADD COLUMN` needs an `ACCESS EXCLUSIVE` lock. A long-running query or an idle
transaction held a lock on the table, so the `ALTER` waited, and because lock requests queue in order,
every subsequent `SELECT` and `INSERT` on that table queued behind the `ALTER`. Connections piled up,
the pool was exhausted, requests timed out. Prevention: `SET lock_timeout = '2s'` on migrations and
retry; kill or avoid long transactions before deploying; `idle_in_transaction_session_timeout` on
application roles; and use the non-blocking variants (`CREATE INDEX CONCURRENTLY`, constraints added
`NOT VALID` then validated).
</details>

**16. What should application code do when the database returns a serialization failure or a
deadlock error?**

<details><summary>Answer</summary>

Roll back and retry the **entire** transaction, from its first statement, a limited number of times,
with exponential back-off and jitter so the retries do not collide again. Only SQLSTATE `40001`
(serialization failure) and `40P01` (deadlock) should be retried automatically; other errors are bugs
or data problems. The retried block must not contain non-transactional side effects (emails, HTTP
calls, messages), or they happen once per attempt. Many frameworks have this built in; check that it
retries the whole unit of work, not just the statement.
</details>

---

## Level 3 - Senior and staff

**17. Compare how PostgreSQL, MySQL InnoDB and SQL Server implement isolation.**

<details><summary>Answer</summary>

- **PostgreSQL**: MVCC with versions stored in the table (cleaned by `VACUUM`). Default Read Committed.
  Repeatable Read is snapshot isolation (no phantoms; a write to a concurrently changed row aborts with
  `40001`). Serializable is SSI: it tracks read/write dependencies and aborts cycles. Never dirty reads.
- **MySQL InnoDB**: MVCC with old versions in undo logs (purged by a background thread; a long
  transaction makes the history list grow instead of the table). Default Repeatable Read: plain reads
  use one snapshot, but `UPDATE`s and locking reads act on the latest committed row, so a
  read-then-write lost update is **not** detected. Locking reads take gap and next-key locks to prevent
  phantoms in ranges, which causes surprising deadlocks on inserts. Serializable turns plain reads into
  shared locking reads.
- **SQL Server**: lock-based by default: readers take shared locks and wait for writers at Read
  Committed. `READ_COMMITTED_SNAPSHOT` (default in Azure SQL Database) switches to versioned reads in
  tempdb; `SNAPSHOT` isolation is snapshot isolation with update-conflict errors. Serializable uses key
  range locks. Lock escalation can turn many row locks into a table lock.

The names match; the behaviour does not. Code that is correct on one can lose updates on another.
</details>

**18. Your team must choose between optimistic locking, `SELECT ... FOR UPDATE` and `SERIALIZABLE` for
a new order-management service. How do you decide?**

<details><summary>Answer</summary>

By contention, transaction shape and team discipline:

- **Single-row counters and state transitions**: atomic conditional statements
  (`UPDATE ... SET status = 'shipped' WHERE id = ? AND status = 'paid'`). No locks held across round
  trips, no retries; covers most of an order service.
- **Read, decide, write over a few known rows**: `FOR UPDATE` in a short transaction, with a fixed lock
  order. Predictable under contention.
- **User-facing edits over minutes, or APIs with ETags**: optimistic versions. Cheap when conflicts
  are rare, explicit conflict handling in the UI.
- **Many invariants across rows, or many developers**: `SERIALIZABLE` everywhere with a standard retry
  wrapper. It removes a whole class of reasoning, at the cost of retries and the obligation that every
  transaction participates.

Whatever is chosen, constraints stay the last line of defence, and retries of `40001`/`40P01` are
centralised in one place in the data access layer.
</details>

**19. Design an idempotent "create payment" API endpoint.**

<details><summary>Answer</summary>

- The client sends an `Idempotency-Key` header, unique per logical payment, reused on every retry.
- In one transaction: `INSERT INTO idempotency_keys (key, request_hash, status) VALUES (...)
  ON CONFLICT DO NOTHING`. The primary key makes concurrent duplicates wait and then conflict.
- **New key**: create the payment record as `pending`, write a "charge" event to the outbox, store the
  response, commit. The charge is made by a worker, which passes the payment id to the provider as
  **its** idempotency key, so a retried charge cannot double-charge.
- **Existing key, same request hash, finished**: return the stored response (same status and body).
- **Existing key, still in progress**: return `409` (or wait briefly).
- **Existing key, different request**: return `422`; it is a client bug.
- Keys expire after a retention period (24 hours to 30 days), cleaned by a job.
- A reconciliation job compares local payments with the provider's records, because a provider
  timeout leaves the outcome unknown and must be resolved by asking, never by assuming.
</details>

**20. How do you keep data consistent across microservices without distributed transactions?**

<details><summary>Answer</summary>

Accept eventual consistency and make it safe:

- **Local transactions plus the outbox**: each service changes its own data and records the event it
  must publish in the same transaction; a relay publishes it (at least once).
- **Idempotent consumers**: every event has an id; consumers record processed ids (an inbox table with
  a unique key) and skip duplicates.
- **Sagas**: a multi-service process is a sequence of local transactions driven by events
  (choreography) or by an orchestrator, with a compensating action for each step (release stock,
  refund payment). Compensations are idempotent too.
- **Explicit intermediate states** that are valid and visible (`pending_payment`), with timeouts that
  resolve stuck processes.
- **Reconciliation** jobs that compare systems and repair drift, because some failure will slip
  through.

Two-phase commit is avoided because it blocks on coordinator failure, couples availability, scales
poorly, and cannot include external APIs.
</details>

**21. Production is seeing intermittent deadlocks between the checkout and the inventory sync job.
How do you investigate and fix them?**

<details><summary>Answer</summary>

- **Collect evidence**: the server log has every deadlock with both process ids, lock types, the
  relation and both queries (`log_lock_waits = on` also logs waits longer than `deadlock_timeout`).
  Count them over time to see whether they correlate with the sync job's schedule.
- **Find the cycle**: typically the checkout locks products in cart order while the sync updates them
  in, say, SKU order or in one big `UPDATE ... FROM` whose row order follows a hash join. Foreign keys
  add hidden locks: inserting order lines takes `KEY SHARE` locks on the products.
- **Fix the order**: both paths lock products by ascending `product_id` first
  (`SELECT ... ORDER BY product_id FOR UPDATE`), or the sync job processes products in small batches in
  key order.
- **Shrink the window**: shorter transactions, the sync in batches of hundreds rather than one huge
  transaction, no external calls while holding locks.
- **Keep the retries**: both paths retry `40P01`, and an alert fires if the rate rises again.
</details>

**22. What is transaction ID wraparound in PostgreSQL, and how do you make sure it never takes your
database down?**

<details><summary>Answer</summary>

Transaction ids are 32-bit and compared modulo 2^32, so a row's `xmin` would appear "in the future"
after about 2 billion newer transactions. `VACUUM` prevents this by **freezing** old rows (marking them
as visible to everyone, regardless of xid). If freezing falls far behind, autovacuum launches
aggressive anti-wraparound vacuums; if the remaining headroom gets very small, PostgreSQL refuses to
assign new transaction ids until the database is vacuumed, which is an outage. Causes are almost
always long-running or abandoned transactions, forgotten prepared transactions or replication slots
holding back the horizon, or autovacuum tuned too conservatively for a high write rate. Prevention:
monitor `age(datfrozenxid)` per database and `age(relfrozenxid)` per large table with alerts well
before 1 billion, alert on old transactions, prepared transactions and inactive replication slots, and
give autovacuum enough workers and I/O budget.
</details>

**23. When is a table-based queue in PostgreSQL the right choice, and when would you move to a
dedicated broker?**

<details><summary>Answer</summary>

A table queue is right when the jobs are created by database transactions (enqueuing is atomic with
the business change, with no outbox needed), volume is moderate (hundreds to a few thousand jobs per
second), each job is consumed by one worker, and you value having one system to operate and back up.
`SKIP LOCKED`, a partial index and short claim transactions make it efficient; keep finished jobs out
of the hot table (delete or partition them) so it does not bloat.

Move to a broker (Kafka, RabbitMQ, SQS) when you need fan-out to many independent consumers, replay
of history, ordering per key at high volume, throughput beyond what row updates and vacuum can sustain,
or consumers outside your database's network. Even then, the producer side usually stays an outbox
table, so the database transaction and the publish remain consistent.
</details>

---

## Live round: review this code

A pull request adds this endpoint. Review it.

```python
def transfer(conn, from_id, to_id, amount):
    src = conn.execute("SELECT balance FROM accounts WHERE account_id = %s", [from_id]).one()
    if src.balance < amount:
        raise InsufficientFunds()
    conn.execute("BEGIN")
    conn.execute("UPDATE accounts SET balance = %s WHERE account_id = %s",
                 [src.balance - amount, from_id])
    conn.execute("UPDATE accounts SET balance = balance + %s WHERE account_id = %s",
                 [amount, to_id])
    notify_service.send(f"Transfer of {amount} from {from_id} to {to_id}")
    conn.execute("COMMIT")
```

<details><summary>Answer</summary>

Problems, roughly by severity:

1. **Lost update and overdraft**: the balance is read outside the transaction, checked in Python, and
   written back as an absolute value. Two concurrent transfers from the same account both pass the
   check and the second overwrites the first. Use one conditional statement:
   `UPDATE accounts SET balance = balance - %s WHERE account_id = %s AND balance >= %s` and treat 0 rows
   as insufficient funds, with `CHECK (balance >= 0)` as a safety net.
2. **Deadlocks**: concurrent transfers in opposite directions lock the two accounts in opposite
   orders. Lock both rows in ascending `account_id` order first
   (`SELECT ... WHERE account_id IN (%s, %s) ORDER BY account_id FOR UPDATE`), and retry `40P01`.
3. **External call inside the transaction**: `notify_service.send` holds row locks for the duration of
   a network call, and if the commit then fails, a notification was sent for a transfer that never
   happened. Write a notification event to an outbox table in the same transaction instead.
4. **No error handling**: an exception after `BEGIN` leaves the connection inside an aborted
   transaction (and returns it to the pool that way). Use the driver's transaction context manager so
   any exception rolls back.
5. **No idempotency**: a client retry after a timeout transfers twice. Accept an idempotency key and
   record it (and the transfer) in the same transaction, behind a unique constraint.
6. **Missing checks**: `amount` must be positive, `from_id <> to_id`, and the caller must be authorised
   to move money from `from_id` (an insecure direct object reference otherwise). The target account
   must exist: an `UPDATE` of a missing row silently changes nothing, and money disappears.
7. **No audit record**: insert the transfer into a `transfers` table in the same transaction.

A strong candidate rewrites it as one short transaction: validate input, lock both rows in key order,
conditional debit, credit, insert the transfer, the idempotency key and the outbox event, commit, and
retry the whole function on `40001` or `40P01`.
</details>

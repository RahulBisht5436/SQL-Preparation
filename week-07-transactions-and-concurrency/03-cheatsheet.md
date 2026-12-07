# Week 07 Cheatsheet - Transactions and Concurrency

## Transactions

```sql
BEGIN;                                         -- or START TRANSACTION
BEGIN ISOLATION LEVEL REPEATABLE READ;
BEGIN ISOLATION LEVEL SERIALIZABLE READ ONLY DEFERRABLE;   -- long reports: waits for a safe snapshot, never fails
SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;  -- first statement after BEGIN
COMMIT;                                        -- after an error inside the transaction, COMMIT = ROLLBACK
ROLLBACK;

SAVEPOINT s1;
ROLLBACK TO SAVEPOINT s1;                      -- undo since s1; the transaction continues
RELEASE SAVEPOINT s1;

SHOW transaction_isolation;
SELECT pg_current_xact_id();                   -- this transaction's id (txid_current() before PG 13)
```

psql: `\set PROMPT1 'A %x%# '` shows `*` inside a transaction and `!` after an error in one.
`\set ON_ERROR_ROLLBACK interactive` wraps each typed statement in a savepoint.

## Anomalies by isolation level (PostgreSQL)

| Anomaly | What happens | Read Committed | Repeatable Read | Serializable |
| --- | --- | --- | --- | --- |
| Dirty read | See uncommitted data | No | No | No |
| Non-repeatable read | Same row, two values | **Yes** | No | No |
| Phantom read | Same query, new rows | **Yes** | No | No |
| Lost update | Read, compute, write back; one write vanishes | **Yes, silently** | Error `40001` | Error `40001` |
| Read skew | Related rows read at different moments | **Yes** | No | No |
| Write skew | Same read, different rows written, rule broken | **Yes** | **Yes** | Error `40001` |

`READ UNCOMMITTED` behaves as `READ COMMITTED`. RC: new snapshot per statement. RR and Serializable:
one snapshot per transaction.

## Error codes to handle

| SQLSTATE | Name | What to do |
| --- | --- | --- |
| `40001` | `serialization_failure` | Roll back, retry the **whole** transaction with jittered back-off |
| `40P01` | `deadlock_detected` | Same; then fix the lock order |
| `55P03` | `lock_not_available` | `NOWAIT` or `lock_timeout` fired; retry later or report busy |
| `57014` | `query_canceled` | `statement_timeout` (or a cancel) fired |
| `23505` | `unique_violation` | Usually a race on "check then insert"; use `ON CONFLICT` |
| `25P02` | `in_failed_sql_transaction` | You ran a statement after an error; `ROLLBACK` |

## Fixing the lost update

```sql
-- 1. Atomic, conditional statement (counters, stock)
UPDATE txn.products SET stock_qty = stock_qty - 1
WHERE  product_id = 7 AND stock_qty >= 1;          -- UPDATE 0 = out of stock

-- 2. Pessimistic: lock, decide, write (short transaction)
BEGIN;
SELECT stock_qty FROM txn.products WHERE product_id = 7 FOR UPDATE;
UPDATE txn.products SET stock_qty = :new WHERE product_id = 7;
COMMIT;

-- 3. Optimistic: version check (long edits)
UPDATE txn.products SET stock_qty = :new, version = version + 1
WHERE  product_id = 7 AND version = :version_read; -- UPDATE 0 = someone changed it; reload or retry

-- 4. SERIALIZABLE (or REPEATABLE READ) + retry loop in the application
```

Measured (10 clients x 50 sales from 1,000): naive 950 (450 lost); atomic 500; `FOR UPDATE` 500;
optimistic 946 (54 of 500 won); naive at RR 949 with 449 failures.

## Row locks

| Clause | Blocks | Use |
| --- | --- | --- |
| `FOR UPDATE` | Other `FOR UPDATE`/`NO KEY UPDATE`/`SHARE`/`KEY SHARE`, updates, deletes | Read-decide-write, delete |
| `FOR NO KEY UPDATE` | Same, except `FOR KEY SHARE` | What a plain `UPDATE` takes |
| `FOR SHARE` | Updates, deletes, `FOR UPDATE` | "Nobody changes this until I commit" |
| `FOR KEY SHARE` | Deletes and key changes | Foreign key checks |
| `... NOWAIT` | - | Error `55P03` instead of waiting |
| `... SKIP LOCKED` | - | Skip held rows: queues |
| `... OF table_alias` | - | Lock only that table's rows in a join |

Row locks last until the end of the transaction. Writers block writers; readers never block anyone.

## Table locks worth remembering

| Statement | Lock | Blocks `SELECT`? | Blocks writes? |
| --- | --- | --- | --- |
| `SELECT` | `ACCESS SHARE` | No | No |
| `INSERT` / `UPDATE` / `DELETE` | `ROW EXCLUSIVE` | No | No |
| `VACUUM`, `ANALYZE`, `CREATE INDEX CONCURRENTLY` | `SHARE UPDATE EXCLUSIVE` | No | No |
| `CREATE INDEX` | `SHARE` | No | **Yes** |
| `REFRESH MATERIALIZED VIEW CONCURRENTLY` | `EXCLUSIVE` | No | **Yes** |
| Most `ALTER TABLE`, `DROP`, `TRUNCATE`, `VACUUM FULL`, `REFRESH MATERIALIZED VIEW` | `ACCESS EXCLUSIVE` | **Yes** | **Yes** |

Safe DDL on a busy table:

```sql
SET lock_timeout = '2s';            -- give up instead of queueing everyone behind you
SET statement_timeout = '30s';
ALTER TABLE txn.products ADD COLUMN note text;   -- retry on 55P03
```

## Deadlocks

- Detected after `deadlock_timeout` (1 s); one transaction gets `40P01`.
- Prevent: lock rows in one global order (ascending key), keep transactions short, prefer single
  statements.

```sql
-- lock both accounts in key order before moving money
SELECT 1 FROM txn.accounts WHERE account_id IN (:a, :b) ORDER BY account_id FOR UPDATE;
```

Measured (4 clients x 50 random transfers): random order 13 deadlocks, 17 tps; ordered 0, 870 tps.

## Who is blocking whom

```sql
SELECT blocked.pid, now() - blocked.query_start AS waiting, blocked.query,
       blocking.pid AS blocking_pid, blocking.state, blocking.query AS blocking_query
FROM   pg_stat_activity AS blocked
JOIN   LATERAL unnest(pg_blocking_pids(blocked.pid)) AS b(pid) ON true
JOIN   pg_stat_activity AS blocking ON blocking.pid = b.pid;

-- long or idle-in-transaction sessions
SELECT pid, usename, state, now() - xact_start AS xact_age, left(query, 60) AS query
FROM   pg_stat_activity
WHERE  xact_start IS NOT NULL
ORDER  BY xact_start
LIMIT  10;

SELECT pg_cancel_backend(pid);      -- cancel the running statement
SELECT pg_terminate_backend(pid);   -- end the session; its transaction rolls back
```

## Timeouts

| Setting | Ends | Typical value |
| --- | --- | --- |
| `statement_timeout` | One statement | Seconds for web requests |
| `lock_timeout` | A wait for a lock | 1 to 5 s for DDL |
| `idle_in_transaction_session_timeout` | A session idle inside a transaction | 10 to 60 s for apps |
| `transaction_timeout` (PG 17) | A whole transaction | Rarely; prefer short transactions |
| `deadlock_timeout` | Wait before deadlock check | 1 s (leave it) |

Set per role: `ALTER ROLE shop_app SET idle_in_transaction_session_timeout = '30s';`

## MVCC

```sql
SELECT xmin, xmax, ctid, * FROM txn.accounts WHERE account_id = 1;   -- creator, deleter, position
VACUUM (VERBOSE) txn.jobs;                                            -- "dead but not yet removable" = old snapshot
SELECT relname, n_live_tup, n_dead_tup, last_autovacuum
FROM   pg_stat_user_tables ORDER BY n_dead_tup DESC LIMIT 10;
SELECT datname, age(datfrozenxid) FROM pg_database;                   -- wraparound headroom (~2 billion)
```

## Job queue

```sql
UPDATE txn.jobs
SET    status = 'running', attempts = attempts + 1, locked_by = :worker, locked_at = now()
WHERE  job_id = (SELECT job_id FROM txn.jobs
                 WHERE status = 'queued' AND run_after <= now()
                 ORDER BY job_id LIMIT 1
                 FOR UPDATE SKIP LOCKED)
RETURNING job_id, payload;

CREATE INDEX jobs_queued_idx ON txn.jobs (job_id) WHERE status = 'queued';
```

Retry: `status = 'queued', run_after = now() + backoff(attempts)`, or `'failed'` at `max_attempts`.
Lease: requeue `running` jobs whose `locked_at` is too old. Jobs must be idempotent.

## Advisory locks

```sql
SELECT pg_try_advisory_lock(hashtext('nightly-cleanup'));     -- t / f, session level
SELECT pg_advisory_unlock(hashtext('nightly-cleanup'));
SELECT pg_advisory_xact_lock(hashtext('txn.on_call'));       -- released at COMMIT / ROLLBACK
SELECT pg_advisory_unlock_all();
```

## Idempotency and outbox

```sql
INSERT INTO checkout_requests (idempotency_key, ...) VALUES (:key, ...)
ON CONFLICT (idempotency_key) DO NOTHING;      -- 0 rows: seen before, return the stored response

-- in the same transaction as the business change
INSERT INTO outbox (topic, payload) VALUES ('order.placed', :json);

-- relay
SELECT ... FROM outbox WHERE published_at IS NULL ORDER BY event_id LIMIT 100 FOR UPDATE SKIP LOCKED;
-- publish, then
UPDATE outbox SET published_at = now() WHERE event_id = ANY(:ids);

-- consumer
INSERT INTO processed_events (event_id) VALUES (:id) ON CONFLICT DO NOTHING;   -- 0 rows: duplicate
```

## pgbench

```text
pgbench -n -U learner -d sql_practice -c 10 -j 2 -t 50 -f script.sql
  -c clients   -j threads   -t transactions per client   -T seconds instead of -t
  -n           no vacuum of pgbench's own tables
  --max-tries=N           retry serialization and deadlock failures
  --failures-detailed     split failures into serialization / deadlock
Script: \set id random(1, 5)   \gset (store a SELECT's columns as variables)   :client_id
```

## Other databases

| | PostgreSQL | MySQL InnoDB | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| Default level | Read Committed | Repeatable Read | Read Committed (locking) | Read Committed |
| Readers block writers? | No (MVCC) | No (MVCC, undo logs) | **Yes**, unless `READ_COMMITTED_SNAPSHOT` | No |
| Dirty reads possible? | Never | At `READ UNCOMMITTED` | At `READ UNCOMMITTED`, `NOLOCK` | Never |
| RR lost update | Error | **Not detected** for read-then-write | `SNAPSHOT`: error 3960 | n/a |
| Serializable | SSI (aborts) | Locking reads | Range locks | Snapshot isolation (write skew possible) |
| Error after one failed statement | Whole transaction aborted | Statement rolled back | Statement rolled back (unless `XACT_ABORT ON`) | Statement rolled back |
| Skip locked rows | `SKIP LOCKED` | `SKIP LOCKED` (8.0+) | `WITH (READPAST)` | `SKIP LOCKED` |
| Upsert | `ON CONFLICT` | `ON DUPLICATE KEY UPDATE` | `MERGE` (with `HOLDLOCK`) | `MERGE` |

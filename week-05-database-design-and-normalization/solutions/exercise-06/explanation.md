# Exercise 6 - Explanation

On a small table, any schema change is instant. On a large, busy one, the same `ALTER TABLE` can
stop the application for minutes. Not because the change is slow, but because of **locks**. Safe
migrations are about controlling which lock is taken, for how long, and what waits behind it.

## The lock queue problem

Most `ALTER TABLE` forms need an `ACCESS EXCLUSIVE` lock, which conflicts with everything, including
plain `SELECT`s. Locks are granted in queue order:

```text
t=0   a long report runs SELECT ... on customers         (holds ACCESS SHARE)
t=1   your ALTER TABLE customers ... arrives              (waits for ACCESS EXCLUSIVE)
t=2   every new SELECT on customers                       (queues behind the ALTER)
      -> the application is down until the report finishes AND the ALTER completes
```

Even an ALTER that would take 1 ms can cause an outage this way. The defence is
`SET lock_timeout = '2s'`: if the lock is not granted quickly, give up (the ALTER fails, nothing
changed), let the queue drain, and retry. Every migration script should start with it.

## 6.1 to 6.5: pre-flight checks

Run read-only queries **before** any DDL, so a migration never fails halfway through on bad data:

- **6.1** Customers 10 and 15 have no city. `SET NOT NULL` would fail after scanning the whole table
  under an exclusive lock. Decide first: fill in a value, or use an explicit `'Unknown'`.
- **6.2** Customer 2's email is `Neha.Gupta@Gmail.com`. Normalise it (and check that lower-casing
  creates no duplicates) before adding the `CHECK`.
- **6.3 and 6.4** Name splitting is a heuristic, not a transformation. `Cher` has one name; `Maria
  Garcia Lopez` has two family names (Spanish naming), and "first word = first name" is wrong for
  cultures that put the family name first. The pre-flight check produces the list for human review. In
  a real system, consider whether you should split at all: many teams keep a single `full_name` plus an
  optional `display_name`, because names do not reliably decompose.
- **6.5** The batch plan uses `(ROW_NUMBER() - 1) / 5 + 1` (integer division) to number batches.
  Batches are defined by **key ranges**, never by `OFFSET`: `OFFSET 200000` re-reads 200,000 rows to
  skip them, and rows inserted meanwhile shift every later batch.

## 6.6: expand and contract

The pattern: never make a change the running application cannot cope with. Expand the schema so
old and new code both work, migrate the data, switch the code, then contract (remove the old parts).

| Step | Statement | Lock and cost |
| --- | --- | --- |
| 1. Add columns | `ADD COLUMN first_name VARCHAR(50)` (nullable, no default) | `ACCESS EXCLUSIVE`, but catalog-only: instant |
| 2. Dual-write | `BEFORE INSERT OR UPDATE OF full_name` trigger | Instant to create; small cost per write |
| 3. Backfill | `UPDATE ... WHERE id BETWEEN x AND y` in a procedure, `COMMIT` per batch | Row locks on one batch at a time |
| 4a. Constraint | `ADD CONSTRAINT ... CHECK (first_name IS NOT NULL) NOT VALID` | Instant; new rows checked from now on |
| 4b. Validate | `VALIDATE CONSTRAINT` | Full scan, but `SHARE UPDATE EXCLUSIVE`: reads and writes continue |
| 4c. Not null | `ALTER COLUMN first_name SET NOT NULL` | PostgreSQL 12+ uses the valid `CHECK` as proof and skips the scan |
| 5. Index | `CREATE INDEX CONCURRENTLY` | No write lock; slower, cannot run in a transaction |
| 6. Contract | Drop trigger, then `DROP COLUMN full_name` | Instant (catalog-only); space reclaimed by later rewrites |

Notes on each step:

- **Adding a column with a default** was a full table rewrite before PostgreSQL 11. Since 11, a
  constant default is also catalog-only, but a **volatile** default (`DEFAULT random()`,
  `DEFAULT gen_random_uuid()`) still rewrites the table. Changing a column's type usually rewrites it
  too.
- **The trigger** keeps rows written by the old application correct during the backfill. Once the new
  application writes `first_name` and `last_name` itself (release 2), the sync must stop overwriting
  them. In practice you replace the trigger with one that derives `full_name` from the parts, for
  readers still on the old column, until the contract step.
- **Batching** keeps each transaction short. A single `UPDATE` of 50 million rows holds row locks on
  all of them until commit, can bloat the table by up to its full size (every updated row leaves a dead
  version), and generates a huge burst of WAL that replicas must replay. Batches let autovacuum keep
  up. Production versions also sleep between batches (`pg_sleep`) and watch replication lag. The
  procedure is re-runnable (`WHERE first_name IS NULL`), so a crash halfway is harmless.
- **`COMMIT` inside a procedure** works only when `CALL` is not inside an outer transaction block,
  which is why this file runs through `psql` in autocommit mode and not through the lab's Run button.
- **`CREATE INDEX CONCURRENTLY`** does two table scans and waits for existing transactions, so it is
  slower. If it fails (for example, a unique violation), it leaves an `INVALID` index that still slows
  writes: check `pg_index.indisvalid`, drop it, and retry.
- **Contract last**, and only after every reader has moved, including reports, ETL jobs and other
  services that you might not know about. `DROP COLUMN` is irreversible in practice: restoring the data
  means a backup restore.

## Adding a foreign key to a big table

The same trick as `NOT NULL`:

```sql
ALTER TABLE order_items ADD CONSTRAINT order_items_variant_fk
    FOREIGN KEY (variant_id) REFERENCES product_variants NOT VALID;    -- instant, checks new rows
ALTER TABLE order_items VALIDATE CONSTRAINT order_items_variant_fk;     -- scans without blocking writes
```

## Common mistakes

- No `lock_timeout`, so a blocked `ALTER` takes the whole application down with it.
- One giant `UPDATE` for the backfill.
- `SET NOT NULL` directly on a large table (a full scan under `ACCESS EXCLUSIVE`).
- `CREATE INDEX` without `CONCURRENTLY` on a table that receives writes.
- Dropping the old column in the same release that stops writing it, so a rollback of the application
  deploy breaks.
- Treating name splitting (or any lossy transformation) as safe to automate without review.

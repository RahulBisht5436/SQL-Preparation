# Exercise 6 - Backup, restore and observability: explanation

## 6.1: fingerprints

`md5(string_agg(t::text, '|' ORDER BY pk))` turns a whole table into one hash. Two copies with the
same row count and fingerprint contain the same rows; a different fingerprint tells you to look closer
(with `EXCEPT`, as in 6.3). Details that matter:

- `ORDER BY` inside `string_agg` is required. Without it the hash depends on the physical row order,
  which differs between a table and its restored copy.
- Row-to-text conversion depends on session settings (`DateStyle`, `TimeZone` for `timestamptz`,
  `extra_float_digits`). Compute both fingerprints with the same settings.
- `md5` is fine for detecting accidental differences. It is not a security control: use a
  cryptographic hash (`sha256`) if someone might tamper with the data on purpose.
- On very large tables, fingerprint per partition or per id range instead of one giant string.

## 6.2: logical and physical backups

| | Logical (`pg_dump`) | Physical (`pg_basebackup` + WAL archive) |
| --- | --- | --- |
| Contains | SQL definitions and data, as of one snapshot | A copy of the data files, plus every change since |
| Granularity | Database, schema or table | The whole cluster |
| Restore to | Any PostgreSQL version of the same or later major release | The same major version |
| Point-in-time recovery | No: only to the moment of the dump | Yes: to any moment covered by archived WAL |
| Speed at scale | Slow to restore (indexes are rebuilt) | Fast: files are copied, then WAL replayed |
| Typical use | Small databases, migrations, copying one table, extra safety | Production disaster recovery |

`pg_dump` takes a consistent snapshot (one `REPEATABLE READ` transaction), so the dump is consistent
even while the application keeps writing. It does not block writes, though it holds `ACCESS SHARE`
locks that block `ALTER TABLE` and `DROP` until it finishes. The custom format (`-Fc`) is compressed
and lets `pg_restore` list the contents, choose objects and restore in parallel (`-j`).

In production most teams run physical backups with a tool such as pgBackRest, Barman or WAL-G (or
their cloud's managed backups), and keep periodic logical dumps as a second, independent copy.

## 6.3: an untested backup is not a backup

The drill restores the dump next to the live data and proves it identical: same count, same
fingerprint, and `EXCEPT` both ways returns nothing. Things a real drill also checks:

- **The restore time**, end to end, including downloading the backup. Here 0.45 s for 30,000 rows; for
  a 1 TB database, hours. That number is your real **RTO** (recovery time objective: how long you can
  be down), whatever the runbook says.
- **Ownership and grants.** The dump recreates grants and policies; restoring into a database where the
  roles do not exist produces errors (`--no-owner --no-privileges` skips them). Roles are global
  objects and are not in a `pg_dump` of a database at all: dump them with `pg_dumpall --roles-only`.
- **Extensions and settings** the schema depends on.
- **Automation.** A drill run by hand once a year is forgotten. Schedule it, restore into a scratch
  environment, run the fingerprint checks and alert on failure.

## 6.4: recovering one table

The most common restore is not a disaster but an accident: a bad `UPDATE` or `DELETE`. Restoring the
whole database would throw away every good change made since the backup. Instead:

1. Restore just the affected table's data into a **side schema**, never over live data. `pg_restore -t`
   selects the table, `--data-only` skips its definition, and `sed` redirects the `COPY` into the
   recovery table.
2. Compare, then copy back only what was lost, with `NOT EXISTS` so it can be run twice safely, inside
   a transaction so you can check the totals before committing.
3. Drop the side schema.

The gap between the backup and the accident is lost: here, any order for seller 3 created after the
dump. That is the **RPO** (recovery point objective: how much data you can afford to lose). With
nightly dumps the RPO is up to 24 hours. With continuous WAL archiving it is seconds or less, and
**point-in-time recovery** can restore a copy of the cluster to the moment just before the bad
statement (`recovery_target_time`), from which the lost rows are extracted the same way.

Other safety nets worth knowing: a delayed replica (`recovery_min_apply_delay = '1h'`) still holds the
data an hour after the accident; and the habit of running destructive statements inside `BEGIN`, with a
`SELECT count(*)` of what will be affected first, prevents most accidents in the first place.

## 6.5 and 6.6: finding what to fix

`pg_stat_statements` normalises queries (constants become `$1`, `$2`) and accumulates calls, time,
rows and buffers per query shape. Sorting by `total_exec_time` finds what costs the server most in
total: a 2 ms query run a million times matters more than a 10 s report run once a day. Sort by
`mean_exec_time` for user-facing latency and by `shared_blks_read` for I/O.

The diagnosis took one query: both `mkt.orders` queries read 281 blocks per call, which is the whole
table. `EXPLAIN` confirmed sequential scans, and two indexes fixed them:

| | Before | After |
| --- | --- | --- |
| Throughput (4 clients, 10 s) | about 1,100 per second | about 8,000 per second |
| Average latency | 3.7 ms | 0.5 ms |
| Dashboard query | 1.9 ms, 281 blocks | 0.087 ms, 7 blocks (index-only scan) |
| Order history query | 1.3 ms, 281 blocks | 0.023 ms, 5 blocks (no sort) |

- `(seller_id, created_at) INCLUDE (amount)` matches equality then range, and `INCLUDE` makes the
  dashboard an index-only scan: the sum is computed without touching the table.
- `(customer_id, created_at DESC)` returns the newest 20 rows in order and stops, instead of reading
  every order of the customer and sorting them.

The workflow is the one to keep: reset the statistics, run a representative workload, rank, `EXPLAIN`
the top entries, fix, reset, measure again. In production you do not reset casually; you take
snapshots of the view at intervals and compare them (or let a monitoring tool do it).

Notes:

- `pg_stat_statements` must be loaded at server start (`shared_preload_libraries`); the lab's
  `docker-compose.yml` does this. Changing that setting requires a restart, so it belongs in the
  initial server configuration.
- Query text of other users' queries is hidden unless you have `pg_read_all_stats`. Normalisation
  replaces most constants with placeholders, but not in every kind of statement, so treat the view as
  sensitive.
- `auto_explain` logs the plans of slow queries automatically; `log_min_duration_statement` logs their
  text. Together with `pg_stat_statements` they answer "what is slow, and why".

## 6.7: the health check

| Signal | Query | Worry when |
| --- | --- | --- |
| Cache hit ratio | `pg_stat_database` | Below about 99% on OLTP, or dropping over time |
| Rollbacks, deadlocks | `pg_stat_database` | Rising (Week 07); every deadlock is an application bug to fix |
| Temporary files | `pg_stat_database.temp_bytes` | Sorts and hashes spilling to disk: `work_mem` too small, or a bad plan |
| Dead tuples | `pg_stat_user_tables` | Growing steadily: autovacuum too slow, or a long transaction blocking it |
| Unused indexes | `pg_stat_user_indexes.idx_scan = 0` | Over weeks, on every replica: they cost writes and space for nothing |
| Connections | `pg_stat_activity` | Near `max_connections`, or `idle in transaction` sessions that stay |
| Sizes | `pg_total_relation_size` | Growth faster than the data explains: bloat |

Statistics views are counters since the last reset (or server start), so look at their rate of change,
not their absolute values. Graph them in a monitoring system (Prometheus with `postgres_exporter`,
Datadog, a cloud provider's console) and alert on trends.

Two cautions from the output: `listings_seller_id_idx` shows 0 scans because the table is so small
that a sequential scan is cheaper, which is no reason to drop it before the table grows; and the new
indexes show 0 scans immediately after creation. "Unused" needs a long observation window.

## Common mistakes

- Backups that are never restored, or restored only by the person who wrote the script.
- Forgetting roles and global objects (`pg_dumpall --roles-only`).
- Restoring over live data instead of beside it.
- Treating a replica as a backup: a `DELETE` is replicated in milliseconds.
- Optimising the slowest query instead of the one with the most total time.
- Dropping "unused" indexes after a day of statistics, or without checking replicas.
- Exposing `pg_stat_statements` or logs that contain personal data in query literals.

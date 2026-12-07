# Exercise 5 - Partitioning: explanation

All figures were measured on the lab's `perf` schema (1,000,000 orders, 2021 to 2024, about 87 MB)
running PostgreSQL 17. Your timings will differ; the ratios are what matter.

## 5.1: look at the data before choosing a scheme

A partition scheme is a bet on how data arrives and how it is queried. Before partitioning, check:

- **Rows per candidate partition.** ShopSphere's 3 to 5 orders per quarter would be absurd to
  partition. `perf` has about 21,000 orders a month, roughly 2.5 MB per partition: still small. The
  common guidance is to partition once a table is in the tens or hundreds of GB, or when a retention
  rule needs whole-period removal, and to aim for partitions from a few GB to a few tens of GB.
- **Whether the key correlates with the primary key.** Here order ids increase with time, so the
  newest partition takes all inserts, and "recent orders" queries touch one or two partitions.
- **How many partitions you will end up with.** Monthly for ten years is 120: fine. Daily for ten
  years is 3,650: planning and locking overhead start to show (see 5.3).

## 5.2: the declarative partitioned table

`PARTITION BY RANGE (order_date)` makes `orders_part` a logical table with no storage of its own; each
`PARTITION OF ... FOR VALUES FROM (a) TO (b)` is a real table holding `a <= order_date < b`. Bounds are
half-open, so consecutive months never overlap and midnight belongs to exactly one partition.

**The primary key must include the partition key.** PostgreSQL has no global indexes: each partition
has its own index, which can only guarantee uniqueness inside that partition. `order_id` alone could
be duplicated across months without any single index noticing, so PostgreSQL refuses it. The options:

- `PRIMARY KEY (order_id, order_date)`, as here. `order_id` is still unique in practice because it
  comes from a sequence (or an identity column), but the database no longer enforces it on its own.
- If true global uniqueness is required, enforce it elsewhere: a small unpartitioned
  `order_ids (order_id PRIMARY KEY)` table that inserts go through, or UUIDv7/sequence ids you trust.
- Foreign keys **to** a partitioned table must reference the full key, `(order_id, order_date)`, so
  child tables such as `order_items` need the date column too. That is a real schema cost; decide
  before the table is large.

`CREATE INDEX ON orders_part (customer_id)` creates a matching index on every partition, now and for
partitions added later. Loading 1,000,000 rows took about 1.7 s; routing rows to partitions is cheap.

The default partition catches rows outside every range. Without it, an order dated 2025-01-15 is
rejected with `no partition of relation "orders_part" found for row`. Which is better depends on what
you prefer to fail: the insert (no default), or later maintenance (with a default, see 5.5).

## 5.3: pruning, and the queries partitioning makes worse

| Query | Partitioned | Unpartitioned copy |
| --- | --- | --- |
| One month, `order_date >= ... AND < ...` | 1 partition, 178 buffers, 1.8 ms | about 8,300 buffers, 16 ms |
| One month, `date_trunc('month', order_date) = ...` | all 49 partitions | full scan |
| `customer_id = 4242` (indexed) | 49 index scans, 129 buffers | 1 index scan, 33 buffers |
| `order_id = 123456` (in the primary key) | 48 index scans + default, 97 buffers | 4 buffers |

**Pruning** removes partitions whose bounds cannot match the `WHERE` clause. It happens at planning
time for constants and at execution time for parameters (prepared statements, joins), which shows as
`Subplans Removed: N` in `EXPLAIN ANALYZE`. It needs a predicate directly on the partition key that
the planner can compare with the bounds; wrapping the column in a function prevents it, exactly as it
prevents an index from being used (Week 06). Rewrite `date_trunc('month', d) = X` as
`d >= X AND d < X + interval '1 month'`.

The month query was 10 times faster here, but notice what made it so: the unpartitioned table has no
index on `order_date`. An index on `order_date` would make the unpartitioned query fast too.
**Partitioning is mainly a data-management tool, not a query accelerator.** The queries it speeds up
are large scans that cover whole partitions, where a sequential scan of one partition beats an index
scan of a huge table.

Every query that does not filter on the partition key pays for it: one index probe per partition
instead of one probe in total, about 4 times the buffers here, and more planning work (2.5 to 13 ms
the first time a session plans a query on the table while it loads 49 partitions' metadata, then about
0.4 ms). Point lookups by `order_id` are the classic trap; the fix is to always pass the date
(`WHERE order_id = $1 AND order_date = $2`, natural when the id is a UUIDv7 or the client knows the
date) or to keep a lookup table.

## 5.4: retention is where partitioning pays off

| Remove 2021 (250,269 rows) | Time | WAL written | Afterwards |
| --- | --- | --- | --- |
| `DELETE ... WHERE order_date < '2022-01-01'` | about 156 ms | 26 MB | 250,269 dead tuples to vacuum; the file does not shrink |
| `DETACH PARTITION` + `DROP TABLE`, 12 partitions | about 42 ms | about 4.4 MB | space returned to the OS immediately |

At 250,000 rows the difference is modest. At 250 million rows the `DELETE` runs for hours, writes
gigabytes of WAL that every replica and backup must also process, holds row locks the whole time, and
leaves a huge vacuum. `DROP` of a partition costs roughly the same whatever its size, because it
removes files rather than rows (the WAL here is catalog changes, not row data).

In production:

- `ALTER TABLE ... DETACH PARTITION ... CONCURRENTLY` (PostgreSQL 14+) avoids blocking queries on the
  parent for the duration. It cannot run inside a transaction block (so it is not in the DO loop), and
  it is refused while the table has a default partition: `cannot detach partitions concurrently when a
  default partition exists`. One more reason to avoid needing the default partition.
- Archive before dropping: `pg_dump -t perf.orders_2021_01`, or keep detached tables in an `archive`
  schema or on cheaper storage for a while.
- The `DELETE` comparison ran inside a transaction that was rolled back, yet its WAL was still
  written. WAL records changes as they happen, not on commit.

## 5.5: creating partitions ahead of time

A default partition must never contain rows that belong to a range you are about to create, because
creating the range would silently move them. PostgreSQL scans the default partition to check, and
refuses: `updated partition constraint for default partition "orders_default" would be violated by
some row`. The repair is the detach, create, move, re-attach sequence in the solution. It runs in one
transaction and holds strong locks on the parent while it does, so it is a maintenance-window job on
a large table.

The real fix is never to need it:

- Create partitions in advance: a scheduled job (cron, `pg_cron`, or the application's migration tool)
  that always keeps the next few months in place, or the `pg_partman` extension, which also handles
  retention.
- Monitor the default partition: `SELECT count(*) FROM orders_default` should always be 0, and an alert
  should fire if it is not.
- Use the same naming convention everywhere (`orders_YYYY_MM`) so scripts can find partitions.

## 5.6: other partitioning methods

| Method | Use when | Example |
| --- | --- | --- |
| `RANGE` | Time-series data with time-based retention; the most common case | orders, events, logs by month |
| `LIST` | A small set of known values with different handling | `region IN ('eu')`, a large tenant in its own partition |
| `HASH` | Spreading write load or vacuum work when there is no natural range | `PARTITION BY HASH (customer_id)` with modulus 16 |

Partitions can themselves be partitioned (range by month, then list by region). Keep the total number
small: a few hundred partitions at most, unless you have measured that planning time stays acceptable.

## When not to partition

- The table fits comfortably on one machine's disk and the hot set fits in memory. An index is
  simpler.
- Most queries do not filter on any candidate key.
- You need foreign keys to it from many tables and cannot add the partition key to them.
- You hope it will fix slow queries. It rarely does by itself; first read the plan (Week 06).

## Common mistakes

- Expecting a primary key on `id` alone.
- Filtering with a function of the partition key, so nothing is pruned.
- Thousands of tiny partitions (daily partitions of a small table).
- No job creating future partitions; the first insert of a new month fails or lands in the default.
- Deleting old data with `DELETE` on a partitioned table instead of dropping partitions.
- Testing on a few rows. Pruning is visible with any size, but the costs and savings only show at
  scale.

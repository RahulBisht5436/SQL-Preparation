# Exercise 3 - Explanation

Index design starts from the **queries**, not the tables: list the important queries, find the
predicate and the sort of each, and choose the fewest indexes that serve them. Then measure the cost,
because every index is paid for on every write.

## Results

Measured on the lab, warm cache:

| Query | Before | Index | After |
| --- | --- | --- | --- |
| Q1, customer 4242 | Parallel Seq Scan, ~8,300 pages, 15-75 ms | `(customer_id, order_date DESC)` | ~0.3 ms, ~11 pages |
| Q1, customer 1 | same | same | ~0.2 ms, ~11 pages |
| Q2 pending queue | Parallel Seq Scan + top-N sort, ~20 ms | partial `(order_date) WHERE status = 'pending'`, 128 kB | ~0.1 ms, 3 pages |
| Q3 one week | Parallel Seq Scan, ~15 ms | BRIN `(order_date)`, 24 kB | ~2 ms, 261 pages |
| Q4 status per customer | Bitmap Heap Scan, ~7,800 heap pages, ~12 ms | `... INCLUDE (status)` + `VACUUM` | Index Only Scan, ~130 pages, ~4 ms |
| Q5 product 777 | Parallel Seq Scan of 2M rows, ~16,000 pages, ~120 ms | `order_items (product_id)` | ~0.1 ms, 4 pages |

## Q1: column order and the sort

**`(customer_id)` alone** looks fine with customer 4242 (30 orders, under 1 ms). With customer 1 it
fetches all 21,581 orders from about 7,700 heap pages and sorts them to keep 20: about 125 ms. Always
test an index with the **worst** value of the column, not a typical one. Skewed data is the norm.

**`(customer_id, order_date DESC)`**: in a B-tree, entries are sorted by the first column, then by the
second within equal first columns. All of customer 1's entries are adjacent and already newest first,
so the scan reads 20 entries and stops (`Limit` above an `Index Scan`, no `Sort` node). Cost no longer
depends on how many orders the customer has.

The rule for a multicolumn B-tree: **equality columns first, then the range or sort column.** The
index is usable for any leading prefix of its columns:

| Query on `(customer_id, order_date)` | Uses the index? |
| --- | --- |
| `customer_id = ?` | Yes |
| `customer_id = ? AND order_date >= ?` | Yes, as one range |
| `customer_id = ? ORDER BY order_date DESC LIMIT 20` | Yes, no sort needed |
| `order_date >= ?` alone | Not efficiently: no leading column (PostgreSQL 18 can sometimes "skip scan" a low-cardinality leading column) |

**The other order, `(order_date, customer_id)`**, is ignored for Q1: one customer's entries are
scattered across the whole index.

`DESC` in the index is optional here (a B-tree can be read backwards), but it matters for mixed
directions such as `ORDER BY customer_id, order_date DESC` read forwards.

## Q2: a partial index

Only 0.5% of orders are pending, and the queue never asks about the others. A partial index stores
only those rows: **128 kB** instead of about 7 MB for an index on `status`, already ordered by date,
and inserting a delivered order does not touch it at all.

The planner uses a partial index only when it can **prove** that the query's `WHERE` implies the
index's `WHERE`. `status = 'pending'` written literally works; `status = $1` with a generic prepared
plan does not, because the value is unknown when the plan is made.

Good candidates: queues (`WHERE processed_at IS NULL`), soft-deleted rows (`WHERE deleted_at IS NULL`),
and uniqueness for a subset (Week 05: one primary phone per patient).

## Q3: BRIN

A BRIN (Block Range INdex) stores, for each range of 128 table pages, only the minimum and maximum
`order_date`. A query for one week skips every range whose min-max does not overlap: **24 kB** of
index instead of about **21 MB** for a B-tree.

It works here because `perf.orders` is append-only in date order: `pg_stats.correlation` for
`order_date` is `1` (physical order equals logical order), so each block range covers a narrow date
interval. `customer_id` has a correlation of about 0, and a BRIN on it would match every range.

The trade-off: BRIN is **lossy**. The plan shows `Bitmap Heap Scan` with `Recheck Cond`: it reads
every page of each matching range (261 pages for about 4,800 rows) and rechecks each row. A B-tree on
`order_date` answers the same query in about 0.5 ms. Choose BRIN for very large, naturally ordered,
append-mostly tables (events, logs, time series) where B-tree size and maintenance hurt. Updates that
move rows, or bulk loads out of order, destroy the correlation.

## Q4: covering indexes and index-only scans

An index-only scan answers a query from the index alone, without visiting the table. Two conditions:

- **Every column the query needs is in the index.** `INCLUDE (status)` stores `status` in the leaf
  pages without making it part of the key, so it does not affect the sort order or uniqueness.
- **The visibility map says the page is all-visible.** An index entry does not know whether its row
  version is visible to your transaction; only the heap knows. The visibility map has one bit per heap
  page saying "every row here is visible to everyone", and `VACUUM` sets it. Where it is set, the heap
  visit is skipped. `Heap Fetches` in the plan counts the pages that still had to be checked.

Rather than keeping both `(customer_id, order_date DESC)` and a covering version, **replace** the first
one: the covering index serves Q1 and Q4. Two indexes that start with the same columns are a classic
source of waste (Exercise 7 finds them).

The covering index is 47 MB against about 30 MB without `status`. Covering indexes are worth it for hot
queries, not as a default.

## Q5: the foreign-key index

The same lesson as Exercise 1.2, now measured: 120 ms becomes 0.1 ms, and deleting a product no longer
scans 2 million rows for the foreign-key check. It even becomes an index-only scan, since `COUNT(*)`
needs no column from the table.

## The write cost

Inserting 100,000 orders, in a transaction that is rolled back:

| | Insert node | Buffers touched | Foreign-key trigger | Total |
| --- | --- | --- | --- | --- |
| Primary key only | ~190 ms | ~443,000 | ~1.5 s | ~1.7 s |
| Plus the 3 indexes on `orders` | ~440 ms | ~999,000 | ~1.5 s | ~2.0 s |

Two lessons:

- Each index more than doubled the insert work here. On write-heavy tables, every index needs a reason.
- The **foreign-key check** (one primary-key lookup in `customers` per row, run by a trigger) cost more
  than all the indexes together. Bulk loads often drop or defer constraints and indexes, load, then
  re-create them, which is exactly how `datasets/03-large-dataset.sql` builds `perf`.

Note that `idx_scan` in `pg_stat_user_indexes` may lag by a second or so after a query: statistics are
flushed in the background.

## On a live system

- `CREATE INDEX` blocks writes to the table for the whole build. Use `CREATE INDEX CONCURRENTLY`: it
  takes longer and cannot run in a transaction, but inserts and updates continue. If it fails it
  leaves an `INVALID` index: check `pg_index.indisvalid`, drop it and retry.
- Test with production-sized data. Every index in this exercise "works" on 30 rows.

## Common mistakes

- Indexing every column one by one. PostgreSQL can combine single-column indexes (BitmapAnd), but a
  well-ordered multicolumn index is usually far better, and the rest is pure write cost.
- Testing with a typical value instead of the most skewed one.
- Putting the range column before the equality column.
- Expecting an index-only scan right after a bulk load, before `VACUUM` has set the visibility map.
- Keeping a narrow index alongside a wider one with the same leading columns.

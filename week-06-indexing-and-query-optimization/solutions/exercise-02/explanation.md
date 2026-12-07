# Exercise 2 - Explanation

`EXPLAIN` shows the plan the planner chose; `EXPLAIN ANALYZE` runs it and adds what actually happened;
`BUFFERS` adds how many 8 kB pages each step touched. Pages are the most stable measure: timings
change with the cache and the machine, page counts do not.

## How to read a plan node

```text
Index Scan using orders_pkey on orders  (cost=0.42..8.44 rows=1 width=37) (actual time=0.031..0.032 rows=1 loops=1)
  Index Cond: (order_id = 123456)
  Buffers: shared hit=7
```

- **cost=0.42..8.44**: the planner's estimate in arbitrary units (roughly "pages read"): the cost to
  return the first row, then all rows. Used only to compare plans with each other.
- **rows=1** (first parenthesis): estimated rows. **rows=1** (second): actual rows, *per loop*.
- **loops**: how many times the node ran. Multiply rows and time by loops for the total.
- **Buffers: shared hit=7 read=0**: pages found in PostgreSQL's cache (hit) or fetched from the
  operating system (read). `dirtied` and `written` appear for writes.
- Plans are trees: read from the most indented node outwards. Each parent consumes its children's rows.

## The plans

Numbers from the lab on a warm cache; yours will be close.

| # | Plan | Rows (est. / actual) | Buffers | Time |
| --- | --- | --- | --- | --- |
| 2.1 | Index Scan using `orders_pkey` | 1 / 1 | 7 | 0.1 ms |
| 2.2 | Gather, Parallel Seq Scan, `Rows Removed by Filter: 333331` per worker | ~20 / 6 | ~8,300 | 15 ms |
| 2.3 | Index Scan, `Index Cond: order_id >= 1000 AND order_id <= 1100` | 80 / 101 | 6 | 0.03 ms |
| 2.4 | Limit, Gather Merge, Sort (`top-N heapsort, 26kB`), Parallel Seq Scan | 10 / 10 | ~8,400 | 40 ms |
| 2.5 | Finalize GroupAggregate, Partial HashAggregate, Parallel Hash Join | 12 / 12 | ~9,500 | 120 ms |

- **2.1** One descent of the primary-key B-tree, from the root through an internal page to a leaf,
  then one visit to the heap page that holds the row: a handful of pages whatever the table size. A
  B-tree over a million rows is only 3 levels deep; over a billion, about 4 or 5.
- **2.2** No index on `customer_id`, so every row is checked. PostgreSQL splits the scan between the
  leader and 2 workers (`loops=3`), then `Gather` collects the results. The estimate (~20) is the
  average orders per non-frequent customer; customer 50000 has 6. Not a bad plan, given the indexes:
  the only alternative is the same scan without parallelism. Exercise 3 fixes the cause.
- **2.3** A range on an indexed column is one descent to the first key, then a walk along the leaf
  pages. 101 rows in 6 pages, because `order_id` follows insertion order, so the rows are physically
  adjacent.
- **2.4** Without an index on `order_date`, all million rows are read. `top-N heapsort` keeps only the
  10 best rows in a small heap (26 kB) instead of sorting everything, so `LIMIT` still helps memory, not
  I/O. With an index on `order_date`, this becomes "read the last 10 index entries": 0.1 ms.
- **2.5** The planner hashes the smaller input (`customers`, 100,000 rows, about 6 MB of hash table)
  and streams `orders` past it. With parallelism, each worker computes a `Partial` aggregate of the
  rows it saw (12 groups each) and the leader combines them in `Finalize`. The query must read every
  order, so no index helps: 120 ms is the cost of the question, not of a missing index.

## 2.6 The small table and missing statistics

Straight after a reset, `public.orders` has **never been analysed**: `pg_class.reltuples` is `-1`.
Autovacuum only analyses a table after 50 rows plus 10% have changed, which 30 rows loaded by a script
never reach. Without statistics the planner assumes a default size of 10 pages, and on a table of
that size a Bitmap Index Scan looks cheaper.

After `ANALYZE orders`, it knows the table is **one page**, and a Seq Scan wins: one page read instead
of an index page plus the same table page. "The planner ignored my index" on a small table is the
planner being right.

Two lessons for production:

- **Load data, then `ANALYZE`.** Restores, bulk loads and new tables start without statistics.
- `ANALYZE` writes the page and row counts (`relpages`, `reltuples`) **in place**, outside the
  transaction, so they survive a `ROLLBACK`. Exercise 6 runs into this.

## 2.7 Plans for writes

- `EXPLAIN UPDATE ...` plans the statement **without running it**: estimates only, nothing changes.
- `EXPLAIN ANALYZE UPDATE ...` **runs** it. Wrap it in `BEGIN; ... ROLLBACK;` to see real numbers
  without keeping the change. Triggers and foreign-key checks also run, and their time is reported
  separately (`Trigger for constraint ...`).

The `Update` node reports `rows=0` because it returns no rows to the client; the rows it changed come
from the child node (here an Index Scan on the primary key).

## Common mistakes

- Comparing `cost` with milliseconds. Cost is a relative unit for choosing between plans.
- Reading `rows` without `loops`: `rows=2 loops=3` is 6 rows.
- Timing only the first run (cold cache) or only the second (warm cache) and presenting either as "the"
  time. Report buffers.
- Running `EXPLAIN ANALYZE DELETE ...` on real data outside a transaction.
- Concluding that an index is broken because a 30-row table does not use it.

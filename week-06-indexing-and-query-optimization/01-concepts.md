# Week 06 Concepts - Indexing and Query Optimisation

SQL says **what** you want; the database decides **how** to get it. This week is about that "how":
how rows are stored, how indexes find them, how the planner chooses between strategies, and how to
help it. Each part starts in plain English, then gets precise, then looks at production systems.

The numbers in this file were measured on the lab's `perf` schema (1,000,000 orders, 2,000,000 order
lines). Build it with `.\lab.ps1 bigdata` and reproduce them; yours will differ in milliseconds, not in
shape.

---

# Part 1 - How data is stored and found

## 1. In plain English: why queries get slow

A book without an index: to find every page that mentions "BRIN", you read the whole book. A book with
an index: you look up "BRIN", get page numbers, and turn to them. The index is extra pages at the back,
it must be updated whenever the book changes, and for a 3-page pamphlet it is not worth opening.

Databases work the same way. Without an index, finding one customer's orders means reading every
order. With the right index, it means reading a handful of pages. Most slow queries are one of three
things:

- **Reading far more data than the answer needs** (a missing or unusable index, a query shape that
  forces a full scan, `OFFSET 200000`).
- **Running far more queries than needed** (the N+1 pattern: one query per row in a loop).
- **The planner choosing badly** because its picture of the data (the statistics) is wrong.

## 2. Pages, the heap and row versions

PostgreSQL stores a table as a file of **8 kB pages**. Rows are placed in whatever page has room, in
no particular order: the table is a **heap**. Each row version has a physical address, the **ctid**
(page number, slot), which you can see with `SELECT ctid, * FROM orders LIMIT 3;`.

Three consequences matter all week:

- **The unit of I/O is the page, not the row.** Reading one 37-byte row costs a whole 8 kB page. That
  is why plans report **buffers** (pages), and why "how many pages" predicts performance better than
  "how many rows".
- **An `UPDATE` writes a new row version**, and the old one becomes dead until `VACUUM` removes it
  (MVCC, Week 07). Indexes point to row versions, so an update may also add index entries.
- **A row's visibility is stored in the heap**, not in the index. An index can say "a row with
  `customer_id = 1` lives at page 4211, slot 7", but not whether your transaction can see it.

`perf.orders` is about 8,300 pages (65 MB). A query that reads all of them in 15 ms is fast for what it
does, and still 100x slower than one that reads 10 pages.

## 3. The sequential scan

A **Seq Scan** reads every page of the table in physical order and tests every row against the
`WHERE` clause. It sounds wasteful, but it has two strong points:

- **Sequential I/O is cheap.** Disks and the operating system read ahead; reading consecutive pages
  is much faster than jumping around.
- **No overhead per row found.** When a query needs a large fraction of the table (say, more than 5 to
  10% of rows, depending on row width and caching), a sequential scan beats an index, which pays one
  random page access per row.

On a large table, PostgreSQL splits a sequential scan across **parallel workers** (`Gather`,
`Parallel Seq Scan`), by default up to 2 per query (`max_parallel_workers_per_gather`).

## 4. The B-tree index

A B-tree index is a separate structure that keeps **(key, ctid)** pairs **sorted by key**, in pages
arranged as a balanced tree:

```mermaid
flowchart TD
    R["Root page<br/>keys 1 - 299999 | 300000 - 599999 | ..."]
    R --> B1["Internal page<br/>keys 1 - 299999"]
    R --> B2["Internal page<br/>keys 300000 - 599999"]
    B1 --> L1["Leaf page<br/>123455 → (4211,6)<br/>123456 → (4211,7)<br/>123457 → (4211,8)"]
    B1 --> L2["Leaf page<br/>123458 ..."]
    L1 -. "sibling link" .-> L2
    L1 --> H["Heap page 4211<br/>the row itself"]
```

- **Lookup**: start at the root, follow the child whose key range contains the value, reach a leaf,
  then visit the heap page that the ctid points to. Each page holds hundreds of keys, so the tree is
  very shallow: about 3 levels for a million rows, 4 or 5 for a billion. That is why a primary-key
  lookup on `perf.orders` touches about 7 pages, whatever the table size.
- **Range scan**: descend once to the first key, then walk the leaf pages left to right through
  sibling links. `BETWEEN 1000 AND 1100` reads 101 entries from a couple of leaf pages.
- **Ordered output**: the leaves are sorted, so an index can return rows in key order (or reverse
  order) without a `Sort`, and `ORDER BY ... LIMIT 10` can stop after 10 entries.
- **Maintenance**: every insert adds an entry in the right place; a full page splits in two. Deletes
  and updates leave dead entries until `VACUUM`. PostgreSQL (13+) deduplicates repeated keys in leaf
  pages, which keeps indexes on low-cardinality columns smaller.

A B-tree supports `=`, `<`, `<=`, `>`, `>=`, `BETWEEN`, `IN`, `IS NULL`, and `LIKE 'prefix%'` (with
the right operator class). It cannot help with `<>`, `LIKE '%middle%'`, or a function applied to the
column.

## 5. Indexes you get for free, and the ones you do not

| Created automatically | Not created automatically |
| --- | --- |
| `PRIMARY KEY`: a unique B-tree | `FOREIGN KEY` columns (the referencing side) |
| `UNIQUE` constraint: a unique B-tree | Columns you filter, join or sort by |
| `EXCLUDE` constraint: the GiST (or other) index it needs | Expressions (`LOWER(email)`) |

The missing foreign-key index is the most common gap in real schemas: deleting a parent row must
check the child table for references, and without an index that is a full scan of the child, once per
deleted parent (Exercise 1). MySQL's InnoDB creates foreign-key indexes automatically; PostgreSQL, SQL
Server and Oracle do not.

---

# Part 2 - Reading execution plans

## 6. EXPLAIN and EXPLAIN ANALYZE

```sql
EXPLAIN SELECT ...;                       -- the chosen plan, with estimates; does not run the query
EXPLAIN (ANALYZE, BUFFERS) SELECT ...;    -- runs it; adds actual rows, time and pages per node
EXPLAIN (ANALYZE, BUFFERS, SETTINGS) ...; -- also lists non-default planner settings
EXPLAIN (FORMAT JSON) ...;                -- machine-readable, for visualisers
```

`ANALYZE` **runs the statement**, including `INSERT`, `UPDATE` and `DELETE`, triggers and all. Wrap
writes in `BEGIN; ... ROLLBACK;`. Since PostgreSQL 18, `BUFFERS` is included by default with
`ANALYZE`; the lab runs 17, so ask for it.

## 7. Reading one node

```text
Index Scan using orders_pkey on orders  (cost=0.42..8.44 rows=1 width=37) (actual time=0.031..0.032 rows=1 loops=1)
  Index Cond: (order_id = 123456)
  Buffers: shared hit=7
```

| Part | Meaning |
| --- | --- |
| `cost=0.42..8.44` | Estimated cost to return the first row, and all rows, in planner units |
| `rows=1` (first) | Estimated rows returned by this node, per loop |
| `width=37` | Estimated average row size in bytes |
| `actual time=0.031..0.032` | Milliseconds to the first row and to the last, per loop |
| `rows=1` (second) | Actual rows, **per loop** |
| `loops=1` | How many times the node ran (multiply rows and time by this) |
| `Index Cond` | The part of `WHERE` used to search the index |
| `Filter` / `Rows Removed by Filter` | Conditions checked row by row after fetching, and how many rows they discarded |
| `Buffers: shared hit=7 read=0` | Pages found in PostgreSQL's cache / fetched from the operating system |

A plan is a tree. Read it from the **most indented** nodes (which produce rows) outwards (which
consume them). The top node's time is the query's time.

## 8. Scan nodes

| Node | What it does | When the planner picks it |
| --- | --- | --- |
| `Seq Scan` | Reads every page | No usable index, or a large fraction of the rows is needed, or a tiny table |
| `Index Scan` | Walks the index, visits the heap for each match, returns rows in index order | Few rows; or rows needed in index order |
| `Index Only Scan` | Answers from the index alone, visiting the heap only for pages not marked all-visible (`Heap Fetches`) | Every needed column is in the index |
| `Bitmap Index Scan` + `Bitmap Heap Scan` | Collects matching ctids into a bitmap of pages, then reads those pages in physical order | A moderate number of rows; combining indexes (`BitmapAnd`, `BitmapOr`) |

A bitmap scan sits between an index scan and a sequential scan: it reads each needed page once, in
order, but loses the index order. If the bitmap does not fit in `work_mem` it becomes **lossy**
(remembers pages, not rows) and must `Recheck` every row on those pages.

## 9. Join nodes

| Node | How it works | Good when | Cost grows with |
| --- | --- | --- | --- |
| `Nested Loop` | For each outer row, look up matching inner rows (ideally via an index) | The outer side is small and the inner side has an index | outer rows x cost per lookup |
| `Hash Join` | Build a hash table from the smaller input, stream the larger one past it | Large inputs, equality joins, no useful order | both inputs, once each; memory for the hash |
| `Merge Join` | Walk two inputs sorted on the join key in step | Both inputs already sorted (indexes), or very large inputs | both inputs, plus sorting if needed |

A `Memoize` node (PostgreSQL 14+) above the inner side of a nested loop caches lookups for repeated
keys. The choice between these algorithms depends almost entirely on the **estimated row counts**,
which is why misestimates (Part 5) cause the worst plans.

## 10. Sorting, aggregation, limits and parallelism

- `Sort`: `quicksort` in memory, `external merge` on disk if it exceeds `work_mem`, or
  `top-N heapsort` when a `LIMIT` means only the best N rows need to be kept.
- `Incremental Sort` (13+): input already sorted on a prefix of the keys; only groups are sorted.
- `HashAggregate` (hash table of groups; spills to disk in batches if it exceeds memory) and
  `GroupAggregate` (sorted input).
- `Limit`: stops pulling rows from its child once it has enough. Only cheap if the child can produce
  rows in the right order without reading everything (an index, not a `Sort`).
- `Gather` / `Gather Merge`: collect rows from parallel workers. `Partial` and `Finalize` aggregates
  split an aggregation between workers and the leader.

## 11. The cost model

The planner generates candidate plans, estimates each one's cost, and picks the cheapest. Costs are
built from a few settings:

| Setting | Default | Meaning |
| --- | --- | --- |
| `seq_page_cost` | 1.0 | Read one page sequentially (the unit) |
| `random_page_cost` | 4.0 | Read one page at a random position |
| `cpu_tuple_cost` | 0.01 | Process one row |
| `cpu_index_tuple_cost` | 0.005 | Process one index entry |
| `cpu_operator_cost` | 0.0025 | Evaluate one operator or function |
| `effective_cache_size` | 4 GB | How much data the planner may assume is cached |

`random_page_cost = 4` assumes spinning disks with little caching. On SSDs with a mostly cached working
set, 1.1 to 2 is common. Change it at the server level, with measurements, not per query.

Costs are only as good as the **row estimates** they multiply. A plan that is "wrong" is almost always
a plan built on a wrong row count.

---

# Part 3 - Designing indexes

## 12. Selectivity: when an index helps

**Selectivity** is the fraction of rows a condition keeps. An index pays off when the condition is
selective: `customer_id = 4242` keeps 30 rows out of a million (0.003%). `status = 'delivered'` keeps
89%, and an index on it is useless for that value; reading the whole table sequentially is cheaper
than a million random heap visits.

The same column can be selective for one value and not for another: `status = 'pending'` keeps 0.5%.
That is what partial indexes (section 15) exploit.

**Always test with the worst value.** An index on `customer_id` made customer 4242's page take 0.9 ms,
and customer 1's (21,581 orders) take 125 ms (Exercise 3).

## 13. Multicolumn indexes and column order

An index on `(a, b)` is sorted by `a`, then by `b` within each `a`, like a phone book sorted by last
name, then first name. It can serve:

- `a = ?` (a leading prefix)
- `a = ? AND b = ?`, `a = ? AND b > ?` (one contiguous range)
- `a = ? ORDER BY b` (already sorted, so no `Sort`, and `LIMIT` stops early)

It cannot efficiently serve `b = ?` alone: the `b` values are scattered across every `a`. (PostgreSQL
18 can sometimes "skip scan" a leading column with few distinct values; do not design for it.)

**The rule: equality columns first, then the range or sort column.** For "a customer's 20 newest
orders":

| Index | Customer 1 (21,581 orders) |
| --- | --- |
| none | Parallel Seq Scan, ~8,300 pages |
| `(customer_id)` | reads all 21,581 matches from ~7,700 heap pages, sorts them, keeps 20: ~125 ms |
| `(customer_id, order_date DESC)` | reads 20 index entries and stops: ~11 pages, ~0.2 ms |
| `(order_date, customer_id)` | not used for this query |

Put the most selective column first only as a tie-breaker between equality columns; the
equality-before-range rule matters far more.

## 14. Covering indexes and index-only scans

If every column a query needs is in the index, PostgreSQL can skip the heap: an **index-only scan**.

```sql
CREATE INDEX ON perf.orders (customer_id, order_date DESC) INCLUDE (status);
```

`INCLUDE` columns are stored in the leaf pages but are not part of the key: they do not affect
ordering or uniqueness, and cannot be searched on.

The catch is visibility (section 2). The index cannot tell whether a row version is visible, so
PostgreSQL checks the **visibility map**: one bit per heap page meaning "every row here is visible to
every transaction". `VACUUM` sets the bits; any change to a page clears its bit. Where the bit is set,
the heap visit is skipped. `Heap Fetches` in the plan counts the pages that were checked anyway. On a
table that has just been loaded, or that changes constantly, an index-only scan can visit the heap as
often as a normal index scan.

Measured (Exercise 3, Q4): status counts for customer 1 went from about 7,800 heap pages to about 130
index pages after `INCLUDE (status)` and `VACUUM`.

## 15. Partial and expression indexes

A **partial index** contains only the rows matching its `WHERE`:

```sql
CREATE INDEX ON perf.orders (order_date) WHERE status = 'pending';    -- 128 kB, not 21 MB
```

The query must contain a condition that **implies** the index's predicate (`status = 'pending'`
literally). Use it for queues, "active" subsets (`WHERE deleted_at IS NULL`), and partial uniqueness.

An **expression index** indexes a computed value:

```sql
CREATE UNIQUE INDEX ON perf.customers (LOWER(email));
SELECT ... WHERE LOWER(email) = 'user4000@example.com';                -- must match the expression exactly
```

Expression indexes get their own statistics from `ANALYZE`, which can also fix estimates for the
expression.

## 16. Index types beyond the B-tree

| Type | Good for | ShopSphere example |
| --- | --- | --- |
| **B-tree** (default) | Equality, ranges, sorting, prefixes | Almost everything |
| **Hash** | Equality only; occasionally smaller than a B-tree | Rarely worth choosing (crash-safe since PostgreSQL 10) |
| **GIN** (inverted) | Values that contain many keys: `JSONB`, arrays, full-text `tsvector`, trigrams | `attributes @> '{"colour":"black"}'`, `email LIKE '%4000%'` with `pg_trgm` |
| **GiST** | Overlap and nearest-neighbour: ranges, geometry, exclusion constraints | Week 05's `EXCLUDE USING gist` for appointments |
| **SP-GiST** | Space-partitioned data: points, IP ranges, text prefixes | Rare in business schemas |
| **BRIN** | Huge tables whose physical order follows a column | `orders.order_date` on an append-only table: 24 kB instead of 21 MB |

**BRIN** stores the min and max of each range of 128 pages. It only works when the column is
correlated with physical order (`pg_stats.correlation` near 1 or -1), it is lossy (rechecks every row
of each matching range), and it is slower than a B-tree for small ranges. Its strengths are size and
almost free maintenance on time-series and log tables.

**Trigram GIN** (`pg_trgm`): every 3-character substring is indexed, so `LIKE '%4000%'`, `ILIKE` and
regular expressions can use an index. Patterns shorter than 3 characters cannot.

## 17. The cost of an index

Every index costs, on every write and forever:

- **Writes**: each `INSERT` adds an entry to every index; each `UPDATE` of an indexed column adds
  entries; dead entries must be vacuumed. Inserting 100,000 orders took about 190 ms of insert work
  with one index and about 440 ms with four (Exercise 3).
- **HOT updates lost**: PostgreSQL can update a row without touching any index (a heap-only tuple)
  when no indexed column changes and the page has room. Indexing a frequently updated column (such as
  `updated_at` or `status`) disables that for those updates.
- **Space and memory**: indexes compete with tables for cache. On `perf.orders` the indexes from this
  week's exercises are larger than the table.
- **Planning time** and **maintenance**: more candidate plans, longer `VACUUM`, longer backups and
  restores.

An index must serve a real, frequent or critical query. "Might be useful" is not a reason.

## 18. Clustered tables in other databases

| Database | Table storage | Secondary index points to |
| --- | --- | --- |
| PostgreSQL | Heap (unordered) | The row's physical address (ctid) |
| MySQL InnoDB | Clustered by primary key (the table *is* a B-tree) | The primary key value, then a second lookup |
| SQL Server | Clustered index (usually the primary key) or a heap | The clustering key, or the row ID for heaps |
| Oracle | Heap by default; index-organised tables optional | The row ID |

In clustered storage, a range scan on the primary key reads physically adjacent rows, and a random
primary key (UUIDv4) scatters inserts across the whole table (Week 05's UUIDv7 discussion). PostgreSQL's
`CLUSTER` command physically reorders a table once by an index; the order is not maintained afterwards.

---

# Part 4 - Writing queries the planner can help

## 19. SARGable predicates

A predicate is **SARGable** (Search ARGument-able) when the indexed column stands alone on one side of
a comparison, so the condition maps to an index range. Measured on `perf`:

| Not SARGable | SARGable | Before / after |
| --- | --- | --- |
| `order_date::date = '2024-06-15'` | `order_date >= '2024-06-15' AND order_date < '2024-06-16'` | 18 ms / 0.1 ms |
| `EXTRACT(YEAR FROM order_date) = 2024 AND EXTRACT(MONTH ...) = 6` | `order_date >= '2024-06-01' AND order_date < '2024-07-01'` | 40 ms / index scan |
| `order_id = 123456.0` (numeric against bigint) | `order_id = 123456` | 25 ms / 0.1 ms |
| `LOWER(email) = ?` with an index on `email` | the same, with an index on `LOWER(email)` | 20 ms / 0.05 ms |
| `email LIKE '%4000%'` with a B-tree | the same, with a trigram GIN index | 6 ms / 0.08 ms |
| `price * 1.18 > 100` | `price > 100 / 1.18` | |
| `COALESCE(deleted_at, 'infinity') > now()` | `deleted_at IS NULL OR deleted_at > now()` | |

Move computation to the constant side, compare with values of the column's own type, or index the
expression.

**Half-open ranges for dates.** `BETWEEN '2024-12-01' AND '2024-12-31'` on a timestamp stops at
`2024-12-31 00:00:00` and silently drops the last day (Exercise 4.2). `>= start AND < next_start` is
SARGable and correct for every date and time type.

## 20. OR, IN and NOT

- `a = 1 OR b = 2`: PostgreSQL combines two indexes with `BitmapOr`, so it is fine when **both**
  branches have an index. If either branch has none, the whole query falls back to a sequential scan.
- `col IN (1, 2, 3)` and `col = ANY($1)` use an index like repeated equality.
- `<>`, `NOT IN` and `NOT LIKE` are rarely selective, and no index helps with "everything except".
  Remember Week 02: `NOT IN` with a `NULL` in the list returns no rows; use `NOT EXISTS`.

## 21. Pagination: OFFSET against keyset

`OFFSET n` reads and discards `n` rows. On `perf.orders`, page 1 takes 0.2 ms and page 10,001
(`OFFSET 200000`) about 55 ms, reading 200,020 rows to return 20. Keyset pagination remembers the
last row's sort key and seeks to it:

```sql
SELECT ... FROM orders
WHERE  (order_date, order_id) < (:last_date, :last_id)
ORDER  BY order_date DESC, order_id DESC
LIMIT  20;
```

With an index on `(order_date, order_id)` every page costs the same (0.2 ms on `perf`). The sort must
end with a unique column (the tie-breaker), and the row comparison only works when every column is
sorted in the same direction. Keyset pages are also stable under concurrent inserts, which shift every
`OFFSET` page. The price: no "jump to page 500".

## 22. The N+1 problem

```text
orders = query("SELECT * FROM orders WHERE customer_id = ?", 1)
for order in orders:                                    -- 21,581 iterations for customer 1
    order.items = query("SELECT * FROM order_items WHERE order_id = ?", order.id)
```

Each query is fast, so nothing appears in the slow-query log, but 21,582 round trips at 0.2 ms each is
over 4 seconds. ORMs generate this pattern whenever code touches a lazy-loaded relationship in a loop.
Fix it with one set-based query (a join with aggregation), or with the ORM's eager loading, which
fetches all children in a second query (`WHERE order_id = ANY(...)`). Detect it by counting queries
per request, or with `pg_stat_statements` (section 30): a tiny query with a huge `calls` count.

## 23. Restrict first, then join

For a list page, choose the rows to show **before** joining and aggregating the details:

```sql
WITH page AS (SELECT order_id, order_date FROM orders WHERE customer_id = 1
              ORDER BY order_date DESC LIMIT 20)
SELECT p.order_id, SUM(oi.quantity) FROM page p JOIN order_items oi USING (order_id) GROUP BY p.order_id;
```

Aggregating customer 1's whole history and then applying `LIMIT 20` read about 22,500 pages (145 ms);
paginating first read about 100 (1.8 ms) (Exercise 7). `LIMIT` applies after `GROUP BY`, so the planner
cannot push it down for you.

## 24. Other rewrites worth knowing

- **`SELECT *`** transfers columns you do not need, prevents index-only scans, and breaks when columns
  are added. Name the columns.
- **`EXISTS` / `IN` / join**: PostgreSQL usually plans `EXISTS (subquery)` and `IN (subquery)` as the
  same semi-join. A plain join that you then `DISTINCT` does more work: use `EXISTS` for "has at least
  one".
- **`DISTINCT` and `ORDER BY`** cost a sort or a hash. Remove them where the result is already unique
  or the order is not needed (the application often re-sorts anyway).
- **Pre-aggregate** before joining when one side has many rows per key (Week 03's fan-out).
- **CTEs** are inlined by the planner since PostgreSQL 12, unless referenced twice or marked
  `MATERIALIZED`. Use `MATERIALIZED` deliberately, as an optimisation fence.
- **`COUNT(*)` on a large table** is a full scan (or an index-only scan) in PostgreSQL; there is no
  stored row count. For an approximate count, `pg_class.reltuples` is free.

---

# Part 5 - Statistics and the planner

## 25. What the planner knows

`ANALYZE` (run by autovacuum, or by you) samples `300 x default_statistics_target` rows (30,000 by
default) and stores per-column statistics, visible in `pg_stats`:

| Statistic | Used for |
| --- | --- |
| `null_frac` | `IS NULL` / `IS NOT NULL` |
| `n_distinct` | Equality on values not in the MCV list; `GROUP BY` group counts; joins |
| `most_common_vals`, `most_common_freqs` (MCV) | Equality on frequent values: exact frequencies |
| `histogram_bounds` | Range conditions on the remaining values |
| `correlation` | How well physical order follows the column: index scan cost, BRIN suitability |

`pg_class.reltuples` and `relpages` hold the table's row and page counts. At planning time the planner
scales them to the table's **current** size on disk, but the fractions (MCV, histogram) are only as
fresh as the last `ANALYZE`.

## 26. Where estimates go wrong

| Cause | Example on perf | Symptom |
| --- | --- | --- |
| **Correlated columns** | `city = 'London' AND country = 'UK'` | Estimated 412, actual 4,687: selectivities multiplied as if independent |
| **Skew outside the MCV list** | `customer_id = 50000` | Estimated about 20, actual 6; `n_distinct` sampled at 43,000 against 99,000 real |
| **Stale statistics** | 200,000 new pending orders, before `ANALYZE` | Estimated about 4,700 join rows, actual 210,000 |
| **Functions and expressions** | `WHERE LOWER(email) = ...` without an expression index | A default selectivity (0.5% for equality) |
| **Never analysed** | a freshly loaded table | Default size assumptions (Exercise 2.6) |
| **Generic plans** | a prepared statement whose best plan depends on the parameter | A plan made for "a typical value" runs for customer 1 |

## 27. Fixing estimates

- **Run `ANALYZE`** after bulk loads, restores and large migrations. For fast-changing tables, lower
  `autovacuum_analyze_scale_factor` per table.
- **Extended statistics** for correlated columns: `CREATE STATISTICS ... (dependencies, ndistinct, mcv)
  ON col_a, col_b FROM t;` then `ANALYZE`. London went from 412 to 4,847 estimated rows.
- **A higher statistics target** for skewed columns: `ALTER TABLE ... ALTER COLUMN ... SET STATISTICS
  1000;` (larger sample, more MCV entries), or set `n_distinct` explicitly when you know it.
- **Expression indexes** give expressions their own statistics.
- **Generic plans**: `plan_cache_mode = force_custom_plan` for a session or role whose queries need
  value-specific plans.

PostgreSQL has no built-in query hints, deliberately: fixing the statistics fixes every query that uses
them. `SET enable_nestloop = off` and similar settings are diagnostic tools, not production fixes. (The
`pg_hint_plan` extension exists for emergencies.)

## 28. Accurate does not mean faster

Exercise 6.3 has a lesson that surprises people. With stale statistics, the planner chose a nested loop
with 205,041 index probes. After `ANALYZE`, it chose a parallel hash join. On the lab, where everything
is cached, the stale plan was slightly **faster**. The cost model priced each probe as a possible
random disk read; on a laptop it was a memory access.

Correct estimates make plans **predictable**: their cost is bounded and grows smoothly with the data.
A plan that wins by luck on a warm cache is the one that collapses when the table outgrows memory or
the server restarts. Judge plans on production-like data and caching, not only on a warm laptop.

---

# Part 6 - Operating indexes in production

## 29. Building indexes safely

- `CREATE INDEX` blocks writes to the table (not reads) for the whole build.
- `CREATE INDEX CONCURRENTLY` allows writes during the build. It scans the table twice, waits for
  running transactions, cannot run inside a transaction block, and on failure leaves an **invalid**
  index that still slows writes: check `pg_index.indisvalid`, drop it, retry.
- `REINDEX INDEX CONCURRENTLY` rebuilds a bloated index the same way; `DROP INDEX CONCURRENTLY` drops
  one without blocking.
- Start migrations with `SET lock_timeout` (Week 05): even `CONCURRENTLY` needs a brief lock.

## 30. Finding the queries that matter: pg_stat_statements

`pg_stat_statements` records every statement shape (constants replaced by `$1`) with its call count,
total and mean time, rows and buffers. Sort by **total** time:

```sql
SELECT calls, round(total_exec_time) AS total_ms, round(mean_exec_time::numeric, 2) AS mean_ms,
       left(query, 60) AS query
FROM   pg_stat_statements
ORDER  BY total_exec_time DESC
LIMIT  10;
```

A 0.05 ms query run 2 million times costs more than a 150 ms report run 100 times. The extension must
be loaded at server start (`shared_preload_libraries`) and installed by a superuser, so the lab does
not offer it. Exercise 7's explanation shows a realistic snapshot.

Companions: `auto_explain` (logs the plans of statements slower than a threshold, from the
application's real parameters) and `log_min_duration_statement`.

## 31. Index hygiene

- **Unused indexes**: `pg_stat_user_indexes.idx_scan = 0`, read with care. Counters are per server
  (check replicas), cumulative since the last statistics reset, and blind to monthly jobs. Indexes
  behind constraints stay regardless.
- **Redundant indexes**: an index whose key columns are a leading prefix of another index on the same
  table (`(customer_id)` next to `(customer_id, order_date)`), unless it is unique, partial or on an
  expression.
- **Bloat**: deleted, updated and rolled-back rows leave dead index entries. `VACUUM` makes the space
  reusable but rarely shrinks the index; `REINDEX CONCURRENTLY` does. The partial index from Exercise 3
  grew from 128 kB to 12 MB after two rolled-back bulk inserts. Measure with `pgstattuple` before
  rebuilding.
- **Fill factor**: B-tree indexes leave 10% free space per page by default (`fillfactor = 90`) to
  absorb inserts; tables default to 100. Lowering a table's fill factor makes room for HOT updates.

## 32. A tuning method

1. **Measure the workload** and pick the query with the largest total time (`pg_stat_statements`), or
   the endpoint users complain about (count its queries).
2. **Reproduce on realistic data** and get `EXPLAIN (ANALYZE, BUFFERS)`.
3. **Find the expensive node**, and the lowest node where estimated and actual rows diverge.
4. **Fix the cause**, in roughly this order of preference: the query shape (N+1, non-SARGable
   predicate, `OFFSET`, restrict-first), the statistics, then an index.
5. **Change one thing at a time**, and measure again: plan, buffers, time.
6. **Account for the cost**: the write overhead of new indexes, and the indexes you can now drop.

## 33. Dialect differences

| Task | PostgreSQL | MySQL 8 | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| Plan with actual numbers | `EXPLAIN (ANALYZE, BUFFERS)` | `EXPLAIN ANALYZE` (8.0.18+) | Actual execution plan; `SET STATISTICS IO, TIME ON` | `DBMS_XPLAN.DISPLAY_CURSOR` with `gather_plan_statistics` |
| Covering columns | `INCLUDE (...)` | Add them to the key | `INCLUDE (...)` | Add them to the key |
| Partial index | `WHERE ...` | Not supported (use a generated column) | Filtered index `WHERE ...` | Function-based index on `CASE` |
| Expression index | `ON t (LOWER(col))` | Functional key parts (8.0.13+) | Index a computed column | Function-based index |
| Online build | `CREATE INDEX CONCURRENTLY` | `ALGORITHM=INPLACE, LOCK=NONE` | `WITH (ONLINE = ON)` (Enterprise) | `ONLINE` |
| Query hints | None built in | Optimizer hints `/*+ ... */` | `OPTION (...)`, table hints | `/*+ ... */` hints |
| Workload statistics | `pg_stat_statements` | `performance_schema`, sys schema | Query Store | AWR, `V$SQL` |

---

## Key takeaways

- Performance is pages read and queries issued. Measure buffers and query counts, not only
  milliseconds.
- A B-tree finds any row in a handful of pages, and returns rows in order. Column order in a
  multicolumn index decides which queries it serves: equality first, then range or sort.
- Indexes are not free: every one is paid for on every write. Design them from the queries.
- Keep indexed columns bare in `WHERE`: no functions, no casts, half-open date ranges.
- Use keyset pagination for deep pages, and set-based queries instead of N+1 loops.
- Most bad plans are bad estimates. Read estimated against actual rows, and fix the statistics.
- In production, fix the query with the largest total time first, one change at a time.

# Week 06 Interview Questions

Answer out loud before opening each answer. Level 1 questions come up in almost every SQL interview;
Level 3 questions are what senior and staff candidates are expected to reason through, usually as an
open discussion rather than a single correct answer.

---

## Level 1 - Fundamentals

**1. What is an index, and how does a B-tree index work?**

<details><summary>Answer</summary>

An index is a separate data structure that lets the database find rows without reading the whole
table, at the cost of extra storage and work on every write. A B-tree keeps (key, row address) pairs
sorted, in pages arranged as a balanced tree: a lookup descends from the root through internal pages to
a leaf, then fetches the row. Each page holds hundreds of keys, so the tree is only 3-4 levels deep
even for hundreds of millions of rows. Because leaves are sorted and linked, a B-tree also serves range
queries and returns rows in order, which lets `ORDER BY ... LIMIT` stop early.
</details>

**2. What is the difference between a clustered and a non-clustered index?**

<details><summary>Answer</summary>

A **clustered** index determines the physical order of the table: the table's rows are stored in the
leaf pages of the index, so there can be only one. SQL Server's clustered index and MySQL InnoDB's
primary key work this way, and their secondary (non-clustered) indexes point to the clustering key.
A **non-clustered** index is a separate structure that points to the rows. PostgreSQL tables are heaps,
so every PostgreSQL index is non-clustered and points to a physical row address; the `CLUSTER` command
reorders a table once but does not keep it ordered.
</details>

**3. Why isn't my index being used?**

<details><summary>Answer</summary>

The common reasons, in roughly the order to check them:

- **The predicate is not SARGable**: a function or cast on the column (`DATE(created_at)`,
  `LOWER(email)`, `id = 1.0`), a leading wildcard (`LIKE '%x'`), or an `OR` whose other branch has no
  index.
- **The index columns are in the wrong order** for the query (the filtered column is not a leading
  column).
- **The query is not selective**: it needs a large fraction of the table, so a sequential scan really
  is cheaper.
- **The table is tiny**, or the statistics are missing or stale, so the planner's estimates are wrong.
- **Collation or operator class**: `LIKE 'prefix%'` needs `text_pattern_ops` or the `C` collation.
- **A partial index** whose predicate the query does not imply.

Confirm with `EXPLAIN (ANALYZE, BUFFERS)` rather than guessing.
</details>

**4. How do you choose the column order of a composite index?**

<details><summary>Answer</summary>

From the query: **equality columns first, then the range or sort column**. For `WHERE customer_id = ?
AND order_date >= ? ORDER BY order_date`, the index is `(customer_id, order_date)`: all of one
customer's entries are adjacent and sorted by date, so the range is contiguous and no sort is needed.
The index then also serves queries on `customer_id` alone (the leftmost prefix), but not on
`order_date` alone. Among several equality columns, order matters less; pick the order that lets other
queries reuse the index's prefix.
</details>

**5. What is a covering index?**

<details><summary>Answer</summary>

An index that contains every column a query needs, so the query can be answered from the index alone
(an index-only scan). In PostgreSQL and SQL Server you add non-key columns with `INCLUDE (...)`; in
MySQL you add them to the key. In PostgreSQL the heap is skipped only for pages marked all-visible in
the visibility map, which `VACUUM` maintains, so a covering index helps most on tables that are not
updated constantly.
</details>

**6. What does `EXPLAIN ANALYZE` show that `EXPLAIN` does not, and what is the risk?**

<details><summary>Answer</summary>

`EXPLAIN` shows the chosen plan with **estimated** costs and rows. `EXPLAIN ANALYZE` **executes** the
query and adds actual rows, actual time and loops per node (and pages with `BUFFERS`). Comparing
estimated with actual rows is how you find misestimates. The risk is that it really runs the
statement: an `EXPLAIN ANALYZE DELETE` deletes. Wrap writes in `BEGIN; ... ROLLBACK;`.
</details>

**7. What are the downsides of indexes?**

<details><summary>Answer</summary>

Every index slows inserts, updates of its columns, and deletes (through vacuum); takes disk space and
competes for cache; adds to vacuum, backup and restore time; and gives the planner more options to
consider. In PostgreSQL, indexing a frequently updated column also prevents HOT updates for those
changes. On write-heavy tables, each index must justify itself.
</details>

**8. Why is `OFFSET` pagination slow on deep pages, and what is the alternative?**

<details><summary>Answer</summary>

`OFFSET n` reads and discards `n` rows, so page 10,000 costs as much as reading the first 10,000
pages. Keyset (cursor) pagination passes the last row's sort key and seeks to it:
`WHERE (created_at, id) < (:last_created_at, :last_id) ORDER BY created_at DESC, id DESC LIMIT 20`,
with a matching index. Every page costs the same and pages do not shift when new rows arrive. The
trade-off: no jumping to an arbitrary page number.
</details>

---

## Level 2 - Intermediate

**9. Walk me through reading this plan line: `Nested Loop (rows=12) (actual rows=48000 loops=1)`.**

<details><summary>Answer</summary>

The planner expected the join to produce 12 rows and it produced 48,000: a 4,000x underestimate. A
nested loop was chosen because 12 outer rows times an index probe is cheap; with 48,000 it may be far
worse than a hash join. Next steps: find the **lowest** node where estimate and actual diverge (often a
scan with a correlated or skewed filter), check its statistics in `pg_stats`, check when the table was
last analysed, and fix the estimate (`ANALYZE`, extended statistics, a higher statistics target)
rather than forcing the join type.
</details>

**10. Explain the three join algorithms and when each wins.**

<details><summary>Answer</summary>

- **Nested loop**: for each outer row, look up matches in the inner input, ideally through an index.
  Best when the outer side is small. Cost grows with outer rows times lookup cost.
- **Hash join**: build a hash table on the smaller input, then probe it with each row of the larger
  one. Best for large, unsorted inputs with an equality condition. Needs memory (`work_mem`); spills to
  disk in batches if it does not fit.
- **Merge join**: walk two inputs sorted on the join key in step. Best when both inputs are already
  sorted (indexes) or very large; also supports some non-equality joins.

The choice depends on estimated row counts, which is why misestimates cause bad joins.
</details>

**11. What is a partial index? Give a real use case.**

<details><summary>Answer</summary>

An index with a `WHERE` clause: it contains only matching rows. Use cases: a job queue
(`ON jobs (created_at) WHERE status = 'pending'`), where pending rows are a tiny, hot fraction; soft
deletes (`UNIQUE (email) WHERE deleted_at IS NULL`, which also makes the uniqueness rule apply only to
live rows); and sparse columns. On `perf`, a partial index for pending orders was 128 kB against about
7 MB for an index on all statuses. The query must contain a condition that implies the predicate.
</details>

**12. A query filters on `LOWER(email)`. How do you make it fast?**

<details><summary>Answer</summary>

Either an expression index, `CREATE UNIQUE INDEX ON users (LOWER(email))`, with the query using exactly
`LOWER(email) = LOWER($1)`; or normalise on write (store lower-case, enforce with `CHECK (email =
LOWER(email))`) and use a plain index; or the `citext` type. The unique expression index also enforces
the real rule: one account per email regardless of case. On `perf.customers` the lookup went from a 20
ms sequential scan to 0.05 ms.
</details>

**13. What is the N+1 problem? How do you detect and fix it?**

<details><summary>Answer</summary>

Loading a list with one query, then issuing one query per item (typically through an ORM's lazy
loading). Each query is fast; the total is not: 21,582 queries at 0.2 ms each is over 4 seconds.
Detect: count queries per request (APM tools, ORM logging), or look in `pg_stat_statements` for a cheap
statement with a huge `calls` count. Fix: a single set-based query (join plus aggregate), or eager
loading, which fetches all children in one query with `WHERE parent_id = ANY($1)`.
</details>

**14. What are statistics in PostgreSQL, and what happens when they are stale?**

<details><summary>Answer</summary>

`ANALYZE` samples each table (300 x `default_statistics_target` rows) and stores per-column null
fraction, distinct count, most common values with frequencies, a histogram, and the correlation with
physical order. The planner turns these into row estimates for every node. When the data changes a lot
between analyses (a bulk load, a big delete), estimates are based on the old distribution: plans sized
for 5,000 rows run on 200,000. Autovacuum analyses after about 10% of rows change; run `ANALYZE`
yourself after bulk operations, and lower the threshold for fast-changing tables.
</details>

**15. When would you use a GIN, GiST or BRIN index instead of a B-tree?**

<details><summary>Answer</summary>

- **GIN**: values containing many searchable elements: `JSONB` containment, arrays, full-text search,
  and trigram indexes for `LIKE '%x%'`.
- **GiST**: overlap and distance: range types, geometric data, nearest-neighbour search, and the index
  behind exclusion constraints (no overlapping bookings).
- **BRIN**: very large tables whose physical order follows the column (append-only time series): tiny,
  cheap to maintain, lossy. 24 kB against 21 MB for a B-tree on `perf.orders.order_date`.

B-tree remains the default for equality, ranges and sorting.
</details>

**16. How do you add an index to a large production table without downtime?**

<details><summary>Answer</summary>

`CREATE INDEX CONCURRENTLY`, which allows writes during the build (a plain `CREATE INDEX` blocks
them). It takes longer, scans the table twice, waits for running transactions, and cannot run in a
transaction block, so migration tools must run it outside one. Set `lock_timeout` so it cannot queue
behind a long transaction and block others. If it fails it leaves an `INVALID` index that still costs
writes: detect with `pg_index.indisvalid = false`, drop it, retry. Build during low traffic, and watch
replication lag, since the build generates WAL.
</details>

---

## Level 3 - Senior and staff

**17. Walk through how you would optimise a slow query you have seen in production.**

<details><summary>Answer</summary>

A strong answer is a method, with a concrete example:

1. **Confirm it matters**: its share of total time in `pg_stat_statements`, or the user-facing latency.
2. **Reproduce** with production-like data and parameters (from `auto_explain` or logs), and get
   `EXPLAIN (ANALYZE, BUFFERS)`.
3. **Locate the cost**: the node with the most time and buffers, and the lowest node where estimated
   and actual rows diverge.
4. **Hypothesise and change one thing**: rewrite a non-SARGable predicate, restrict before joining,
   replace `OFFSET`, fix statistics, or add the index the access path needs.
5. **Verify** plan, buffers and latency; check the write cost of any new index and the indexes it makes
   redundant; deploy with `CONCURRENTLY`; monitor.

Example: a "my orders" endpoint at 125 ms for heavy customers, caused by an index on `customer_id`
alone (fetch all 21,581 orders, sort, keep 20); fixed by `(customer_id, order_date DESC)` to 0.2 ms,
replacing the old index rather than adding to it.
</details>

**18. A query is fast in development and slow in production. Why might that be?**

<details><summary>Answer</summary>

Data volume and distribution (dev has 1,000 rows, production has skew: one customer with 20,000
orders); different statistics or a never-analysed table; generic plans for prepared statements;
parameter type mismatches from the driver; cold caches and real I/O (production does not fit in
memory, so random reads cost what the planner assumes); concurrency (locks, CPU contention, connection
pool waits); different configuration (`work_mem`, `random_page_cost`, parallelism); and N+1 patterns
that scale with production data. The answer is to test with production-sized, production-shaped data
and capture production plans with `auto_explain`.
</details>

**19. Design an index-management policy for an organisation with hundreds of services sharing
PostgreSQL databases.**

<details><summary>Answer</summary>

- **Every index has an owner and a reason**: created through reviewed migrations, with a comment naming
  the query it serves.
- **Review gates**: migrations that add indexes to large or write-heavy tables need `CONCURRENTLY`,
  `lock_timeout`, and evidence (the plan before and after).
- **Automated reports**: unused indexes (`idx_scan` across primary and replicas over a full business
  cycle), redundant prefixes, invalid indexes, missing foreign-key indexes, bloat
  (`pgstattuple`), and index size against table size.
- **Workload visibility**: `pg_stat_statements` and `auto_explain` everywhere, with regular top-N
  reviews by total time.
- **A removal process**: confirm with the owner, drop with `DROP INDEX CONCURRENTLY`, keep the
  definition for quick restoration, and watch latency after.
- **Guardrails for write-heavy tables**: a budget for index count or write amplification.
- **Training** on SARGable queries and keyset pagination, because many index requests are really query
  problems.
</details>

**20. When can adding an index make things worse?**

<details><summary>Answer</summary>

- **Write-heavy tables**: every insert and update pays; indexing a frequently updated column disables
  HOT updates and increases bloat.
- **The planner picks it wrongly**: a new index can change plans for other queries; with a misestimate,
  a nested loop over an index can replace a better hash join.
- **Memory pressure**: a large index evicts hot table pages from cache.
- **Building it**: a plain `CREATE INDEX` blocks writes; even `CONCURRENTLY` adds I/O and WAL, and can
  leave an invalid index.
- **Redundancy**: an extra index that duplicates another doubles the cost for no benefit.
- **Lock and replication effects**: large builds produce WAL bursts that replicas must replay.
</details>

**21. Your team uses an ORM. How do you keep database performance under control as the codebase
grows?**

<details><summary>Answer</summary>

Make query behaviour visible and testable: log query counts per request in development and fail tests
when an endpoint exceeds a budget (catches N+1); review generated SQL for hot paths; use eager loading
deliberately; select only needed columns for list views; use keyset pagination helpers; use raw SQL or
query builders for reporting queries; test against production-sized data; track `pg_stat_statements` in
production with alerting on regressions after deploys; and ensure migrations add foreign-key indexes
and use `CONCURRENTLY`. The ORM is fine for CRUD; the team needs to know when to step outside it.
</details>

**22. How do you decide between adding an index, rewriting the query, and changing the schema?**

<details><summary>Answer</summary>

Prefer the cheapest change that removes the root cause:

- **Rewrite first** when the query does unnecessary work: non-SARGable predicates, N+1, `OFFSET`,
  aggregating before limiting, `SELECT *`. No ongoing cost.
- **Fix statistics** when the plan is built on wrong estimates.
- **Add an index** when the access path is legitimately missing for an important query, accounting for
  the write cost and checking whether it replaces an existing index.
- **Change the schema** when the problem is structural: a computed value read far more often than its
  inputs change (store it, Week 05 denormalisation), a huge table where most queries hit recent data
  (partitioning, Week 08), or a reporting workload on an OLTP schema (a star schema or a replica).

Measure each step; stop when the target is met.
</details>

---

## Live round: tune this

You are shown this plan for the customer order history endpoint:

```text
Limit  (actual time=125.7..125.8 rows=20 loops=1)
  Buffers: shared hit=1339 read=6419
  ->  Sort  (actual time=125.7..125.7 rows=20 loops=1)
        Sort Key: order_date DESC
        Sort Method: top-N heapsort  Memory: 27kB
        ->  Bitmap Heap Scan on orders  (rows=21267) (actual time=2.2..121.2 rows=21581 loops=1)
              Recheck Cond: (customer_id = 1)
              ->  Bitmap Index Scan on orders_customer_idx  (rows=21267) (actual rows=21581 loops=1)
                    Index Cond: (customer_id = 1)
```

What is wrong, and what do you do?

<details><summary>Answer</summary>

The estimates are fine (21,267 against 21,581), so this is not a statistics problem. The index on
`customer_id` finds all 21,581 of customer 1's orders, the bitmap heap scan reads about 7,700 pages to
fetch them, and the sort throws away all but 20. The index matches the filter but not the sort.

Fix: `CREATE INDEX CONCURRENTLY ON orders (customer_id, order_date DESC)` (add `INCLUDE (status)` if
the page needs only a few columns), then drop the old `(customer_id)` index, which the new one makes
redundant. The plan becomes `Limit` over an `Index Scan` reading about 20 entries: about 11 buffers and
0.2 ms, the same for every customer. Mention testing with the heaviest customer, keyset pagination for
the next pages, and checking the write cost.
</details>

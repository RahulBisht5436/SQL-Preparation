# Week 06 Conceptual Practice

Answer each question before revealing the answer. Part B questions run against the lab's `perf`
schema: predict the plan, then run the query to check. Run them on a **freshly built** `perf`
(`.\lab.ps1 bigdata`), because indexes from the exercises change the answers. Every index a question
needs is created inside `BEGIN ... ROLLBACK`, so nothing changes permanently. Part C is engineering
judgement, the kind of question senior interviews are made of.

---

## Part A - Concept checks

**A1.** Why does PostgreSQL report **buffers**, and why are they a better measure than time when
comparing two plans?

<details><summary>Answer</summary>

The unit of I/O is the 8 kB page: reading one row costs a whole page. `Buffers` counts the pages each
node touched (`hit` from PostgreSQL's cache, `read` from the operating system). Time depends on the
machine, the load and what happens to be cached; page counts depend only on the data and the plan,
so they are repeatable and comparable across machines and runs.
</details>

**A2.** A B-tree index over 1,000,000 rows. Roughly how many index pages does finding one key touch,
and why?

<details><summary>Answer</summary>

About 3: root, one internal page, one leaf (then one heap page for the row). Each page holds hundreds
of keys, so each level multiplies the reach by hundreds: 3 levels cover millions of keys, 4 or 5 cover
billions. Lookups grow with the logarithm of the table size, which is why a primary-key lookup costs
the same on a thousand rows or a billion.
</details>

**A3.** When is a sequential scan faster than an index scan?

<details><summary>Answer</summary>

When the query needs a large fraction of the rows (roughly more than 5-10%, depending on row width and
caching), and on very small tables. An index scan pays one random heap access per matching row; a
sequential scan reads every page once, in order, with read-ahead. For `status = 'delivered'` (89% of
orders), reading the whole table is far cheaper than 890,000 index-guided heap visits.
</details>

**A4.** What does an index on `(customer_id, order_date)` let you do that two separate indexes on
`customer_id` and `order_date` do not?

<details><summary>Answer</summary>

Find one customer's orders **already sorted by date**, as one contiguous range, so `WHERE customer_id
= ? ORDER BY order_date DESC LIMIT 20` reads 20 entries and stops. With two single-column indexes,
PostgreSQL can combine them (BitmapAnd) for filtering, but a bitmap loses the order, so it must fetch
all of the customer's orders and sort them. A range condition on `order_date` within a customer is
also one index range in the composite index.
</details>

**A5.** What two conditions must hold for an index-only scan to skip the heap?

<details><summary>Answer</summary>

1. Every column the query uses (in `SELECT`, `WHERE`, `ORDER BY` and so on) is in the index, as a key
   or an `INCLUDE` column.
2. The heap page is marked **all-visible** in the visibility map, so the row version's visibility does
   not need checking. `VACUUM` sets the bit; any change to the page clears it. `Heap Fetches` counts
   the pages that were checked anyway.
</details>

**A6.** Define "SARGable", and give three predicates that are not.

<details><summary>Answer</summary>

A predicate is SARGable (Search ARGument-able) when the indexed column stands alone on one side of
the comparison, so the condition maps to a range of the index. Not SARGable: `DATE(order_date) =
'2024-06-15'`, `LOWER(email) = ?` (without an expression index), `price * 1.18 > 100`,
`bigint_col = 123.0` (implicit cast of the column), `name LIKE '%pro%'` (for a B-tree).
</details>

**A7.** Why is `order_date BETWEEN '2024-12-01' AND '2024-12-31'` wrong for a `TIMESTAMP` column,
and what should you write?

<details><summary>Answer</summary>

`'2024-12-31'` becomes `2024-12-31 00:00:00`, so every order after midnight on the 31st is missed
(ShopSphere's order 30, at 23:30). Write a half-open range: `order_date >= '2024-12-01' AND
order_date < '2025-01-01'`. It is correct for every date and time type and SARGable.
</details>

**A8.** Why does `OFFSET 200000` get slower as the offset grows, and what replaces it?

<details><summary>Answer</summary>

There is no way to jump to the 200,001st row: the database produces rows in order and discards the
first 200,000. On `perf.orders` page 1 took 0.2 ms and page 10,001 about 55 ms. **Keyset pagination**
remembers the last row's sort key and seeks to it with `WHERE (order_date, order_id) < (:d, :id)`, so
every page costs the same. The sort needs a unique tie-breaker, and pages are stable under concurrent
inserts.
</details>

**A9.** What is the N+1 query problem, and why does the slow-query log never show it?

<details><summary>Answer</summary>

Code that runs one query for a list, then one query per item in a loop: 1 + N queries. Each query is
fast (well under a millisecond), so none crosses the slow-query threshold; the cost is the number of
round trips. Fix it with a set-based query (a join and aggregation) or eager loading (one extra query
with `WHERE id = ANY(...)`). Detect it by counting queries per request, or in `pg_stat_statements` as a
cheap statement with an enormous `calls` count.
</details>

**A10.** The planner estimates 412 rows for `city = 'London' AND country = 'UK'`; the truth is 4,687.
Why, and how do you fix it?

<details><summary>Answer</summary>

The planner multiplies the selectivities of the two conditions, assuming the columns are independent.
But city determines country, so the second condition removes nothing. Fix: `CREATE STATISTICS ...
(dependencies) ON city, country FROM perf.customers;` then `ANALYZE`. The estimate becomes about
4,800.
</details>

**A11.** What does every additional index cost?

<details><summary>Answer</summary>

Write work on every `INSERT`, on every `UPDATE` of an indexed column (and indexing a frequently updated
column prevents HOT updates), and on `DELETE` through vacuum; disk space and cache memory; vacuum,
backup and restore time; and planning time. Inserting 100,000 orders took about 190 ms of insert work
with one index and about 440 ms with four.
</details>

**A12.** Why does PostgreSQL not create an index on a foreign-key column, and when does the missing
index hurt?

<details><summary>Answer</summary>

Not every foreign key needs one (a small lookup table referenced by a column that is never searched),
and every index costs writes, so PostgreSQL leaves the decision to you. The missing index hurts when
**deleting or re-keying a parent row**, which scans the child table for references (once per parent
row, holding locks), with `ON DELETE CASCADE`, and in joins from parent to child. In practice, index
almost every foreign key.
</details>

---

## Part B - Predict the plan

Run each block in the lab (or `psql`) on a freshly built `perf`. Predict first: which scan type, and
why?

**B1.** The same index, two values.

```sql
BEGIN;
CREATE INDEX tmp_status ON perf.orders (status);
EXPLAIN SELECT * FROM perf.orders WHERE status = 'delivered';
EXPLAIN SELECT * FROM perf.orders WHERE status = 'shipped';
ROLLBACK;
```

<details><summary>Answer</summary>

`delivered`: **Seq Scan**, even though the index exists. 892,629 rows (89%) match; reading the whole
table once is far cheaper than following the index into the heap 892,629 times.

`shipped`: **Index Scan** on `tmp_status`. 2,925 rows (0.3%) match.

The planner knows the difference from the MCV list in `pg_stats`: whether an index is used depends on
the **value**, not only on the column.
</details>

**B2.** An index on `(customer_id, order_date)`, and a query on `order_date` alone.

```sql
BEGIN;
CREATE INDEX tmp_cd ON perf.orders (customer_id, order_date);
EXPLAIN ANALYZE SELECT * FROM perf.orders WHERE order_date >= '2024-12-31 12:00';
ROLLBACK;
```

<details><summary>Answer</summary>

**Parallel Seq Scan**, reading the whole table to return 0 rows (the data ends on 2024-12-29). `order_date` is the
second column, so the matching entries are scattered under every `customer_id`; there is no
contiguous range to read. Column order decides which queries an index serves. An index on
`(order_date)`, or one that *starts* with it, would be used.
</details>

**B3.** A query on the primary key that returns only the key.

```sql
EXPLAIN (ANALYZE, BUFFERS) SELECT order_id FROM perf.orders WHERE order_id < 100;
```

<details><summary>Answer</summary>

**Index Only Scan** using `orders_pkey`, `Heap Fetches: 0`. The query needs only `order_id`, which is
in the index, and the dataset script runs `VACUUM (ANALYZE)` after loading, so every page is marked
all-visible.
</details>

**B4.** An index on `customer_id`, and a cast.

```sql
BEGIN;
CREATE INDEX tmp_c ON perf.orders (customer_id);
EXPLAIN SELECT COUNT(*) FROM perf.orders WHERE customer_id::text = '4242';
ROLLBACK;
```

<details><summary>Answer</summary>

**Parallel Seq Scan**: the cast is applied to the **column**, so the index on `customer_id` cannot be
used. The fix is `WHERE customer_id = 4242`. Implicit versions of this happen when an application
binds a parameter with the wrong type.
</details>

**B5.** A deep page through the primary key.

```sql
EXPLAIN (ANALYZE) SELECT * FROM perf.orders ORDER BY order_id LIMIT 5 OFFSET 500000;
```

<details><summary>Answer</summary>

`Limit` over an **Index Scan** using `orders_pkey`, with `actual rows=500005` on the index scan. The
index provides the order, but the database still walks and fetches 500,005 rows to return 5. The plan
looks "indexed", and it is still a half-table read. Keyset: `WHERE order_id > :last ORDER BY order_id
LIMIT 5`.
</details>

**B6.** A prefix search on email, which has a unique B-tree index.

```sql
EXPLAIN SELECT customer_id FROM perf.customers WHERE email LIKE 'user4242%';
BEGIN;
CREATE INDEX tmp_ep ON perf.customers (email text_pattern_ops);
EXPLAIN SELECT customer_id FROM perf.customers WHERE email LIKE 'user4242%';
ROLLBACK;
```

<details><summary>Answer</summary>

First: **Seq Scan**, despite the unique index on `email`. The database uses the `en_US.utf8`
collation, whose sort order is not plain byte order, so `LIKE` cannot be turned into a range on that
index.

Second: **Index Scan** on `tmp_ep`, with `Index Cond: email ~>=~ 'user4242' AND email ~<~ 'user4243'`.
The `text_pattern_ops` operator class compares character by character, so a prefix becomes a range.
(With the `C` collation, a plain index would work.)
</details>

**B7.** A partial index, two queries.

```sql
BEGIN;
CREATE INDEX tmp_p ON perf.orders (order_date) WHERE status = 'pending';
EXPLAIN SELECT * FROM perf.orders WHERE status IN ('pending', 'shipped') ORDER BY order_date LIMIT 10;
EXPLAIN SELECT * FROM perf.orders WHERE status = 'pending' AND channel = 'web' ORDER BY order_date LIMIT 10;
ROLLBACK;
```

<details><summary>Answer</summary>

First: **not used** (a parallel sequential scan and a sort). The index contains only pending orders,
and the query also wants shipped ones, so the query's condition does not imply the index's predicate.

Second: **Index Scan** on `tmp_p`, with `channel = 'web'` as a `Filter`. `status = 'pending' AND ...`
implies the predicate, and the index provides the date order, so `LIMIT 10` stops early.
</details>

**B8.** An index-only scan right after an update.

```sql
BEGIN;
UPDATE perf.orders SET channel = channel WHERE order_id <= 50000;
EXPLAIN (ANALYZE) SELECT order_id FROM perf.orders WHERE order_id <= 50000;
ROLLBACK;
VACUUM perf.orders;     -- clean up the dead row versions the rolled-back update left
```

<details><summary>Answer</summary>

Still an **Index Only Scan**, but with `Heap Fetches: 100000`. The update created a new version of
50,000 rows, which cleared the all-visible bit on every page it touched. The index now holds entries
for both the old and the new versions, and each one must be checked in the heap. An "index-only" scan
on a busy table can visit the heap as much as a plain index scan; that is why autovacuum frequency
matters for covering indexes.
</details>

**B9.** Another correlated pair. Predict the estimate, then count.

```sql
EXPLAIN SELECT * FROM perf.customers WHERE city = 'Singapore' AND country = 'Singapore';
SELECT COUNT(*) FROM perf.customers WHERE city = 'Singapore' AND country = 'Singapore';
```

<details><summary>Answer</summary>

Estimated about **188** rows; actual **4,374**: a 23x underestimate. Each condition alone keeps 4.4% of
customers, and the planner multiplies them (0.044 x 0.044 x 100,000), not knowing that one implies the
other. Extended statistics on `(city, country)` (Exercise 6) fix this pair and London's.
</details>

---

## Part C - Engineering judgement

**C1.** A developer proposes "an index on every column, so every query is fast". Respond.

<details><summary>Answer</summary>

Single-column indexes on everything rarely serve the real queries: most important queries filter on
one column and sort or range on another, which needs a composite index in the right order, and
low-selectivity columns (`status`, booleans) are not used for common values anyway. Meanwhile every
index slows every insert and many updates, disables HOT updates on indexed columns, takes space and
cache, and lengthens vacuum and backups. Design indexes from the workload: list the important queries
(from `pg_stat_statements`), design the fewest indexes that serve them, measure, and review usage
periodically.
</details>

**C2.** A query is fast in `psql` and slow from the application. List likely causes.

<details><summary>Answer</summary>

- **Different parameter types**: the driver binds a `numeric` or `text` parameter for an integer
  column, so the column is cast and the index is unusable.
- **Generic plans**: the application uses prepared statements; after 5 executions PostgreSQL may switch
  to a generic plan made without knowing the value, which is bad for skewed values.
- **Different settings** for the application's role or connection (`work_mem`, `search_path`,
  `statement_timeout`).
- **N+1**: the "query" is actually thousands of queries.
- **Cache state, locks or connection-pool waits** that `psql` does not see.

Use `auto_explain` (with `log_analyze`) to capture the plan the application actually got, and check
`pg_stat_statements` for its real call counts and times.
</details>

**C3.** The product team wants "page X of Y" with page-number links on a list of 50 million orders.

<details><summary>Answer</summary>

Push back on exact page numbers. Deep `OFFSET` pages read every earlier row, and an exact count of 50
million filtered rows is a full scan per request. Offer next/previous with keyset pagination (constant
cost, stable under inserts), filters (date range, status) to narrow results, and an approximate count
("about 50 million", from `reltuples` or an `EXPLAIN` estimate) if a total is needed. If page numbers
are a hard requirement, cap the depth (for example, 100 pages) and ask users to filter beyond it.
</details>

**C4.** A dashboard query got 50x slower overnight; nobody changed the code. How do you investigate?

<details><summary>Answer</summary>

Something changed in the data or the statistics, so compare plans. Get `EXPLAIN (ANALYZE, BUFFERS)`
now (and the old plan from `auto_explain` logs if available). Find the node where estimated and actual
rows diverge. Check `pg_stat_user_tables` for `last_autoanalyze` and `n_mod_since_analyze` (a bulk load
or a big delete overnight?), and for a jump in dead tuples (bloat, autovacuum blocked by a long
transaction). Check whether an index was dropped or became invalid, and whether a parameter crossed
into a different value range. Usually: `ANALYZE` the table, then fix the root cause (autovacuum
settings for that table, extended statistics, or a plan-stable index).
</details>

**C5.** An index shows `idx_scan = 0` in `pg_stat_user_indexes`. Is it safe to drop?

<details><summary>Answer</summary>

Not on that alone. Check: when the statistics were last reset; whether replicas use it (counters are
per server); whether it backs a constraint (primary key, unique, exclusion), which it does if it
enforces a rule; whether a periodic job (month-end, year-end) uses it; and whether it is the only
index serving a foreign key's deletes. If it is still unused after a full business cycle, drop it with
`DROP INDEX CONCURRENTLY`, keeping the definition in the migration so it can be re-created.
</details>

**C6.** A 2-billion-row event table, append-only, queried by time range. B-tree on `created_at`, or
BRIN?

<details><summary>Answer</summary>

Probably BRIN, possibly both, after measuring. The table is naturally ordered by time (correlation near
1), so a BRIN index is kilobytes to megabytes against tens of gigabytes for a B-tree, and nearly free to
maintain on insert. It is lossy, so short ranges read whole block ranges and recheck rows: fine for
analytical queries over hours or days, not for "the event with this exact timestamp". If point lookups
or tiny ranges are frequent, keep a B-tree too, or partition by time (Week 08) so each partition is
small and old partitions can be dropped instead of deleted. Rows that arrive out of order, or updates
that move rows, weaken BRIN.
</details>

# Week 06 Cheatsheet - Indexing and Query Optimisation

## EXPLAIN

```sql
EXPLAIN SELECT ...;                                  -- estimates only, does not run
EXPLAIN (ANALYZE, BUFFERS) SELECT ...;               -- runs it: actual rows, time, pages
EXPLAIN (ANALYZE, BUFFERS, SETTINGS, FORMAT JSON) .. -- for visualisers
BEGIN; EXPLAIN (ANALYZE, BUFFERS) DELETE ...; ROLLBACK;   -- writes: always roll back
```

| Look at | Red flag |
| --- | --- |
| Estimated `rows` against actual `rows` (x `loops`) | 10x or more apart, on a node feeding a join or sort |
| `Rows Removed by Filter` | Large compared with the rows returned: an index or a better one is missing |
| `Buffers: shared read=` | Many pages from disk; compare `hit` on a second run |
| `Sort Method: external merge  Disk:` | Sort spilled; reduce rows first, or raise `work_mem` for that query |
| `HashAggregate ... Batches: 5  Disk Usage:` | Aggregation spilled to disk |
| `Heap Fetches:` in an Index Only Scan | High: the visibility map is not set (needs `VACUUM`) |
| `Nested Loop` with a large `loops=` | Fine if estimated; dangerous if the estimate was small |
| `Recheck Cond` + `Heap Blocks: lossy=` | Bitmap exceeded `work_mem`, or a BRIN index |

## Plan nodes in one line each

| Node | Meaning |
| --- | --- |
| `Seq Scan` | Read every page |
| `Index Scan` | Index, then heap per match; rows in index order |
| `Index Only Scan` | Index only (plus heap for pages not all-visible) |
| `Bitmap Index Scan` / `Bitmap Heap Scan` | Collect matching pages, read them once in physical order |
| `BitmapAnd` / `BitmapOr` | Combine several indexes |
| `Nested Loop` | For each outer row, probe the inner side |
| `Hash Join` / `Hash` | Hash the smaller side, stream the larger |
| `Merge Join` | Walk two sorted inputs together |
| `Memoize` | Cache inner-side results of a nested loop |
| `Sort` / `Incremental Sort` | Sort everything / sort within presorted groups |
| `HashAggregate` / `GroupAggregate` | Group with a hash table / over sorted input |
| `Limit` | Stop after N rows |
| `Gather` / `Gather Merge` | Collect parallel workers' rows |
| `Partial ...` / `Finalize ...` | Parallel aggregation in two steps |

## Index recipes

```sql
CREATE INDEX ON orders (customer_id);                               -- foreign key: always
CREATE INDEX ON orders (customer_id, order_date DESC);              -- equality, then sort/range
CREATE INDEX ON orders (customer_id, order_date DESC) INCLUDE (status);  -- covering: index-only scan
CREATE INDEX ON orders (order_date) WHERE status = 'pending';       -- partial: only the rows queried
CREATE UNIQUE INDEX ON customers (LOWER(email));                    -- expression: query must match it
CREATE INDEX ON products (name text_pattern_ops);                   -- LIKE 'prefix%' in a non-C collation
CREATE INDEX ON orders USING brin (order_date);                     -- huge, append-only, ordered table
CREATE EXTENSION IF NOT EXISTS pg_trgm SCHEMA extensions;
CREATE INDEX ON customers USING gin (email extensions.gin_trgm_ops);    -- LIKE '%x%', ILIKE, regex
CREATE INDEX ON product_variants USING gin (attributes);            -- JSONB @>, ?, ?&

CREATE INDEX CONCURRENTLY ...;        -- production: no write lock; not in a transaction
REINDEX INDEX CONCURRENTLY idx;       -- rebuild a bloated index
DROP INDEX CONCURRENTLY idx;
SELECT indexrelid::regclass FROM pg_index WHERE NOT indisvalid;   -- failed concurrent builds
```

## Multicolumn index on (a, b, c): what it serves

| Predicate | Served? |
| --- | --- |
| `a = ?` | Yes |
| `a = ? AND b = ?` | Yes |
| `a = ? AND b > ?` | Yes |
| `a = ? ORDER BY b LIMIT n` | Yes, no sort |
| `a = ? AND c = ?` | `a` via the index, `c` checked on the matching entries |
| `a > ? AND b = ?` | Range on `a`; `b` checked within it (put `b` first instead) |
| `b = ?` | No (no leading column) |

## SARGable rewrites

| Instead of | Write |
| --- | --- |
| `DATE(ts) = '2024-06-15'` / `ts::date = ...` | `ts >= '2024-06-15' AND ts < '2024-06-16'` |
| `EXTRACT(YEAR FROM ts) = 2024` | `ts >= '2024-01-01' AND ts < '2025-01-01'` |
| `ts BETWEEN '2024-12-01' AND '2024-12-31'` | `ts >= '2024-12-01' AND ts < '2025-01-01'` |
| `bigint_col = 123.0` | `bigint_col = 123` (same type) |
| `LOWER(email) = ?` (no expression index) | Add `INDEX ON (LOWER(email))`, or store emails lower-cased |
| `price * 1.18 > 100` | `price > 100 / 1.18` |
| `name LIKE '%pro%'` | Trigram GIN index, or full-text search |
| `a = 1 OR b = 2` (one side unindexed) | Index both columns (BitmapOr) |
| `COUNT(*)` with a `LEFT JOIN` | `COUNT(child.id)` |

## Pagination

```sql
-- page 1
SELECT ... ORDER BY order_date DESC, order_id DESC LIMIT 20;
-- next page, after the last row (:d, :id)
SELECT ... WHERE (order_date, order_id) < (:d, :id) ORDER BY order_date DESC, order_id DESC LIMIT 20;
-- previous page, before the first row (:d, :id)
SELECT * FROM (SELECT ... WHERE (order_date, order_id) > (:d, :id)
               ORDER BY order_date, order_id LIMIT 20) p
ORDER BY order_date DESC, order_id DESC;
-- index
CREATE INDEX ON orders (order_date DESC, order_id DESC);
```

## Statistics

```sql
ANALYZE orders;                                           -- after every bulk load
SELECT attname, null_frac, n_distinct, most_common_vals, correlation
FROM   pg_stats WHERE schemaname = 'perf' AND tablename = 'orders';
CREATE STATISTICS s (dependencies, ndistinct, mcv) ON city, country FROM customers;  ANALYZE customers;
SELECT * FROM pg_stats_ext WHERE statistics_name = 's';
ALTER TABLE orders ALTER COLUMN customer_id SET STATISTICS 1000;  ANALYZE orders (customer_id);
ALTER TABLE orders SET (autovacuum_analyze_scale_factor = 0.02); -- analyse after 2% changes
SELECT relname, last_analyze, last_autoanalyze, n_mod_since_analyze FROM pg_stat_user_tables;
```

## Diagnostic queries

```sql
-- index sizes and usage
SELECT relname, indexrelname, idx_scan, pg_size_pretty(pg_relation_size(indexrelid))
FROM   pg_stat_user_indexes ORDER BY idx_scan, pg_relation_size(indexrelid) DESC;

-- foreign keys without a leading index (single-column keys)
SELECT conrelid::regclass, a.attname
FROM   pg_constraint c JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
WHERE  contype = 'f'
  AND  NOT EXISTS (SELECT 1 FROM pg_index i WHERE i.indrelid = c.conrelid AND i.indkey[0] = c.conkey[1]);

-- table against index size
SELECT relname, pg_size_pretty(pg_relation_size(oid)) AS table, pg_size_pretty(pg_indexes_size(oid)) AS indexes
FROM   pg_class WHERE relkind = 'r' AND relnamespace = 'perf'::regnamespace;

-- the most expensive statements (needs pg_stat_statements; the lab installs it in schema `extensions`)
SELECT calls, round(total_exec_time) AS total_ms, round(mean_exec_time::numeric, 2) AS mean_ms, left(query, 60)
FROM   extensions.pg_stat_statements ORDER BY total_exec_time DESC LIMIT 10;
```

## Planner cost settings (defaults)

| Setting | Default | Note |
| --- | --- | --- |
| `seq_page_cost` | 1.0 | The unit |
| `random_page_cost` | 4.0 | 1.1-2 on SSD with a cached working set |
| `effective_cache_size` | 4 GB | Set to about 50-75% of RAM |
| `work_mem` | 4 MB | Per sort or hash node, per worker: raise per query, not globally |
| `default_statistics_target` | 100 | Sample = 300 x target rows |
| `max_parallel_workers_per_gather` | 2 | |

## Dialect differences

| | PostgreSQL | MySQL 8 | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| Actual plan | `EXPLAIN (ANALYZE, BUFFERS)` | `EXPLAIN ANALYZE` | Actual execution plan | `DBMS_XPLAN.DISPLAY_CURSOR` |
| Table storage | Heap | Clustered by primary key | Clustered index or heap | Heap (IOT optional) |
| FK index created automatically | No | Yes | No | No |
| Covering columns | `INCLUDE` | In the key | `INCLUDE` | In the key |
| Partial index | `WHERE` | No | Filtered index | Function-based trick |
| Online index build | `CONCURRENTLY` | `ALGORITHM=INPLACE, LOCK=NONE` | `ONLINE = ON` | `ONLINE` |
| Workload stats | `pg_stat_statements` | `performance_schema` | Query Store | AWR |

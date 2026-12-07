# Exercise 7 - Explanation

Most slow pages in real applications are not one slow query. They are many fast queries, issued one
after another by application code. Finding them requires measuring the whole workload, not running
`EXPLAIN` on the query you suspect.

## 7.1 and 7.2: the N+1 problem

The order-history page as an ORM often writes it:

```text
SELECT * FROM orders WHERE customer_id = 1;          -- 1 query
SELECT * FROM order_items WHERE order_id = 25;       -- + 1 query per order
SELECT * FROM order_items WHERE order_id = 14;
...
```

For customer 1 on `perf` that is 21,582 queries. Each one is fast (about 0.05 ms in the database), but
each also pays a network round trip, parsing, and the driver's and ORM's overhead: at 0.2 ms each,
about 4 seconds per page view. No single query is slow, so no slow-query log ever shows it.

**The fix is one query**: join and aggregate in SQL (7.1), or, if the ORM must load objects, fetch
the children of all parents at once (`WHERE order_id = ANY($1)` or the ORM's "eager loading" /
`include`), which is 2 queries instead of N+1.

Details that the checker tests:

- **7.1 `LEFT JOIN`**: an order with no lines yet must still appear, with `0` and `0.00`. `COALESCE`
  turns the `NULL` from `SUM` over no rows into 0.
- **7.2 `COUNT(o.order_id)`, not `COUNT(*)`**: with a `LEFT JOIN`, a customer with no orders produces one
  row of `NULL`s, which `COUNT(*)` counts as 1. `COUNT(column)` skips `NULL`s.
- **Revenue** uses the course definition, `quantity * unit_price * (1 - discount)`, rounded once at the
  end, not per line.
- `GROUP BY c.customer_id` is enough to select `first_name` and `last_name`, because they depend
  functionally on the primary key (Week 05).

## 7.3: paginate first, then join

Customer 1's full history is 21,581 orders and about 43,000 lines. The page shows 20 orders.

| Approach | Plan | Buffers | Time |
| --- | --- | --- | --- |
| Join and aggregate everything, then `LIMIT 20` | Parallel Hash Join over all of `order_items`, HashAggregate spilling to disk | ~22,500 | ~145 ms |
| Pick 20 orders in a CTE, then join their lines | Index Scan of 20 entries, 20 primary-key probes into `order_items` | ~100 | ~1.8 ms |

`LIMIT` applies after `GROUP BY`, so the first query must aggregate every order before it can pick 20.
Restricting the driving rows **first** is the single most effective rewrite for list pages.

The plan for the fast version shows an `Incremental Sort` for the `order_id` tie-breaker, because the
index is `(customer_id, order_date DESC)` without `order_id`. It sorts a handful of rows, so it is
harmless here. An index on `(customer_id, order_date DESC, order_id DESC)` would remove it.

## 7.4: index review

**Redundant indexes**: an index whose key columns are a leading prefix of another index's key columns
on the same table. Anything `(customer_id)` can do, `(customer_id, order_date DESC)` can do too, and the
narrow index still costs 9 MB and maintenance on every insert. The query compares `pg_index.indkey`
prefixes and excludes cases that look redundant but are not:

- **Unique indexes**: `UNIQUE (customer_id)` enforces a rule that the wider index does not.
- **Partial indexes** (`indpred`) and **expression indexes** (`indexprs`): different contents.
- Also check by hand: the index method (a BRIN and a B-tree on the same column are not duplicates) and
  the operator class (`text_pattern_ops`).

**Unused indexes**: `pg_stat_user_indexes.idx_scan = 0`. Before dropping one:

- The counters are **per server**. A replica that serves reports has its own counts; check every node.
- They count since the **last reset** (`pg_stat_database.stats_reset`, or the server's creation). A
  monthly or year-end report may not have run yet.
- Indexes behind **primary-key and unique constraints** enforce rules; `customers_email_key` has 0
  scans and must stay.
- Drop with `DROP INDEX CONCURRENTLY`, and keep the `CREATE INDEX` statement in the migration so it can
  be restored.

## 7.5: index size and bloat

On `perf.orders`, after this week's exercises, the indexes total more than the table (about 120 MB
against 65 MB). That is not wrong in itself, but every one of those megabytes is written on insert,
vacuumed, cached and backed up.

**Bloat**: `ROLLBACK` makes rolled-back rows invisible, but their index entries stay on disk until
vacuum removes them, and vacuum makes the space reusable without shrinking the index. After the
rolled-back inserts of Exercises 3 and 6, `orders_pending_date_idx` grew from 128 kB to about 12 MB.
Updates and deletes cause the same effect in normal operation. `REINDEX INDEX CONCURRENTLY` rebuilds an
index without blocking writes; it cannot run inside a transaction block. Measure bloat with the
`pgstattuple` extension (`pgstatindex()`) before rebuilding on a schedule.

## Finding the queries in production: pg_stat_statements

`pg_stat_statements` must be loaded at server start (`shared_preload_libraries`) and installed by a
superuser. The lab does both for you and installs it in the `extensions` schema, so you can run the
query below as `extensions.pg_stat_statements` (the learner sees the text of its own statements only).
On your own server:

```sql
-- postgresql.conf: shared_preload_libraries = 'pg_stat_statements', then restart
CREATE EXTENSION pg_stat_statements;

SELECT queryid,
       calls,
       round(total_exec_time::numeric, 1)                         AS total_ms,
       round(mean_exec_time::numeric, 3)                          AS mean_ms,
       rows,
       round(100 * total_exec_time / sum(total_exec_time) OVER (), 1) AS pct_of_total,
       shared_blks_hit + shared_blks_read                         AS buffers,
       left(query, 80)                                            AS query
FROM   extensions.pg_stat_statements   -- plain pg_stat_statements on a default install
ORDER  BY total_exec_time DESC
LIMIT  10;
```

It groups statements by their normalised text (constants become `$1`), so the 21,581 order-line
queries appear as **one row** with a huge `calls` and a tiny `mean_ms`. Sorting by `total_exec_time`
puts it at the top, above the occasional 150 ms report. That is the answer to the "Think about": the
query to fix first is the one with the largest **total** time, not the slowest single execution.

A typical snapshot before the fix (illustrative):

| calls | total_ms | mean_ms | query |
| --- | --- | --- | --- |
| 2,158,200 | 107,910 | 0.05 | `SELECT * FROM order_items WHERE order_id = $1` |
| 100 | 14,500 | 145 | `SELECT o.order_id, ... GROUP BY o.order_id ORDER BY ... LIMIT $1` |
| 100 | 180 | 1.8 | `WITH page AS (SELECT ... LIMIT $1) SELECT ...` |

Combine it with `auto_explain` (logs the plans of statements slower than a threshold) and
`log_min_duration_statement` to see the plans of the outliers. `pg_stat_statements_reset()` starts a
fresh measurement window after a deploy.

Security note: `pg_stat_statements` shows query text, and constants are normalised only where the
parser sees them. Grant `pg_read_all_stats` deliberately; do not expose the view to application roles.

## The tuning loop

1. **Measure the workload** (`pg_stat_statements`) and pick the query with the largest total time.
2. **Read its plan** with `EXPLAIN (ANALYZE, BUFFERS)` on production-like data; find the node where the
   time goes and where estimates diverge.
3. **Fix the cause**: the query shape (N+1, non-SARGable predicate, OFFSET, paginate-first), the
   statistics, or an index, in roughly that order of preference.
4. **Verify** the plan and the total time again, and check the write cost of any new index.
5. **Clean up**: redundant and unused indexes, bloat.

## Common mistakes

- Tuning the slowest query instead of the most expensive in total.
- Fixing an N+1 with an index (each query gets a little faster; there are still 21,582 of them).
- `COUNT(*)` with a `LEFT JOIN`.
- Dropping an index because `idx_scan = 0` on the primary only.
- Rebuilding indexes on a schedule without measuring bloat.

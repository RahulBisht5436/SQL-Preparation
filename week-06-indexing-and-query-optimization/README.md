# Week 06 - Indexing and Query Optimisation

> From "the query is slow, add an index?" to "I can read an execution plan, find the real bottleneck, and
> fix it with the right index or rewrite, without slowing down everything else."

> **Status: outline.** The full concepts file, exercises and solutions will follow the format of
> Weeks 01 and 02. This week adds a data generator that scales ShopSphere to millions of rows, because
> performance problems are invisible on 200 rows.

## Learning outcomes

1. Explain how a B-tree index works, and why it makes lookups logarithmic instead of linear.
2. Read `EXPLAIN` and `EXPLAIN (ANALYZE, BUFFERS)` output: node types, estimated vs actual rows, loops,
   buffers and timing.
3. Design composite indexes with the right **column order** (equality first, then range, then sort).
4. Use covering indexes, index-only scans, partial indexes and expression indexes.
5. Recognise **non-SARGable** predicates and rewrite them.
6. Diagnose bad plans caused by stale or missing statistics and correlated columns.
7. Fix the classic application-level problems: N+1 queries, deep `OFFSET` pagination, `SELECT *`.
8. Weigh the write, storage and maintenance cost of every index.

## Topic outline

### Level 1 - Foundations
- The phone-book analogy, then the B-tree: root, branch and leaf pages, ordered keys
- Sequential scan vs index scan vs bitmap scan
- Why a small table ignores your index (and why that is correct)
- Primary keys, unique constraints and foreign keys: which create indexes automatically
- `EXPLAIN` basics: reading the tree from the inside out

### Level 2 - Intermediate
- `EXPLAIN (ANALYZE, BUFFERS)`: estimated vs actual rows, loops, shared hits vs reads
- Selectivity and cardinality: when an index helps and when a full scan is cheaper
- Composite indexes and the leftmost-prefix rule
- Covering indexes (`INCLUDE`) and index-only scans; the visibility map
- SARGability: functions on columns, implicit casts, leading-wildcard `LIKE`, `OR` across columns
- Partial indexes (`WHERE status = 'pending'`) and expression indexes (`LOWER(email)`)
- Keyset pagination vs `OFFSET`
- The N+1 query problem in ORMs, and how to spot it in logs

### Level 3 - Advanced and senior
- Index types: B-tree, Hash, GIN (JSONB, arrays, full-text), GiST (ranges, geometry), BRIN (huge
  append-only tables), trigram indexes for `LIKE '%x%'`
- Statistics: `ANALYZE`, `default_statistics_target`, extended statistics for correlated columns
- Join-order and join-algorithm problems caused by misestimates; reading row-estimate mismatches
- `pg_stat_statements`: finding the queries that cost the most in total, not just the slowest one
- Index bloat, unused and duplicate indexes, and the write amplification of each index
- `CREATE INDEX CONCURRENTLY` in production
- Clustered vs heap-organised tables (SQL Server and MySQL InnoDB vs PostgreSQL)
- Query rewriting: `EXISTS` vs `IN` vs join, removing unnecessary `DISTINCT` and `ORDER BY`,
  pre-aggregation
- A performance-investigation method: measure, hypothesise, change one thing, measure again

## Planned exercises

| # | Exercise | Focus |
| --- | --- | --- |
| 1 | Generate a large dataset | Scale ShopSphere to millions of orders with `generate_series` |
| 2 | Read plans | Explain five plans node by node; predict them before running |
| 3 | Composite index design | Find the best index for a set of queries; prove it with buffers and timing |
| 4 | Fix non-SARGable queries | Date functions, `LOWER()`, implicit casts, `OR` conditions |
| 5 | Pagination at depth | `OFFSET` vs keyset at page 1, 100 and 10,000 |
| 6 | The misestimate | Correlated columns produce a bad plan; fix it with extended statistics |
| 7 | Mini-capstone | Given `pg_stat_statements` output from a "production" workload, find and fix the top three problems |

## Planned interview questions

- How does a B-tree index work?
- Clustered vs non-clustered index
- Why isn't my index being used?
- Composite index column order
- What is a covering index?
- Senior: walk through optimising a slow query you have seen; estimated vs actual rows
- Staff: an index-management policy for a large organisation; the cost of indexes on write-heavy tables

## Starter resources

| Resource | Type | Link |
| --- | --- | --- |
| SQL Index - Socratica | Video | https://www.youtube.com/watch?v=fsG1XaZEa78 |
| Things every developer absolutely, positively needs to know about database indexing - Kai Sassnowski (Laracon EU) | Talk | https://www.youtube.com/watch?v=HubezKbFL7E |
| Clustered vs. Nonclustered Index Structures in SQL Server - Voluntary DBA | Video | https://www.youtube.com/watch?v=ITcOiLSfVJQ |
| A Deep Dive in How Slow SELECT * is - Hussein Nasser | Video | https://www.youtube.com/watch?v=wybjsKtA9hI |
| Use The Index, Luke (free online book) - Markus Winand | Book | https://use-the-index-luke.com/ |
| PostgreSQL docs: indexes | Docs | https://www.postgresql.org/docs/current/indexes.html |
| PostgreSQL docs: using `EXPLAIN` | Docs | https://www.postgresql.org/docs/current/using-explain.html |
| PostgreSQL docs: `pg_stat_statements` | Docs | https://www.postgresql.org/docs/current/pgstatstatements.html |
| explain.depesz.com (plan visualiser) | Tool | https://explain.depesz.com/ |

---

Previous: [Week 05](../week-05-database-design-and-normalization/README.md) | Up: [Course index](../index/README.md) |
Next: [Week 07 - Transactions and Concurrency](../week-07-transactions-and-concurrency/README.md)

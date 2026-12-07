# Week 06 - Indexing and Query Optimisation

> From "the query is slow, add an index?" to "I can read an execution plan, find the real bottleneck,
> and fix it with the right index or rewrite, without slowing down everything else."

## Who this week is for

Anyone who has finished Week 05. Performance problems are invisible on ShopSphere's 20 customers, so
this week adds a deterministic **million-row** dataset (`perf`) and measures everything on it. If you
already tune queries at work, skim Parts 1 and 2 of `01-concepts.md`, read Parts 5 and 6 carefully
(statistics and operations), and start with Exercises 3, 6 and 7.

## Learning outcomes

By the end of this week you should be able to:

1. Explain how PostgreSQL stores rows in pages, how a B-tree index finds them, and why a sequential scan
   is sometimes the right choice.
2. Read `EXPLAIN (ANALYZE, BUFFERS)`: scan, join, sort and aggregate nodes, estimated against actual
   rows, loops, buffers and parallel workers.
3. Design multicolumn indexes with the right column order (equality, then range or sort), and use
   covering, partial, expression, BRIN and trigram indexes where each fits.
4. Recognise **non-SARGable** predicates (functions on columns, implicit casts, leading wildcards,
   `OR` across unindexed columns) and rewrite them.
5. Replace `OFFSET` pagination with keyset pagination, and N+1 query patterns with set-based queries.
6. Diagnose plans built on wrong estimates: correlated columns, skew, stale statistics, and fix them
   with `ANALYZE`, extended statistics and statistics targets.
7. Weigh the write, storage and maintenance cost of every index; find unused, redundant and bloated
   indexes.
8. Run a tuning loop on a real system: `pg_stat_statements`, plan reading, one change at a time, and
   verification.

## Time budget

Roughly 10 to 12 hours in total. A suggested split:

- Reading `01-concepts.md`: 3 hours (Parts 1 and 2, then Parts 3 and 4, then Parts 5 and 6)
- Videos from `02-resources.md`: 60 to 90 minutes
- Exercises 1 to 7: 5 hours
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- Weeks 01 to 05 completed. Exercise 7 reuses joins and aggregation (Weeks 02 and 03), and
  Week 05's foreign keys and safe-migration rules (`CREATE INDEX CONCURRENTLY`, `lock_timeout`).
- The SQL Lab running, plus the large dataset, built once in about 10 seconds:

  ```powershell
  .\lab.ps1 bigdata      # Windows
  ./lab.sh bigdata       # macOS / Linux
  ```

  It creates the `perf` schema (100,000 customers, 1,000 products, 1,000,000 orders, 2,000,000 order
  lines, about 280 MB), owned by the learner. **Reset database** does not touch it; run `bigdata` again
  to rebuild it from scratch. See [../datasets/README.md](../datasets/README.md).

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | Storage and B-trees, reading plans, index design, SARGable queries, statistics, and operating indexes in production. |
| [02-resources.md](02-resources.md) | Verified video lectures, documentation, articles, books and tools. |
| [03-cheatsheet.md](03-cheatsheet.md) | Plan nodes, index recipes, rewrites, diagnostic queries and dialect differences. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Concept checks, plan-prediction puzzles and judgement questions with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels, including a live tuning round. |
| [exercises/](exercises/) | Seven exercises, from an index audit to tuning two slow pages end to end. |
| [solutions/](solutions/) | Runnable solutions with measured plans, and explanations. |

## Suggested order

1. Read Part 1 of `01-concepts.md` (sections 1 to 5), then do Exercise 1.
2. Read Part 2 (reading plans), then do Exercise 2.
3. Read Part 3 (designing indexes), then do Exercise 3.
4. Read Part 4 (queries the planner can help), then do Exercises 4 and 5.
5. Read Part 5 (statistics), then do Exercise 6.
6. Read Part 6 (operations), then do Exercise 7.
7. Compare against `solutions/`, then self-test with `04-conceptual-practice.md` and
   `interview-questions.md`.

## How this week is graded

A slow query and a fast query return the same rows, so result checking cannot grade performance. This
week mixes two kinds of task:

- **Auto-checked queries** (13 tasks) on ShopSphere: catalog queries that audit the existing indexes,
  SARGable rewrites (including a classic `BETWEEN` bug), keyset pagination, and the set-based versions
  of two N+1 pages. Check them in the lab as usual.
- **Measured tasks** on `perf`: you run `EXPLAIN (ANALYZE, BUFFERS)` before and after each change and
  compare plan shapes, row estimates and buffers with the solutions. Several exercises list acceptance
  criteria, such as "under 20 buffers for both customers".

## Completion checklist

Tick these off honestly before moving to Week 07.

- [ ] I can explain why a lookup in a B-tree over a million rows touches only a handful of pages.
- [ ] I can read a plan bottom-up and point to the node where estimated and actual rows diverge.
- [ ] I know which plan nodes mean "read everything" and which mean "read only what is needed".
- [ ] I can order the columns of a multicolumn index for a query with equality, range and sort.
- [ ] I have produced an index-only scan with `Heap Fetches: 0`, and I know what `VACUUM` has to do with it.
- [ ] I can name four non-SARGable patterns and rewrite each one.
- [ ] I write date filters as half-open ranges, never `BETWEEN` on timestamps.
- [ ] I can implement keyset pagination with a tie-breaker, in both directions.
- [ ] I can fix a misestimate caused by correlated columns, and explain why `ANALYZE` matters after a bulk load.
- [ ] I can find redundant and unused indexes, and I know why `idx_scan = 0` is not enough to drop one.
- [ ] I can explain why the query to fix first is the one with the largest total time.
- [ ] I can answer every Level 1 question in `interview-questions.md` out loud, without notes.

## Common traps this week

- Testing an index on 30 rows, or only with a typical value instead of the most skewed one.
- Comparing milliseconds from a cold first run with a warm second run.
- Indexing every column separately instead of designing for the queries.
- Range column before the equality column in a multicolumn index.
- Functions on indexed columns: `DATE(order_date)`, `LOWER(email)` without an expression index.
- `BETWEEN '2024-12-01' AND '2024-12-31'` on a timestamp.
- `OFFSET` for deep pages or batch jobs.
- Fixing an N+1 pattern with an index.
- `EXPLAIN ANALYZE` on a `DELETE` outside a transaction.
- Plain `CREATE INDEX` on a busy production table.

---

Previous: [Week 05 - Database Design and Normalisation](../week-05-database-design-and-normalization/README.md) |
Up: [Course index](../index/README.md) |
Next: [Week 07 - Transactions and Concurrency](../week-07-transactions-and-concurrency/README.md)

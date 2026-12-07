# Week 06 Resources - Indexing and Query Optimisation

Every video link was checked against YouTube when this course was written. If a link breaks, search for
the title and channel.

## Watch first

### 1. SQL Index - Indexes in SQL - Database Index
- **Channel**: Socratica
- **Link**: https://www.youtube.com/watch?v=fsG1XaZEa78
- **Level**: Beginner
- **Why**: A short, clear explanation of what an index is and why it makes lookups fast. Watch before
  Part 1 of the concepts file.

### 2. Things every developer absolutely, positively needs to know about database indexing
- **Speaker**: Kai Sassnowski (Laracon EU)
- **Link**: https://www.youtube.com/watch?v=HubezKbFL7E
- **Level**: Beginner to intermediate
- **Why**: The best single talk on the topic for application developers: B-trees, multicolumn index
  order, why functions on columns break indexes, and how to read a plan. Covers Parts 1 to 4 and
  Exercises 3 and 4.

### 3. Postgres Explain Explained
- **Channel**: Hussein Nasser
- **Link**: https://www.youtube.com/watch?v=P7EUFtjeAmI
- **Level**: Intermediate
- **Why**: Walks through `EXPLAIN` output line by line: costs, rows, width, and the scan types. Watch
  before Exercise 2.

## Then: deeper

### 4. Explaining the Postgres Query Optimizer
- **Speaker**: Bruce Momjian (PASS Data Community Summit)
- **Link**: https://www.youtube.com/watch?v=g2ZBbU5BcI4
- **Level**: Intermediate to advanced
- **Why**: A PostgreSQL core team member on how the planner chooses scans and joins from statistics
  and costs. The background for Parts 2 and 5.

### 5. Best Practices for Tuning Slow Postgres Queries
- **Speaker**: Lukas Fittl (POSETTE: An Event for Postgres 2025)
- **Link**: https://www.youtube.com/watch?v=ng6dKtrHAtE
- **Level**: Advanced
- **Why**: A production tuning workflow: `pg_stat_statements`, `auto_explain`, plan reading,
  misestimates and index choices. The senior view of Part 6 and Exercise 7.

### 6. A Deep Dive in How Slow SELECT * is
- **Channel**: Hussein Nasser
- **Link**: https://www.youtube.com/watch?v=wybjsKtA9hI
- **Level**: Intermediate
- **Why**: What `SELECT *` costs beyond "more bytes": index-only scans lost, TOAST lookups, network and
  deserialisation. Section 24.

### 7. Clustered vs. Nonclustered Index Structures in SQL Server
- **Channel**: Voluntary DBA
- **Link**: https://www.youtube.com/watch?v=ITcOiLSfVJQ
- **Level**: Intermediate
- **Why**: Clear diagrams of clustered and heap storage. Watch for section 18 and the interview
  question on clustered indexes; remember that PostgreSQL tables are heaps.

## Official documentation

| Topic | Link |
| --- | --- |
| Using `EXPLAIN` (start here) | https://www.postgresql.org/docs/current/using-explain.html |
| The `EXPLAIN` command and its options | https://www.postgresql.org/docs/current/sql-explain.html |
| Indexes: types, multicolumn, partial, expression | https://www.postgresql.org/docs/current/indexes.html |
| Index-only scans and covering indexes | https://www.postgresql.org/docs/current/indexes-index-only-scans.html |
| Statistics used by the planner | https://www.postgresql.org/docs/current/planner-stats.html |
| Extended statistics, with examples | https://www.postgresql.org/docs/current/multivariate-statistics-examples.html |
| `pg_stat_statements` | https://www.postgresql.org/docs/current/pgstatstatements.html |
| BRIN indexes | https://www.postgresql.org/docs/current/brin.html |
| `pg_trgm` (trigram indexes) | https://www.postgresql.org/docs/current/pgtrgm.html |
| Routine vacuuming, the visibility map and autovacuum | https://www.postgresql.org/docs/current/routine-vacuuming.html |

## Articles and books

- **Use The Index, Luke** by Markus Winand: https://use-the-index-luke.com/
  A free online book on indexing for developers, covering every major database. The chapters on
  the `WHERE` clause, sorting and grouping, and partial results map directly onto this week. If you
  read one thing, read this.
- **We need tool support for keyset pagination** (Use The Index, Luke):
  https://use-the-index-luke.com/no-offset
  The short case against `OFFSET`, with diagrams. Read with Exercise 5.
- **Postgres Indexes for Newbies** (Crunchy Data):
  https://www.crunchydata.com/blog/postgres-indexes-for-newbies
  A practical tour of B-tree, partial, expression, GIN and BRIN indexes in PostgreSQL.

| Book | Why |
| --- | --- |
| *SQL Performance Explained* by Markus Winand | The book version of Use The Index, Luke. Short, precise, database-agnostic. |
| *PostgreSQL Query Optimization* by Henrietta Dombrovskaya, Boris Novikov and Anna Bailliekova (Apress) | Plans, indexes, statistics and rewrites, in depth, for PostgreSQL. |
| *Designing Data-Intensive Applications* by Martin Kleppmann (O'Reilly), chapter 3 | How storage engines and indexes work underneath (B-trees against LSM trees). |

## Tools

| Tool | What it does |
| --- | --- |
| [explain.depesz.com](https://explain.depesz.com/) | Paste a text plan; it highlights the slowest nodes and the estimate errors. |
| [explain.dalibo.com](https://explain.dalibo.com/) | A graphical plan visualiser (PEV2). Paste `EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)` output. |

Do not paste plans from production systems into public websites without checking what they reveal:
plans contain table names, column names and literal values from your queries. Both tools can be
self-hosted.

## How much of this to actually consume

1. Kai Sassnowski's talk (about 45 minutes).
2. Use The Index, Luke: the chapters on the `WHERE` clause and on sorting.
3. The PostgreSQL docs page on using `EXPLAIN`.
4. Before Exercise 6, the planner statistics page; before Exercise 7, Lukas Fittl's talk.

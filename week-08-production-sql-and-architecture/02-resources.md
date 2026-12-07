# Week 08 Resources - Production SQL and Architecture

Every video link was checked against YouTube when this course was written. If a link breaks, search for
the title and channel.

## Watch first

### 1. Best Practices for Tuning Slow Postgres Queries
- **Speaker**: Lukas Fittl (POSETTE 2025)
- **Link**: https://www.youtube.com/watch?v=ng6dKtrHAtE
- **Level**: Intermediate
- **Why**: A debugging loop for slow queries: from "which query?" to `EXPLAIN (ANALYZE, BUFFERS)`, a
  thesis, a change and a measurement. The workflow of Exercise 6, from the founder of pganalyze.

### 2. Hitchhiker's Guide to Row-Level Security in Citus
- **Speaker**: Adam Wolk (POSETTE 2025)
- **Link**: https://www.youtube.com/watch?v=uuQELBw8uDo
- **Level**: Intermediate
- **Why**: Permissive and restrictive policies, who bypasses RLS (owners, superusers, `BYPASSRLS`), and
  the two multi-tenant patterns: a role per tenant, or one shared role with `SET LOCAL` per transaction,
  the design of Exercise 4 and the capstone. Most of it applies to plain PostgreSQL.

### 3. Best Practices Working with Billion-row Tables in Databases
- **Channel**: Hussein Nasser
- **Link**: https://www.youtube.com/watch?v=wj7KEMEkMUE
- **Level**: Beginner to intermediate
- **Why**: Indexing, partitioning, sharding and redesign, in the order you should reach for them. The
  intuition behind Parts 4 and 7 of the concepts file.

## Then: deeper

### 4. Row Level Security Explained
- **Speaker**: Stephen Frost (PGConf NYC 2021)
- **Link**: https://www.youtube.com/watch?v=HPJPnx5dJLA
- **Level**: Intermediate to advanced
- **Why**: From one of the authors of PostgreSQL's row-level security: how policies are applied, leakproof
  functions, and the pitfalls. The senior view of Exercise 4.

### 5. Divide and Conquer: Multi-tenancy in Postgres
- **Speaker**: Karen Jex (Citus Con 2023)
- **Link**: https://www.youtube.com/watch?v=jTNeooqyTnc
- **Level**: Intermediate
- **Why**: Database, schema or shared tables per tenant, with the trade-offs of each and where RLS fits.
  Background for section 15 of the concepts file.

### 6. My Postgres partitioning cookbook
- **Speaker**: Derk van Veen (POSETTE 2026)
- **Link**: https://www.youtube.com/watch?v=R0yrUdLy6S8
- **Level**: Intermediate to advanced
- **Why**: Four years of production partitioning: choosing keys and sizes, creating partitions ahead,
  retention, and the gotchas. Watch with Exercise 5.

### 7. The Wonderful World of WAL
- **Speaker**: Bruce Momjian (POSETTE 2026)
- **Link**: https://www.youtube.com/watch?v=T7lrE22tgkg
- **Level**: Intermediate
- **Why**: What the write-ahead log is, and how crash recovery, continuous archiving, point-in-time
  recovery and replication are all built on it, with live SQL. The foundation of Part 5.

### 8. You Don't Need a Database Backup Policy
- **Speaker**: Karen Jex (POSETTE 2024)
- **Link**: https://www.youtube.com/watch?v=VF2w19t0jDA
- **Level**: Beginner to intermediate
- **Why**: The provocative title makes the point: what you need is a *recovery* strategy. RPO, RTO,
  logical versus physical backups, WAL archiving and testing restores. Watch before Exercise 6.

### 9. Reversing the Clock: Point in Time Recovery with pgBackRest
- **Channel**: Postgres Pilot
- **Link**: https://www.youtube.com/watch?v=bex21P7eAQs
- **Level**: Intermediate
- **Why**: Four and a half minutes: a dropped table recovered to the exact second with pgBackRest. What
  section 25 describes, done for real.

### 10. Database Replication Crash Course (with Postgres 13)
- **Channel**: Hussein Nasser
- **Link**: https://www.youtube.com/watch?v=9aFu7APZQmY
- **Level**: Intermediate
- **Why**: Primary and standby, synchronous and asynchronous replication, set up with Docker, and the
  trade-offs. Background for sections 27 and 28.

### 11. Deep Dive into pg_stat_statements (Part 3)
- **Speaker**: Ryan Booz (pganalyze, *Postgres In Production* series)
- **Link**: https://www.youtube.com/watch?v=5MGy7drBMCk
- **Level**: Advanced
- **Why**: How `pg_stat_statements` stores query texts and metrics, and what that means for its limits.
  Watch the earlier parts of the series too if you run it in production.

### 12. 7 Database Paradigms
- **Channel**: Fireship
- **Link**: https://www.youtube.com/watch?v=W2Z7fbCLSTw
- **Level**: Beginner
- **Why**: Ten minutes on key-value, wide-column, document, relational, graph, search and multi-model
  databases. Useful context for "why not just use X?" in a design interview.

### 13. CMU Database Systems, lecture 1
- **Speaker**: Andy Pavlo (CMU Database Group)
- **Link**: https://www.youtube.com/watch?v=oeYBdghaIjc
- **Level**: Intermediate to advanced
- **Why**: The start of the best free university course on how databases work inside. For after this
  course, if you want to go deeper than any job requires; current lectures are on the course site below.

## Official documentation

| Topic | Link |
| --- | --- |
| Views (`CREATE VIEW`, updatable views, check options) | https://www.postgresql.org/docs/current/sql-createview.html |
| Materialised views | https://www.postgresql.org/docs/current/rules-materializedviews.html |
| Function volatility categories | https://www.postgresql.org/docs/current/xfunc-volatility.html |
| PL/pgSQL | https://www.postgresql.org/docs/current/plpgsql.html |
| Procedures and transaction control | https://www.postgresql.org/docs/current/plpgsql-transactions.html |
| Triggers | https://www.postgresql.org/docs/current/trigger-definition.html |
| Privileges | https://www.postgresql.org/docs/current/ddl-priv.html |
| `ALTER DEFAULT PRIVILEGES` | https://www.postgresql.org/docs/current/sql-alterdefaultprivileges.html |
| Writing `SECURITY DEFINER` functions safely | https://www.postgresql.org/docs/current/sql-createfunction.html#SQL-CREATEFUNCTION-SECURITY |
| Row security policies | https://www.postgresql.org/docs/current/ddl-rowsecurity.html |
| Table partitioning | https://www.postgresql.org/docs/current/ddl-partitioning.html |
| Backup and restore (overview) | https://www.postgresql.org/docs/current/backup.html |
| Continuous archiving and point-in-time recovery | https://www.postgresql.org/docs/current/continuous-archiving.html |
| High availability, load balancing and replication | https://www.postgresql.org/docs/current/high-availability.html |
| Logical replication | https://www.postgresql.org/docs/current/logical-replication.html |
| `pg_stat_statements` | https://www.postgresql.org/docs/current/pgstatstatements.html |
| The cumulative statistics system (`pg_stat_*` views) | https://www.postgresql.org/docs/current/monitoring-stats.html |
| `pg_upgrade` | https://www.postgresql.org/docs/current/pgupgrade.html |

## Articles and tools

- **OWASP SQL Injection Prevention Cheat Sheet**:
  https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html
  Parameterised queries, allowlists for identifiers, and why escaping is the last resort. Exercise 3.6
  in one page.
- **pgBackRest user guide**: https://pgbackrest.org/user-guide.html
  The most widely used open-source backup tool for PostgreSQL: full, differential and incremental
  backups, WAL archiving, parallel restore and verification.
- **Patroni documentation**: https://patroni.readthedocs.io/
  Automatic failover for PostgreSQL with etcd, Consul or ZooKeeper, and how it avoids split brain.
- **PgBouncer features and pooling modes**: https://www.pgbouncer.org/features.html
  What works in session, transaction and statement pooling. Section 31 of the concepts file.
- **pg_partman**: https://github.com/pgpartman/pg_partman
  The extension that creates partitions ahead of time and applies retention, used in many production
  systems.
- **Debezium PostgreSQL connector**: https://debezium.io/documentation/reference/stable/connectors/postgresql.html
  Change data capture from the WAL into Kafka; the replication slot warnings are worth reading even if
  you never use it.
- **Architecture decision records**: https://adr.github.io/
  Templates and examples for the document you write in Exercise 7.6.
- **CMU 15-445/645 Database Systems** (current lectures and notes): https://15445.courses.cs.cmu.edu/

| Book | Why |
| --- | --- |
| *Designing Data-Intensive Applications* by Martin Kleppmann (O'Reilly), chapters 3, 5, 6, 10 and 11 | Storage and OLAP, replication, partitioning (sharding), batch and stream processing. The reference for Part 7 and the system-design round. |
| *The Art of PostgreSQL* by Dimitri Fontaine | Putting logic in SQL well: views, functions and data modelling, from a long-time PostgreSQL contributor. |
| *PostgreSQL 14 Internals* by Egor Rogov (Postgres Professional, free PDF) | WAL, checkpoints, the buffer cache and replication from the inside. |
| *Database Reliability Engineering* by Laine Campbell and Charity Majors (O'Reilly) | Backups, recovery, monitoring, change management and on-call, for the people who run databases. |
| *The Data Warehouse Toolkit* by Ralph Kimball and Margy Ross (Wiley) | The definitive book on star schemas and dimensional modelling. |

## How much of this to actually consume

1. Lukas Fittl's tuning talk and Adam Wolk's RLS talk (about 25 minutes each).
2. The PostgreSQL documentation pages on row security policies and table partitioning: both are short,
   and every caveat in them shows up in the exercises.
3. Before Exercise 6, Karen Jex's backup talk; before the capstone, chapter 6 of *Designing
   Data-Intensive Applications*.
4. The OWASP cheat sheet, once, then whenever you review code that builds SQL.

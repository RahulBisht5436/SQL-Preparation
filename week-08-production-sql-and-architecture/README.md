# Week 08 - Production SQL and Architecture

> From "I write good queries" to "I can design, secure, scale and operate a relational database in
> production, and defend the architecture in a senior or staff-level interview."

> **Status: outline.** The full concepts file, exercises and solutions will follow the format of
> Weeks 01 and 02. This week ends with a capstone project and a mock system-design interview.

## Learning outcomes

1. Use views, materialised views, functions, stored procedures and triggers, and know when **not** to.
2. Secure a database: roles and least privilege, row-level security, SQL injection defences, secrets
   handling, and auditing.
3. Partition large tables, and explain when partitioning helps and when it hurts.
4. Explain replication (streaming, logical), read replicas, failover, and replication lag.
5. Design backup and recovery: logical vs physical backups, point-in-time recovery, RPO and RTO, and
   restore drills.
6. Scale beyond one node: connection pooling, read/write splitting, caching, sharding and its costs.
7. Operate a database: monitoring, slow-query analysis, capacity planning, upgrades.
8. Distinguish OLTP from OLAP, and explain where a data warehouse, lake and CDC pipeline fit.

## Topic outline

### Level 1 - Foundations
- Views: saved queries as an interface; security and simplification
- Functions and stored procedures (PL/pgSQL); `CALL` vs `SELECT`
- Triggers: what they are and why they surprise people
- Roles, users, `GRANT` / `REVOKE`, least privilege for application accounts
- SQL injection revisited: parameterised queries in application code

### Level 2 - Intermediate
- Materialised views and refresh strategies (`REFRESH ... CONCURRENTLY`)
- Business logic in the database vs the application: an honest trade-off discussion
- Row-level security for multi-tenant applications
- Declarative partitioning (range, list, hash); partition pruning; retention by dropping partitions
- Backups: `pg_dump` vs physical base backups plus WAL archiving; point-in-time recovery
- Connection pooling (PgBouncer) and why each connection costs memory
- Schema migrations in CI/CD (Flyway, Liquibase, framework migrations); review checklists

### Level 3 - Advanced and senior
- Replication: synchronous vs asynchronous, read replicas, read-your-writes problems, failover and split
  brain
- High availability topologies and managed services (Amazon RDS / Aurora, Cloud SQL, Azure Database)
- Sharding: shard keys, cross-shard queries, resharding; when to use Citus or a distributed SQL database
  (CockroachDB, YugabyteDB, Spanner) instead
- Caching layers and cache invalidation; the read-through and write-through patterns
- Change data capture (logical decoding, Debezium) and the outbox pattern
- OLTP vs OLAP; columnar storage; star schemas; ELT into a warehouse (Snowflake, BigQuery, Redshift)
- Observability: `pg_stat_statements`, `pg_stat_activity`, lock monitoring, bloat, replication lag,
  autovacuum health
- Major-version upgrades with minimal downtime
- Cost management for managed databases

## Capstone project

Design and build the database layer for a new ShopSphere feature, a **marketplace** where third-party
sellers list products, end to end:

1. Requirements and access patterns
2. Normalised schema with constraints, written as versioned migrations
3. Indexes justified by `EXPLAIN` on a generated dataset
4. Concurrency-safe order placement (Week 07)
5. Row-level security so sellers only see their own data
6. Partitioning strategy for orders, and a data retention policy
7. Reporting views and a small star schema for analytics
8. A one-page architecture decision record covering backups, replicas and scaling

## Planned interview questions

- Views vs materialised views
- Should business logic live in stored procedures?
- How would you secure a multi-tenant database?
- How do you back up a database, and how do you *know* the backup works?
- Senior: partitioning vs sharding vs read replicas: which problem does each solve?
- Senior: the primary fails at 3 a.m.; what happens, and what data could be lost?
- Staff / system design: design the data layer for a ride-sharing app, a payments ledger, or a
  global e-commerce platform

## Starter resources

| Resource | Type | Link |
| --- | --- | --- |
| CMU Database Systems (Andy Pavlo): lecture 1, with the full course playlist linked | Lecture | https://www.youtube.com/watch?v=oeYBdghaIjc |
| CMU 15-445/645 course site (current lectures and notes) | Course | https://15445.courses.cs.cmu.edu/ |
| 7 Database Paradigms - Fireship | Video | https://www.youtube.com/watch?v=W2Z7fbCLSTw |
| PostgreSQL docs: table partitioning | Docs | https://www.postgresql.org/docs/current/ddl-partitioning.html |
| PostgreSQL docs: row security policies | Docs | https://www.postgresql.org/docs/current/ddl-rowsecurity.html |
| PostgreSQL docs: high availability and replication | Docs | https://www.postgresql.org/docs/current/high-availability.html |
| PostgreSQL docs: continuous archiving and PITR | Docs | https://www.postgresql.org/docs/current/continuous-archiving.html |
| PostgreSQL docs: materialised views | Docs | https://www.postgresql.org/docs/current/rules-materializedviews.html |
| PostgreSQL docs: PL/pgSQL | Docs | https://www.postgresql.org/docs/current/plpgsql.html |
| OWASP SQL Injection Prevention Cheat Sheet | Article | https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html |
| *Designing Data-Intensive Applications*, chapters 5, 6, 10 and 11 | Book | O'Reilly |

---

Previous: [Week 07](../week-07-transactions-and-concurrency/README.md) | Up: [Course index](../index/README.md)

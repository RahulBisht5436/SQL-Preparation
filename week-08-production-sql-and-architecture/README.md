# Week 08 - Production SQL and Architecture

> From "I write good queries" to "I can design, secure, scale and operate a relational database in
> production, and defend the architecture in a senior or staff-level interview."

## Who this week is for

Anyone who has finished Week 07. This is the week that separates writing SQL from owning a database:
what goes in the database and what stays in the application, who may touch which rows, how a table
holding years of orders stays manageable, how you know a backup works, and how you find what to fix.
It ends with a capstone that combines all eight weeks into one schema, an architecture decision record
and the system-design questions senior interviews are built on. If you already run PostgreSQL in
production, skim Parts 1 and 2 of `01-concepts.md`, read Parts 3 to 7 carefully, and start with
Exercises 4, 5 and 7.

## Learning outcomes

By the end of this week you should be able to:

1. Use views, materialised views, functions, procedures and triggers, know what each costs, and argue
   honestly about when business logic belongs in the database.
2. Secure a database: roles and least privilege, column privileges, default privileges, `SECURITY
   DEFINER` done safely, and SQL injection in dynamic SQL.
3. Build multi-tenant isolation with row-level security, and avoid its classic holes (the owner,
   leaky views, connection pools).
4. Partition a large table, show where pruning helps and where partitioning hurts, and run retention by
   dropping partitions.
5. Design backup and recovery: logical versus physical backups, point-in-time recovery, RPO and RTO,
   restore drills, recovering one table after an accident.
6. Find the queries worth fixing with `pg_stat_statements`, and read a database's health from its
   statistics views.
7. Explain replication, read replicas and failover, connection pooling, caching and sharding, and which
   problem each one solves.
8. Distinguish OLTP from OLAP, design a small star schema, and explain where change data capture and a
   warehouse fit.

## Time budget

Roughly 12 to 14 hours in total. A suggested split:

- Reading `01-concepts.md`: 3.5 hours (Parts 1 to 3, then 4 and 5, then 6 and 7)
- Videos from `02-resources.md`: 90 minutes
- Exercises 1 to 6: 4.5 hours
- Exercise 7, the capstone: 2 to 3 hours (longer if you build it from scratch rather than adapting
  the reference)
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- Weeks 01 to 07 completed. The capstone reuses recursive CTEs (Week 04), constraints and functions
  (Week 05), indexing and `EXPLAIN` (Week 06), and idempotent, concurrency-safe writes (Week 07).
- The SQL Lab running. This week's practice schema is `mkt`, a marketplace with 3 sellers and 30,000
  orders, built in about a second. Rebuild it before each exercise:

  ```powershell
  Get-Content week-08-production-sql-and-architecture/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
  ```

  ```bash
  docker exec -i sql-practice-db psql -U learner -d sql_practice < week-08-production-sql-and-architecture/setup.sql
  ```

- Week 06's `perf` schema for Exercise 5: `.\lab.ps1 bigdata` (or `./lab.sh bigdata`), once.
- A terminal session (`.\lab.ps1 session` or `./lab.sh session`). The lab provides two practice roles,
  `shop_app` and `shop_analyst`, that your learner can switch to with `SET ROLE`.
- `pg_dump`, `pg_restore`, `pgbench` and `pg_stat_statements` are all in the database container. If you
  set up the lab before this week was published, run `.\lab.ps1 up` once to enable
  `pg_stat_statements` (your data is kept).

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | Logic in the database, security, row-level security, partitioning, backup and recovery, operations, and scaling architecture. |
| [02-resources.md](02-resources.md) | Verified video lectures, documentation, articles and books. |
| [03-cheatsheet.md](03-cheatsheet.md) | Syntax for views, functions, triggers, grants, policies and partitions; backup commands; diagnostic queries. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Concept checks, "what happens?" puzzles and design questions with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels, and a system-design round. |
| [setup.sql](setup.sql) | Builds (and fully resets) the `mkt` practice schema. |
| [load/](load/) | `pgbench` workloads for Exercises 6 and 7. |
| [exercises/](exercises/) | Seven exercises, from a view to the capstone. |
| [solutions/](solutions/) | Runnable solutions with measured results, the capstone build and checks, an architecture decision record, and explanations. |

## Suggested order

1. Read Part 1 of `01-concepts.md` (logic in the database), then do Exercises 1 and 2.
2. Read Part 2 (security), then do Exercise 3.
3. Read Part 3 (multi-tenancy and row-level security), then do Exercise 4.
4. Read Part 4 (partitioning), then do Exercise 5.
5. Read Parts 5 and 6 (backup and recovery, operations), then do Exercise 6.
6. Read Part 7 (scaling and architecture), then do Exercise 7.
7. Compare against `solutions/`, then self-test with `04-conceptual-practice.md` and
   `interview-questions.md`.

## How this week is graded

Most of this week changes the database, depends on which role runs it, or produces a design rather than
a result set. It mixes three kinds of task:

- **Auto-checked queries** (8 tasks) on ShopSphere: a reporting query and a masked directory, a role and
  privilege audit, a hierarchical access rule, partition sizing, table fingerprints and an executive
  rollup. Check them in the lab as usual.
- **Acceptance criteria** for the practical tasks: the error you must see ("permission denied", "new row
  violates row-level security policy"), the numbers you must reproduce (a fingerprint, `10000` orders
  for seller 2), or a measurement table to compare with the solutions.
- **Self-checking scripts** for the capstone: `checks.sql` asserts every guarantee as the real roles and
  stops at the first one that fails.

## Completion checklist

Tick these off honestly. This is the last week of the course.

- [ ] I can explain what a view pins down (types, dependencies, its column list) and how a migration deals with it.
- [ ] I know when a materialised view is the right tool, how stale it can be, and why `CONCURRENTLY` needs a unique index.
- [ ] I can choose a function's language and volatility, and explain why a lookup inside a per-row function is slow.
- [ ] I write `SECURITY DEFINER` functions with a pinned `search_path` and `EXECUTE` revoked from `PUBLIC`.
- [ ] I can give an application role exactly the privileges it needs, including column privileges, and prove it cannot do more.
- [ ] I can exploit and fix SQL injection in dynamic SQL, and I know `format('%I')` and `USING` by heart.
- [ ] I can build tenant isolation with row-level security and name its three classic holes.
- [ ] I can partition a table, explain why the primary key must contain the partition key, and show pruning in a plan.
- [ ] I know why dropping a partition beats `DELETE` for retention, and how a default partition can block maintenance.
- [ ] I can explain logical versus physical backups, RPO and RTO, and point-in-time recovery, and I have restored a backup.
- [ ] I can find the most expensive queries with `pg_stat_statements` and fix them from evidence.
- [ ] I can explain read replicas, replication lag, failover, connection pooling and sharding, and which problem each solves.
- [ ] I can design a small star schema and explain why analytics should not run on the OLTP tables.
- [ ] I can defend the capstone's design decisions, including their costs, in an interview.

## Common traps this week

- Granting the application role ownership of its tables, so it bypasses row-level security.
- `SECURITY DEFINER` functions without `SET search_path`, executable by `PUBLIC`.
- Concatenating user input into dynamic SQL "because it is inside a function".
- A view over a row-level-security table without `security_invoker`.
- `SET app.tenant_id` at session level behind a connection pool.
- Partitioning a small table and expecting queries to get faster.
- A default partition that quietly collects rows until maintenance fails.
- Backups that are never restored; roles left out of the backup.
- Treating a replica as a backup.
- Tuning the slowest query instead of the one with the most total time.
- Running analytics on the primary OLTP database.

---

Previous: [Week 07 - Transactions and Concurrency](../week-07-transactions-and-concurrency/README.md) |
Up: [Course index](../index/README.md)

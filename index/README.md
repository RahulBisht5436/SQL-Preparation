# Course Index - SQL Preparation in 8 Weeks

This is the map of the whole course: what is covered, in what order, how each week is structured, and
how to track your progress. Start here, then go to [getting-started.md](getting-started.md) to set up
the practice database.

![8-week SQL roadmap](assets/roadmap.svg)

## Contents

1. [The journey at a glance](#1-the-journey-at-a-glance)
2. [Topic map](#2-topic-map)
3. [Week-by-week outline](#3-week-by-week-outline)
4. [How every week is structured](#4-how-every-week-is-structured)
5. [Skill progression: from beginner to staff engineer](#5-skill-progression-from-beginner-to-staff-engineer)
6. [The practice database](#6-the-practice-database)
7. [Suggested schedule](#7-suggested-schedule)
8. [Progress tracker](#8-progress-tracker)
9. [Repository map](#9-repository-map)
10. [Other files in this folder](#10-other-files-in-this-folder)

---

## 1. The journey at a glance

```mermaid
timeline
    title Eight weeks, four levels
    section Foundations
        Week 01 : SQL Foundations
                : SELECT, WHERE, NULL, DDL and DML
        Week 02 : Aggregations and Joins
                : GROUP BY, join types, fan-out
    section Intermediate
        Week 03 : Subqueries, CTEs, Set Operations
                : EXISTS, recursion, UNION
        Week 04 : Window Functions and Analytics
                : ranking, running totals, pivots
    section Advanced
        Week 05 : Database Design
                : normalisation, keys, migrations
        Week 06 : Indexing and Optimisation
                : B-trees, EXPLAIN, statistics
    section Senior and Architect
        Week 07 : Transactions and Concurrency
                : isolation, MVCC, locking
        Week 08 : Production and Architecture
                : security, replication, scaling, capstone
```

| Week | Module | Level | Status |
| :---: | --- | --- | --- |
| 01 | [SQL Foundations](../week-01-sql-foundations/README.md) | Foundations | **Ready** |
| 02 | [Aggregations and Joins](../week-02-aggregations-and-joins/README.md) | Foundations | **Ready** |
| 03 | [Subqueries, CTEs and Set Operations](../week-03-subqueries-ctes-and-set-operations/README.md) | Intermediate | **Ready** |
| 04 | [Window Functions and Analytics](../week-04-window-functions-and-analytics/README.md) | Intermediate | **Ready** |
| 05 | [Database Design and Normalisation](../week-05-database-design-and-normalization/README.md) | Advanced | **Ready** |
| 06 | [Indexing and Query Optimisation](../week-06-indexing-and-query-optimization/README.md) | Advanced | **Ready** |
| 07 | [Transactions and Concurrency](../week-07-transactions-and-concurrency/README.md) | Senior | **Ready** |
| 08 | [Production SQL and Architecture](../week-08-production-sql-and-architecture/README.md) | Senior / Architect | **Ready** |

**Ready** means the week has its full concepts file, resources, cheatsheet, conceptual practice,
exercises, verified solutions and interview questions. All eight weeks are ready.

## 2. Topic map

```mermaid
mindmap
  root((SQL))
    Querying
      SELECT and WHERE
      NULL logic
      Sorting and paging
      CASE and functions
    Combining data
      Aggregates
      GROUP BY and HAVING
      Joins
      Subqueries
      CTEs and recursion
      Set operations
    Analytics
      Window functions
      Ranking
      Running totals
      Gaps and islands
      Pivots and ROLLUP
    Design
      ER modelling
      Normalisation
      Keys and constraints
      Data types
      Migrations
    Performance
      B-tree indexes
      EXPLAIN plans
      Statistics
      SARGability
      Pagination
    Correctness under load
      ACID
      Isolation levels
      MVCC
      Locks and deadlocks
    Production
      Security and RLS
      Partitioning
      Replication
      Backups and PITR
      Scaling
```

## 3. Week-by-week outline

### Week 01 - SQL Foundations ([open](../week-01-sql-foundations/README.md))
What a relational database is and why SQL is declarative · tables, keys and the relational model · the
five SQL sub-languages · **logical evaluation order** · `SELECT`, aliases, `DISTINCT` · `WHERE`,
operator precedence, `IN`, `BETWEEN`, `LIKE` · **half-open date ranges** · **NULL and three-valued
logic** · `ORDER BY`, `LIMIT`, deterministic paging · `CASE` and built-in functions · choosing data types
· `CREATE TABLE` with constraints · `INSERT` / `UPDATE` / `DELETE` with `RETURNING` · the transaction
safety habit · what happens inside the database when a query runs.

### Week 02 - Aggregations and Joins ([open](../week-02-aggregations-and-joins/README.md))
Aggregate functions and their NULL behaviour · conditional aggregation with `FILTER` and `CASE` ·
`GROUP BY` and the "must appear in GROUP BY" rule · `WHERE` vs `HAVING` · a join as a filtered Cartesian
product · inner, left, right, full, cross and self joins · anti-joins · **ON vs WHERE in outer joins** ·
non-equi joins · **grain, cardinality and the fan-out trap** · building complete grids · nested-loop,
hash and merge join algorithms.

### Week 03 - Subqueries, CTEs and Set Operations ([open](../week-03-subqueries-ctes-and-set-operations/README.md))
Scalar, table and correlated subqueries · `IN` vs `EXISTS` · **the `NOT IN` NULL trap** · CTEs as
named steps · recursive CTEs for hierarchies · `UNION` / `INTERSECT` / `EXCEPT` · `LATERAL` · how the
optimizer treats subqueries and CTEs.

### Week 04 - Window Functions and Analytics ([open](../week-04-window-functions-and-analytics/README.md))
`OVER`, `PARTITION BY`, `ORDER BY` · ranking functions and ties · `LAG` / `LEAD` · running totals and
moving averages · **window frames** · top-N per group · deduplication · gaps and islands ·
sessionisation · pivots · `GROUPING SETS`, `ROLLUP`, `CUBE`.

### Week 05 - Database Design and Normalisation ([open](../week-05-database-design-and-normalization/README.md))
ER modelling · 1NF to BCNF and the anomalies they prevent · denormalisation trade-offs · natural vs
surrogate keys, identity vs UUID · constraints as business rules · `JSONB` · temporal data ·
multi-tenancy · **zero-downtime migrations** · OLTP vs OLAP and star schemas.

### Week 06 - Indexing and Query Optimisation ([open](../week-06-indexing-and-query-optimization/README.md))
B-tree internals · `EXPLAIN (ANALYZE, BUFFERS)` · composite index column order · covering, partial and
expression indexes · SARGability · statistics and misestimates · GIN, GiST, BRIN · keyset pagination ·
N+1 queries · `pg_stat_statements` · the cost of every index.

### Week 07 - Transactions and Concurrency ([open](../week-07-transactions-and-concurrency/README.md))
ACID · concurrency anomalies · isolation levels by database · **MVCC** and `VACUUM` · row and table
locks · deadlocks · optimistic vs pessimistic concurrency · `SKIP LOCKED` job queues · idempotency and
retries · sagas and the outbox pattern.

### Week 08 - Production SQL and Architecture ([open](../week-08-production-sql-and-architecture/README.md))
Views, materialised views, functions, procedures and triggers · roles, least privilege, row-level
security, SQL injection · partitioning · replication and failover · backups and PITR · connection
pooling, caching, sharding · CDC and warehousing · observability · **capstone project** and system-design
interview practice.

## 4. How every week is structured

Every week follows the same layout, so you always know where to find things.

```mermaid
graph LR
    R["README.md<br/>goals, time budget,<br/>checklist"] --> C["01-concepts.md<br/>plain English, then<br/>technical, then senior"]
    C --> V["02-resources.md<br/>verified videos<br/>and docs"]
    C --> X["exercises/<br/>hands-on queries with<br/>expected results"]
    X --> S["solutions/<br/>SQL + explanation<br/>of the reasoning"]
    C --> K["03-cheatsheet.md<br/>syntax and<br/>dialect table"]
    S --> P["04-conceptual-practice.md<br/>predict-the-output<br/>puzzles"]
    P --> I["interview-questions.md<br/>Level 1, 2 and 3"]
```

| File | Purpose | When to use it |
| --- | --- | --- |
| `README.md` | Learning outcomes, time budget, prerequisites, suggested order, completion checklist | First, and again at the end of the week |
| `01-concepts.md` | Each topic explained in plain English first, then technically, then from a senior engineer's perspective, with diagrams | Your main study material |
| `02-resources.md` | Video lectures (each link checked), official documentation, articles and practice platforms | Alongside the concepts file |
| `03-cheatsheet.md` | Syntax, patterns and a dialect comparison (PostgreSQL, MySQL, SQL Server, Oracle) | While doing exercises; for revision |
| `04-conceptual-practice.md` | Concept checks, output-prediction puzzles and true/false questions, with hidden answers | After the exercises |
| `interview-questions.md` | Questions at three levels, each with a short answer, a deeper explanation and red flags | Final self-test |
| `exercises/` | Practical tasks against the ShopSphere database, each with an expected row count or value | The core practice |
| `solutions/` | Runnable `solution.sql` plus `explanation.md` covering reasoning, alternatives and mistakes | Only after attempting the exercise |

### The three layers of every concept

```mermaid
graph TB
    L1["Layer 1 - Plain English<br/>An everyday analogy: what problem does this solve?"]
    L2["Layer 2 - Technical<br/>Exact syntax, rules, edge cases, NULL behaviour"]
    L3["Layer 3 - Senior perspective<br/>Performance, internals, design trade-offs,<br/>production failure modes"]
    L1 --> L2 --> L3
```

## 5. Skill progression: from beginner to staff engineer

The interview questions in every week are split into three levels. This table shows what "knowing SQL"
means at each one, and where the course builds it.

| Capability | Level 1 - Junior / Mid | Level 2 - Senior | Level 3 - Staff / Architect |
| --- | --- | --- | --- |
| Querying | Writes correct `SELECT`, join and `GROUP BY` queries (W01-02) | Predicts NULL, fan-out and boundary behaviour before running (W01-04) | Defines shared metrics and the layers that enforce them (W02, W08) |
| Analytics | Uses aggregates and simple subqueries (W02-03) | Window functions, gaps and islands, recursive CTEs (W03-04) | Chooses between compute-on-read, materialised views and a warehouse (W04, W08) |
| Design | Understands keys and constraints (W01) | Normalises, chooses types and keys, plans migrations (W05) | Multi-tenancy, OLTP vs OLAP, long-term schema evolution (W05, W08) |
| Performance | Knows indexes exist and why (W06) | Reads plans, designs composite indexes, fixes misestimates (W06) | Indexing policy, capacity planning, cost (W06, W08) |
| Concurrency | Uses transactions (W01, W07) | Isolation levels, locking, deadlocks, MVCC (W07) | Consistency across services, idempotency, sagas (W07-08) |
| Operations | Runs changes safely with `BEGIN` / `ROLLBACK` (W01) | Batches large data fixes, monitors locks and replicas (W01, W07) | Backups, PITR, failover, upgrades, security posture (W08) |

```mermaid
graph LR
    A["Writes queries<br/>that run"] --> B["Writes queries<br/>that are correct"]
    B --> C["Writes queries<br/>that are fast"]
    C --> D["Designs schemas<br/>that stay correct"]
    D --> E["Runs systems that<br/>stay correct under load"]
    E --> F["Makes architecture decisions<br/>others can rely on"]
```

## 6. The practice database

Every exercise uses **ShopSphere**: a small, hand-written e-commerce and HR database with deliberate
traps (NULLs, split payments, refunds, a late-night order on 31 December, an employee who earns more than
their manager). It is small enough to verify answers by eye. Week 05 adds `legacy_orders`, a messy
export to normalise, and Week 06 generates `perf`, a deterministic million-order copy for measuring
query plans. Week 07 races on `txn` (accounts, stock and a job queue), and Week 08 uses `mkt`, a
three-seller marketplace, before the capstone builds `market` with 300,000 orders.

```mermaid
erDiagram
    departments ||--o{ employees : employs
    employees |o--o{ employees : manages
    employees |o--o{ orders : sells
    customers ||--o{ orders : places
    customers |o--o{ customers : referred
    orders ||--|{ order_items : contains
    products ||--o{ order_items : "sold as"
    categories |o--o{ products : classifies
    categories |o--o{ categories : "parent of"
    orders ||--o{ payments : "paid by"
```

Details, row counts and business rules: [../datasets/README.md](../datasets/README.md).
Setup: [getting-started.md](getting-started.md).

## 7. Suggested schedule

The course is designed for **8 to 10 hours per week**: about an hour on weekdays and a longer session at
the weekend.

```mermaid
gantt
    title A typical week (about 9 hours)
    dateFormat  YYYY-MM-DD
    axisFormat  %a
    section Learn
    Concepts part 1 and a video     :a1, 2026-01-05, 1d
    Concepts part 2                  :a2, after a1, 1d
    section Practise
    Exercises 1 to 3                 :b1, after a2, 1d
    Exercises 4 and 5                :b2, after b1, 1d
    Exercise 6 and solutions review  :b3, after b2, 1d
    section Consolidate
    Conceptual practice              :c1, after b3, 1d
    Interview questions and recap    :c2, after c1, 1d
```

| Day | Activity | Time |
| --- | --- | --- |
| 1 | README and the first half of `01-concepts.md`; one short video | 1.5 h |
| 2 | Second half of `01-concepts.md` | 1 h |
| 3 | Exercises 1 to 3 | 1.5 h |
| 4 | Exercises 4 and 5 | 1.5 h |
| 5 | Exercise 6, then review all solutions and explanations | 1.5 h |
| 6 | `04-conceptual-practice.md`, practice platform repetitions | 1 h |
| 7 | `interview-questions.md` out loud; completion checklist | 1 h |

**Going faster?** If you already write SQL daily, each week's README says which sections to skim. Most
experienced developers can do Weeks 01 and 02 in one week and still find the NULL and fan-out material
valuable.

## 8. Progress tracker

Copy this into your own notes, or tick it off in a fork of the repository.

| Week | Concepts read | Exercises done | Solutions reviewed | Conceptual practice | Interview Qs (L1 / L2 / L3) |
| :---: | :---: | :---: | :---: | :---: | :---: |
| 01 | [ ] | [ ] /6 | [ ] | [ ] | [ ] / [ ] / [ ] |
| 02 | [ ] | [ ] /6 | [ ] | [ ] | [ ] / [ ] / [ ] |
| 03 | [ ] | [ ] /7 | [ ] | [ ] | [ ] / [ ] / [ ] |
| 04 | [ ] | [ ] /7 | [ ] | [ ] | [ ] / [ ] / [ ] |
| 05 | [ ] | [ ] /7 | [ ] | [ ] | [ ] / [ ] / [ ] |
| 06 | [ ] | [ ] /7 | [ ] | [ ] | [ ] / [ ] / [ ] |
| 07 | [ ] | [ ] /7 | [ ] | [ ] | [ ] / [ ] / [ ] |
| 08 | [ ] | [ ] capstone | [ ] | [ ] | [ ] / [ ] / [ ] |

## 9. Repository map

```
SQL-Preparation/
├── README.md                          Course overview
├── docker-compose.yml                 PostgreSQL + SQL Lab, both bound to localhost
├── lab.ps1 / lab.sh                   One-word lab commands: up, check, reset, psql, ...
├── .env.example                       Optional port and password overrides
├── lab/                               The SQL Lab: browser editor + answer checker (see lab/README.md)
├── index/                             You are here
│   ├── README.md                      Full outline, diagrams, schedule, tracker
│   ├── getting-started.md             Set up the lab, PostgreSQL and a SQL client
│   ├── glossary.md                    Every term used in the course, in plain English
│   └── assets/                        Roadmap infographic, lab screenshot
├── datasets/                          The ShopSphere practice database
│   ├── README.md                      ER diagram, tables, business rules
│   ├── 01-schema.sql                  Tables, constraints, indexes
│   ├── 02-seed.sql                    Hand-written data with deliberate traps
│   └── 03-large-dataset.sql           Week 06: 3 million generated rows (perf schema), on demand
├── week-01-sql-foundations/           READY
│   ├── README.md
│   ├── 01-concepts.md
│   ├── 02-resources.md
│   ├── 03-cheatsheet.md
│   ├── 04-conceptual-practice.md
│   ├── interview-questions.md
│   ├── exercises/README.md
│   └── solutions/exercise-01 ... exercise-06
├── week-02-aggregations-and-joins/    READY (same layout)
├── week-03-subqueries-ctes-and-set-operations/    READY (same layout)
├── week-04-window-functions-and-analytics/        READY (same layout)
├── week-05-database-design-and-normalization/     READY (same layout)
├── week-06-indexing-and-query-optimization/       READY (same layout)
├── week-07-transactions-and-concurrency/          READY (same layout, plus setup.sql and load/)
└── week-08-production-sql-and-architecture/       READY (same layout, plus setup.sql, load/ and the capstone)
```

## 10. Other files in this folder

- [getting-started.md](getting-started.md): start the SQL Lab (Docker) or install PostgreSQL natively,
  connect a client, load ShopSphere, and troubleshoot common setup problems.
- [../lab/README.md](../lab/README.md): the SQL Lab, covering how answers are graded, the answer-file
  format for the terminal checker, the security model and how to add checks for new weeks.
- [glossary.md](glossary.md): plain-English definitions of every technical term used in the course.

---

Back to the [main README](../README.md) | Start: [Week 01 - SQL Foundations](../week-01-sql-foundations/README.md)

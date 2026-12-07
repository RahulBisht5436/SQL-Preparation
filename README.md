# SQL Preparation

A structured **8-week SQL learning and interview-preparation path**. It starts at "what is a table?" and
goes all the way to senior and staff-level topics: query optimisation, concurrency, database design and
production architecture. Every concept is explained in plain English first, then technically, then from a
senior engineer's perspective, with hands-on exercises and verified solutions.

![8-week SQL roadmap](index/assets/roadmap.svg)

## Why this course

- **Three layers per concept.** An everyday analogy, then the exact technical rules, then what a senior
  engineer worries about: performance, internals, failure modes and design trade-offs.
- **Practical and conceptual practice.** Every week has hands-on query exercises *and* predict-the-output
  puzzles, concept checks and interview questions at three levels.
- **A built-in SQL Lab that grades your answers.** One command starts PostgreSQL and a browser SQL editor
  locally. Its **Check answer** button compares your query with the reference solution and tells you
  *what* is wrong (row count, a column, the order) without revealing the answer. No third-party sites.
- **Self-checking exercises.** Every task also states the expected row count or value, so you can check
  yourself in any SQL client.
- **Verified solutions.** Every solution has been run against the practice database, and comes with an
  explanation of the reasoning, the alternatives and the common mistakes.
- **One realistic dataset, with deliberate traps.** ShopSphere is small enough to check by eye but contains
  the NULLs, split payments, refunds and boundary dates that cause real production bugs.
- **Curated resources.** Video lectures (each link checked), official documentation and practice platforms
  for every topic.

## The 8 weeks

| Week | Module | You will be able to... | Status |
| :---: | --- | --- | :---: |
| 01 | [SQL Foundations](week-01-sql-foundations/README.md) | Query, filter, sort and safely change data; master NULL logic | Ready |
| 02 | [Aggregations and Joins](week-02-aggregations-and-joins/README.md) | Combine tables and build summary reports you can defend | Ready |
| 03 | [Subqueries, CTEs and Set Operations](week-03-subqueries-ctes-and-set-operations/README.md) | Break problems into steps; walk hierarchies recursively | Ready |
| 04 | [Window Functions and Analytics](week-04-window-functions-and-analytics/README.md) | Rank, compare and accumulate rows; solve analytics puzzles | Ready |
| 05 | [Database Design and Normalisation](week-05-database-design-and-normalization/README.md) | Design schemas that stay correct and evolve safely | Ready |
| 06 | [Indexing and Query Optimisation](week-06-indexing-and-query-optimization/README.md) | Read execution plans and make slow queries fast | Ready |
| 07 | [Transactions and Concurrency](week-07-transactions-and-concurrency/README.md) | Keep data correct under concurrent load | Ready |
| 08 | [Production SQL and Architecture](week-08-production-sql-and-architecture/README.md) | Secure, scale and operate databases; capstone project | Ready |

Every week contains the complete material: concepts, verified resources, a cheatsheet, conceptual
practice, exercises with verified solutions, and interview questions.

The full outline, diagrams, study schedule and progress tracker are in the **[course index](index/README.md)**.

## What is inside each week

```
week-NN-topic/
├── README.md                  Learning outcomes, time budget, suggested order, completion checklist
├── 01-concepts.md             Plain English → technical → senior perspective, with diagrams
├── 02-resources.md            Verified video lectures, official docs, articles, practice sites
├── 03-cheatsheet.md           Syntax, patterns and a PostgreSQL / MySQL / SQL Server / Oracle comparison
├── 04-conceptual-practice.md  Concept checks and predict-the-output puzzles, answers hidden
├── interview-questions.md     Level 1 (junior/mid), Level 2 (senior), Level 3 (staff/architect)
├── exercises/README.md        Hands-on tasks with expected results
└── solutions/exercise-NN/     solution.sql + explanation.md
```

## Quick start

Prerequisite: [Docker Desktop](https://docs.docker.com/get-started/get-docker/), running.

```bash
git clone https://github.com/RahulBisht5436/SQL-Preparation.git
cd SQL-Preparation
./lab.sh up            # Windows PowerShell: .\lab.ps1 up
```

Open **http://localhost:8080**, the SQL Lab, and start with [Week 01](week-01-sql-foundations/README.md).

![SQL Lab](index/assets/lab-screenshot.png)

| In the lab | What it does |
| --- | --- |
| **Run** (Ctrl+Enter) | Executes any SQL against the ShopSphere database; changes persist until you reset |
| **Check answer** (Ctrl+Shift+Enter) | Grades your query for the selected exercise task, read-only |
| **Show expected result** | Shows the reference output when you are stuck |
| **Reset database** | Restores the original data in seconds |

Prefer your own editor? Write answers in `my-answers/week-01.sql` with `-- @task 2.5` above each one, then
run `./lab.sh check my-answers/week-01.sql`. Full details, grading rules and the security model are in
[lab/README.md](lab/README.md). For a native PostgreSQL install without Docker, see
[index/getting-started.md](index/getting-started.md).

## The practice database

**ShopSphere** is a fictional online store with 8 tables: departments, employees (with a manager
hierarchy), customers (with referrals), a category tree, products, orders, order items and payments
(including split payments and refunds). Week 05 adds a messy legacy export to normalise, Week 06
builds a deterministic 3-million-row copy (`./lab.sh bigdata`) so that query plans behave as they do in
production, Week 07 races on a small banking and stock schema (`txn`), and Week 08 secures, partitions
and backs up a marketplace (`mkt`) before the capstone builds its own (`market`). Schema, ER diagram and
business rules: [datasets/README.md](datasets/README.md).

## Who this is for

- **Beginners** who have never written SQL: start at Week 01 and go in order.
- **Developers** who use SQL through an ORM and want to understand what it does: skim the plain-English
  sections and focus on exercises, the technical sections and Weeks 05 to 07.
- **Interview candidates** for backend, data engineering, analytics or database roles: use the exercises
  and the three-level interview questions in every week.
- **Experienced engineers** moving towards senior or staff roles: focus on the "senior perspective" parts
  of each concepts file and the Level 2 and Level 3 interview questions.

## Dialect

The course uses **PostgreSQL** (version 14 or newer; tested on 17). The concepts are standard SQL, and
each week's cheatsheet shows how the syntax differs in MySQL, SQL Server and Oracle.

## How to study

1. Read the week's `README.md` and follow its suggested order.
2. Attempt every exercise **before** opening the solution. Use the expected results to check yourself.
3. When your answer differs, find out *which rows* differ and why. That is where most of the learning is.
4. Finish with the conceptual practice and interview questions, answering out loud.
5. Tick off the completion checklist honestly before moving on.

---

*Start here:* [Course index](index/README.md) · [Getting started](index/getting-started.md) ·
[Week 01 - SQL Foundations](week-01-sql-foundations/README.md)

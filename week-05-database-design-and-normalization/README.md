# Week 05 - Database Design and Normalisation

> From "I query other people's tables" to "I can design a schema that keeps data correct, evolves
> safely, and serves the queries the product needs."

## Who this week is for

Anyone who has finished Week 04. This is the first week where you write more DDL than queries. If you
already design schemas at work, skim Parts 1 and 2 of `01-concepts.md`, read Parts 3 and 6 carefully
(constraints and safe migrations), and start with Exercises 4, 6 and 7.

## Learning outcomes

By the end of this week you should be able to:

1. Model a business domain as entities, attributes and relationships, choose cardinalities, and draw an
   ER diagram.
2. Identify functional dependencies, apply **1NF, 2NF, 3NF and BCNF**, name the anomaly each prevents,
   and explain 4NF at a conceptual level.
3. Normalise a messy real-world table with SQL, choosing survivorship rules for conflicting data and
   proving the decomposition is lossless.
4. Enforce business rules in the database: `CHECK`, `UNIQUE` (including partial and expression unique
   indexes), foreign keys with deliberate `ON DELETE` behaviour, exclusion constraints, and triggers
   for rules that span tables. Test them.
5. Choose data types and keys deliberately: `TIMESTAMPTZ`, `NUMERIC` for money, ranges, `JSONB`;
   natural vs surrogate keys; identity vs UUIDv4 vs UUIDv7.
6. Decide when to denormalise, and model history (snapshots, effective dating, slowly changing
   dimensions).
7. Plan and run a **zero-downtime migration** on a large table: lock timeouts, expand and contract,
   batched backfills, `NOT VALID` constraints and `CREATE INDEX CONCURRENTLY`.
8. Design a star schema (facts, dimensions, grain) and explain OLTP vs OLAP.

## Time budget

Roughly 10 to 12 hours in total. A suggested split:

- Reading `01-concepts.md`: 3 hours (Parts 1 and 2, then Parts 3 and 4, then Parts 5 to 7)
- Videos from `02-resources.md`: 60 to 90 minutes
- Exercises 1 to 7: 5 hours
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- Weeks 01 to 04 completed. Exercise 2 uses `DISTINCT ON` or `ROW_NUMBER` (Week 04) for survivorship
  rules, and Exercise 7 reproduces revenue numbers from Weeks 02 and 04.
- The SQL Lab running **with this week's data**: `legacy_orders` was added to the ShopSphere scripts for
  Week 05. Rebuild the lab with `.\lab.ps1 up` (`./lab.sh up`) so the learner role gets permission to
  create schemas and extensions, then click **Reset database** once (or `.\lab.ps1 reset`).
  `SELECT COUNT(*) FROM legacy_orders;` must return `17`. See [../lab/README.md](../lab/README.md).

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | Modelling, normal forms, constraints, types and keys, history, safe migrations, OLTP vs OLAP. |
| [02-resources.md](02-resources.md) | Verified video lectures, documentation, articles and books. |
| [03-cheatsheet.md](03-cheatsheet.md) | Normal forms, constraint syntax, migration recipes and dialect differences. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Concept checks, prediction puzzles and design-judgement questions with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels, including design rounds. |
| [exercises/](exercises/) | Seven exercises, from spotting anomalies to a star schema. |
| [solutions/](solutions/) | Runnable solutions (with acceptance tests) and explanations. |

## Suggested order

1. Read Part 1 of `01-concepts.md` (sections 1 to 4), then do Exercise 1.
2. Read Part 2 (normal forms), then do Exercise 2.
3. Read Part 3 (constraints), then do Exercises 3 and 4.
4. Read Parts 4 and 5 (types, keys, denormalisation, history), then do Exercise 5.
5. Read Part 6 (safe migrations), then do Exercise 6.
6. Read Part 7, then do Exercise 7.
7. Compare against `solutions/`, then self-test with `04-conceptual-practice.md` and
   `interview-questions.md`.

## How this week is graded

Design work cannot be checked by comparing one query's result, so this week mixes two kinds of task:

- **Auto-checked queries** (23 tasks): finding anomalies, producing the rows that load each normalised
  table, reading the system catalog, pre-flight checks before a migration, and the star schema's load
  queries. Check them in the lab as usual.
- **Design tasks with acceptance criteria**: each lists statements your schema must accept or reject.
  The solutions turn these into executable tests with two helper functions, `testing.expect_error` and
  `testing.expect_success`, which you can reuse for your own schemas.

## Completion checklist

Tick these off honestly before moving to Week 06.

- [ ] I can name the update, insert and delete anomalies and point to each one in `legacy_orders`.
- [ ] I can find functional-dependency violations with `GROUP BY ... HAVING COUNT(DISTINCT ...) > 1`,
      and I know why the data can never prove a dependency.
- [ ] I can normalise a table to 3NF and explain whether the result is also BCNF.
- [ ] My `legacy_clean` schema reproduces every legacy line exactly (the `EXCEPT` check returns 0 rows).
- [ ] I can enforce "at most one", "case-insensitive unique" and "no overlapping periods" in the database.
- [ ] I can justify an `ON DELETE` choice for every foreign key I write, and I index foreign key columns.
- [ ] I use `TIMESTAMPTZ` for instants, `NUMERIC` for money, and half-open ranges for periods.
- [ ] I can explain the lock queue problem and why every migration starts with `SET lock_timeout`.
- [ ] I can add a `NOT NULL` column to a huge table without downtime, step by step.
- [ ] My star schema reproduces the revenue numbers from Weeks 02 and 04.
- [ ] I can answer every Level 1 question in `interview-questions.md` out loud, without notes.

## Common traps this week

- Grouping by a raw, unnormalised key (case-variant emails) and undercounting conflicts.
- Choosing each column's survivor independently, creating combinations that never existed.
- `phone1`, `phone2`, `phone3` columns as a "fix" for a packed list.
- A surrogate primary key with no `UNIQUE` on the natural key.
- `UNIQUE (doctor_id, starts_at)` instead of an exclusion constraint for "no overlaps".
- Closed (`[]`) ranges for time slots, so back-to-back bookings collide.
- `ON DELETE CASCADE` on financial or medical records.
- Schema changes on large tables with no `lock_timeout`, no batching, or a plain `CREATE INDEX`.
- `TO_CHAR(d, 'Month')` (padded) where `'FMMonth'` was needed.

---

Previous: [Week 04 - Window Functions and Analytics](../week-04-window-functions-and-analytics/README.md) |
Up: [Course index](../index/README.md) |
Next: [Week 06 - Indexing and Query Optimisation](../week-06-indexing-and-query-optimization/README.md)

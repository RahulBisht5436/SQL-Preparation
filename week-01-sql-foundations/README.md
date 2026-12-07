# Week 01 - SQL Foundations

> From "I have never written a query" to "I can retrieve, filter, sort and safely change data, and I
> understand why NULL behaves the way it does."

## Who this week is for

Absolute beginners, and anyone self-taught who has written SQL by copying examples. If you already
write queries daily, skim `01-concepts.md` from section 7 (NULL) onwards, do Exercise 6, and go straight
to the Level 2 and Level 3 interview questions. Most experienced developers still get at least one of
the NULL questions wrong.

## Learning outcomes

By the end of this week you should be able to:

1. Explain what a relational database is and what "SQL is declarative" means, using the restaurant
   analogy and then the planner/executor description.
2. Name the five SQL sub-languages (DQL, DML, DDL, DCL, TCL) and give an example statement of each.
3. Recite the **logical evaluation order** of a query and use it to explain alias errors and
   non-deterministic `LIMIT` results.
4. Write `SELECT` queries with expressions, aliases, `DISTINCT`, `WHERE`, `ORDER BY` and `LIMIT`.
5. Use three-valued logic correctly: `IS NULL`, `COALESCE`, `NULLIF`, `IS DISTINCT FROM`, and predict
   when NULL rows disappear from a result.
6. Filter timestamp columns with half-open ranges, and explain why `BETWEEN` is wrong for them.
7. Choose sensible data types (`NUMERIC` for money, `TIMESTAMPTZ` for events) and justify the choice.
8. Create a table with constraints, and insert, update and delete rows inside a transaction you can roll
   back.

## Time budget

Roughly 7 to 9 hours in total. A suggested split:

- Reading `01-concepts.md`: 2 hours
- One beginner video from `02-resources.md`: 30 to 60 minutes
- Exercises 1 to 6: 3 to 4 hours
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- The SQL Lab running locally (`.\lab.ps1 up`, then http://localhost:8080). It gives you the ShopSphere
  database, a SQL editor and automatic answer checking. Setup takes about 5 minutes:
  [../index/getting-started.md](../index/getting-started.md).
- A SQL client: `psql` (comes with the Docker setup), DBeaver, pgAdmin, or the VS Code PostgreSQL
  extension.
- No prior SQL or programming experience is required.

Verify your setup before starting:

```sql
SELECT COUNT(*) FROM orders;   -- expect 30
```

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | The study material. Plain English first, then the technical and senior-level layer. |
| [02-resources.md](02-resources.md) | Verified video lectures, official documentation and practice sites. |
| [03-cheatsheet.md](03-cheatsheet.md) | Every piece of syntax introduced this week, plus dialect differences. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Conceptual questions and output-prediction puzzles, with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels: junior/mid, senior, staff/architect. |
| [exercises/](exercises/) | Six hands-on query exercises with expected results for self-checking. |
| [solutions/](solutions/) | Runnable solution SQL plus an explanation of the reasoning for each exercise. |

## Suggested order

1. Read `01-concepts.md` sections 1 to 6 (what SQL is, the evaluation order, `SELECT` and `WHERE`).
2. Do Exercises 1 and 2. Typing queries makes the rest of the reading concrete.
3. Read sections 7 to 11 (NULL, sorting, functions, data types, changing data).
4. Do Exercises 3, 4 and 5.
5. Read section 12 (what happens inside the database) and section 13 (pitfalls).
6. Do Exercise 6, then compare everything against `solutions/`.
7. Self-test with `04-conceptual-practice.md` and `interview-questions.md`.

## Completion checklist

Tick these off honestly before moving to Week 02.

- [ ] I can explain why `WHERE annual_salary > 100` fails when `annual_salary` is a `SELECT` alias.
- [ ] I can predict, without running it, how many rows `WHERE city <> 'Mumbai'` returns when some cities
      are NULL.
- [ ] I always use half-open ranges for timestamp filters.
- [ ] I add a unique tie-breaker whenever I combine `ORDER BY` with `LIMIT`.
- [ ] I know the difference between `'single'` and `"double"` quotes.
- [ ] I have run an `UPDATE` inside `BEGIN ... ROLLBACK` and confirmed nothing changed.
- [ ] I can explain `DELETE` vs `TRUNCATE` vs `DROP`.
- [ ] I can answer every Level 1 question in `interview-questions.md` out loud, without notes.

## Common traps this week

- `WHERE column = NULL`: valid syntax, never true. Use `IS NULL`.
- Mixing `AND` and `OR` without parentheses.
- `BETWEEN` on timestamps, which silently drops most of the last day.
- Integer division turning ratios into 0.
- Trusting the "natural" order of rows without `ORDER BY`.
- Running `UPDATE` or `DELETE` without first running the same `WHERE` as a `SELECT`.

---

Up: [Course index](../index/README.md) | Next: [Week 02 - Aggregations and Joins](../week-02-aggregations-and-joins/README.md)

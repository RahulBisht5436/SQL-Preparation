# Week 02 - Aggregations and Joins

> From "I can query one table" to "I can combine tables and produce a summary report whose numbers I
> can defend."

## Who this week is for

Anyone who has finished Week 01. If you already write joins daily, skim `01-concepts.md` sections 8, 10
and 12, then do Exercises 5 and 6 without looking at the hints. The fan-out trap (Exercise 5) catches
experienced engineers regularly.

## Learning outcomes

By the end of this week you should be able to:

1. Use `COUNT`, `SUM`, `AVG`, `MIN`, `MAX` and `STRING_AGG`, and predict exactly how each treats NULLs
   and empty inputs.
2. Write conditional aggregates with `FILTER` and with portable `CASE` expressions.
3. Group by columns and expressions (such as months), and explain the "must appear in GROUP BY" rule.
4. Choose correctly between `WHERE` and `HAVING`, and justify it with the evaluation order.
5. Explain a join as a filtered Cartesian product, and pick the right join type: inner, left, full, cross
   and self.
6. Write anti-joins, and avoid the "filter in `WHERE` turns a `LEFT JOIN` into an `INNER JOIN`" bug.
7. **Identify the grain of a query**, spot the fan-out trap, and fix it by pre-aggregating.
8. Describe nested-loop, hash and merge joins, and when the planner picks each.

## Time budget

Roughly 8 to 10 hours in total. A suggested split:

- Reading `01-concepts.md`: 2 to 2.5 hours (Part 1 and Part 2 can be split across two days)
- Videos from `02-resources.md`: 45 to 90 minutes
- Exercises 1 to 6: 4 hours
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- Week 01 completed, especially NULL handling (Exercise 3). Most of this week's traps are NULL traps in
  disguise.
- The SQL Lab running, with a fresh load if you changed data in Week 01: click **Reset database** in
  the lab, or run `.\lab.ps1 reset` (`./lab.sh reset`). See [../lab/README.md](../lab/README.md).
- Keep the ER diagram in [../datasets/README.md](../datasets/README.md) open while you work. You need
  to know which relationships are one-to-many.

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | Aggregation and joins, from plain English to execution algorithms. |
| [02-resources.md](02-resources.md) | Verified video lectures, documentation and articles. |
| [03-cheatsheet.md](03-cheatsheet.md) | Aggregate and join syntax, patterns and dialect differences. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Prediction puzzles and concept checks with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels. |
| [exercises/](exercises/) | Six exercises, ending with a fan-out debugging task and a mini-capstone. |
| [solutions/](solutions/) | Runnable solutions and explanations. |

## Suggested order

1. Read Part 1 of `01-concepts.md` (sections 1 to 4: aggregation).
2. Do Exercises 1 and 2.
3. Read Part 2, sections 5 to 9 (join types).
4. Do Exercises 3 and 4.
5. Read section 10 (**cardinality and fan-out**) slowly, then do Exercise 5.
6. Read sections 11 and 12, then do Exercise 6.
7. Compare against `solutions/`, then self-test with `04-conceptual-practice.md` and
   `interview-questions.md`.

## Completion checklist

Tick these off honestly before moving to Week 03.

- [ ] I can explain why `COUNT(*)` returns 1 for a customer with no orders in a `LEFT JOIN`, and fix it.
- [ ] I know which aggregates return NULL over zero rows, and I wrap them where 0 is the right answer.
- [ ] I can say, for any query I write, what one row represents (its grain).
- [ ] I can explain the fan-out trap with a concrete example, and fix it without `DISTINCT`.
- [ ] I put conditions on the optional table of a `LEFT JOIN` in `ON`, not `WHERE`.
- [ ] I can build a complete grid with `CROSS JOIN` and attach facts to it with a `LEFT JOIN`.
- [ ] My category revenue in Exercise 6.2 adds up exactly to the total revenue from Exercise 1.4.
- [ ] I can answer every Level 1 question in `interview-questions.md` out loud, without notes.

## Common traps this week

- `COUNT(*)` instead of `COUNT(child.id)` after a `LEFT JOIN`.
- `WHERE right_table.col = ...` after a `LEFT JOIN`.
- An `INNER JOIN` to a nullable foreign key (online orders have no rep; one product has no category)
  silently dropping rows.
- Summing across two independent one-to-many joins (fan-out).
- "Fixing" fan-out with `DISTINCT`, which hides the problem and breaks sums.
- Expecting `GROUP BY` to produce rows for months or categories that have no data.

---

Previous: [Week 01 - SQL Foundations](../week-01-sql-foundations/README.md) |
Up: [Course index](../index/README.md) |
Next: [Week 03 - Subqueries, CTEs and Set Operations](../week-03-subqueries-ctes-and-set-operations/README.md)

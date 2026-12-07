# Week 03 - Subqueries, CTEs and Set Operations

> From "one query, one level" to "I can break any problem into named steps, and I know which form of
> subquery is correct and which is a trap."

## Who this week is for

Anyone who has finished Week 02. If you already use CTEs at work, skim `01-concepts.md` sections 1 to 9,
then read sections 5 (the `NOT IN` trap), 11 (how recursion executes) and 14 to 15 (what the optimizer
does), and go straight to Exercises 3, 5 and 7.

## Learning outcomes

By the end of this week you should be able to:

1. Write scalar, list, table (derived) and correlated subqueries, and say which kind each one is.
2. Choose correctly between `IN`, `EXISTS` and joins, and explain the **`NOT IN` NULL trap**.
3. Structure complex queries as readable pipelines with CTEs, with a stated grain for every step.
4. Walk hierarchies of unknown depth with **recursive CTEs** (the org chart, the category tree), and
   protect them against cycles.
5. Combine and compare result sets with `UNION`, `UNION ALL`, `INTERSECT` and `EXCEPT`, and use `EXCEPT`
   to test a refactor.
6. Use `LATERAL` joins for "top N per group" and "Nth row per group".
7. Explain how PostgreSQL treats subqueries and CTEs: semi-joins, anti-joins, `SubPlan`s, and CTE
   inlining versus materialisation.

## Time budget

Roughly 8 to 10 hours in total. A suggested split:

- Reading `01-concepts.md`: 2 to 2.5 hours (Parts 1 and 2 on one day, Parts 3 to 7 on another)
- Videos from `02-resources.md`: 60 to 90 minutes
- Exercises 1 to 7: 4 hours
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- Week 02 completed, especially the grain and fan-out ideas (Exercise 5) and the customer summary
  (Exercise 6.3), which you will rebuild as a CTE pipeline.
- The SQL Lab running, ideally with a fresh load: click **Reset database** in the lab, or run
  `.\lab.ps1 reset` (`./lab.sh reset`). See [../lab/README.md](../lab/README.md).
- The ER diagram in [../datasets/README.md](../datasets/README.md). This week you need the two
  self-referencing relationships: `employees.manager_id` and `categories.parent_category_id`, plus
  `customers.referred_by_customer_id`.

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | Subqueries, CTEs, recursion, set operations and `LATERAL`, from plain English to optimizer behaviour. |
| [02-resources.md](02-resources.md) | Verified video lectures, documentation and articles. |
| [03-cheatsheet.md](03-cheatsheet.md) | Syntax, patterns, `EXPLAIN` nodes and dialect differences. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Prediction puzzles and concept checks with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels. |
| [exercises/](exercises/) | Seven exercises, ending with a first-and-second-order cohort analysis. |
| [solutions/](solutions/) | Runnable solutions and explanations. |

## Suggested order

1. Read Part 1 of `01-concepts.md` (sections 1 to 6: subqueries).
2. Do Exercises 1 and 2.
3. Read section 5 again, slowly, then do Exercise 3 (the `NOT IN` trap).
4. Read Part 2 (CTEs), then do Exercise 4.
5. Read Part 3 (recursive CTEs), then do Exercise 5.
6. Read Parts 4 and 5 (set operations and `LATERAL`), then do Exercises 6 and 7.
7. Read Parts 6 and 7 (optimizer and senior perspective).
8. Compare against `solutions/`, then self-test with `04-conceptual-practice.md` and
   `interview-questions.md`.

## Completion checklist

Tick these off honestly before moving to Week 04.

- [ ] I can say whether a subquery is scalar, list or table, and whether it is correlated.
- [ ] I can explain why `NOT IN` returns nothing when the list contains NULL, using TRUE, FALSE and
      UNKNOWN, and I default to `NOT EXISTS`.
- [ ] I know what a scalar subquery returns for zero rows (NULL) and for two rows (an error).
- [ ] I can rewrite a nested query as a CTE pipeline and test each step on its own.
- [ ] I can write a recursive CTE from memory, walking a hierarchy both down and up, and explain how
      it terminates.
- [ ] I use `UNION ALL` by default and can explain when `UNION` is needed.
- [ ] I can compare two queries' results with `EXCEPT` in both directions.
- [ ] I can explain whether a CTE is an optimisation fence in PostgreSQL 17, and why the answer differs
      by database.
- [ ] I can answer every Level 1 question in `interview-questions.md` out loud, without notes.

## Common traps this week

- `NOT IN` against a nullable column (`manager_id`, `department_id`, `referred_by_customer_id`).
- A scalar subquery that returns more than one row once the data changes.
- Forgetting the correlation in a correlated subquery, or reusing the outer alias inside it.
- Using a join where a semi-join was meant, then "fixing" the duplicates with `DISTINCT`.
- No type cast in a recursive CTE's anchor (`first_name::text`).
- `UNION` silently removing legitimate duplicates.
- Reading a young cohort's low repeat rate as bad performance instead of a short observation window.

---

Previous: [Week 02 - Aggregations and Joins](../week-02-aggregations-and-joins/README.md) |
Up: [Course index](../index/README.md) |
Next: [Week 04 - Window Functions and Analytics](../week-04-window-functions-and-analytics/README.md)

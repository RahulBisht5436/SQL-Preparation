# Week 04 - Window Functions and Analytics

> From "GROUP BY collapses my rows" to "I can rank, compare, accumulate and pivot without losing detail,
> and I can solve the classic analytics interview puzzles."

## Who this week is for

Anyone who has finished Week 03. If you already use `ROW_NUMBER()` regularly, skim Parts 1 and 2 of
`01-concepts.md`, read Part 3 (frames) carefully, and start with Exercises 4, 5 and 7. Frames and
determinism are where experienced engineers most often slip.

## Learning outcomes

By the end of this week you should be able to:

1. Explain how a window function differs from an aggregate: it computes over related rows **without
   collapsing them**, and runs after `WHERE`, `GROUP BY` and `HAVING`.
2. Use `OVER (PARTITION BY ... ORDER BY ...)` fluently, and filter on window results correctly.
3. Choose between `ROW_NUMBER`, `RANK`, `DENSE_RANK` and `NTILE` when there are ties, and make results
   deterministic.
4. Compare rows with `LAG` / `LEAD`, and use `FIRST_VALUE` / `LAST_VALUE` with the right frame.
5. Compute running totals, moving averages and percent-of-total, and explain the default frame and
   `ROWS` vs `RANGE` vs `GROUPS`.
6. Solve top-N-per-group, deduplication, Nth-highest, gaps-and-islands and sessionisation problems.
7. Pivot with conditional aggregation and produce subtotals with `ROLLUP`, `CUBE`, `GROUPING SETS` and
   `GROUPING()`.
8. Explain how window functions are executed (sorts and `WindowAgg`) and when to precompute analytics.

## Time budget

Roughly 9 to 11 hours in total. A suggested split:

- Reading `01-concepts.md`: 2.5 hours (Parts 1 to 3 on one day, Parts 4 to 7 on another)
- Videos from `02-resources.md`: 60 to 90 minutes
- Exercises 1 to 7: 4.5 hours
- Conceptual practice and interview questions: 90 minutes

## Prerequisites

- Week 03 completed. You will use CTEs constantly (to filter on window results), and several exercises
  revisit Week 03 problems so you can compare the two approaches.
- The calendar technique from Week 02 Exercise 6 and Week 03 Exercise 5.7: `LAG` and moving averages
  are only correct over a complete series of periods.
- The SQL Lab running, ideally with a fresh load: click **Reset database** in the lab, or run
  `.\lab.ps1 reset` (`./lab.sh reset`). See [../lab/README.md](../lab/README.md).

## Files in this folder

| File | What it is for |
| --- | --- |
| [01-concepts.md](01-concepts.md) | Window functions, frames, analytics patterns and subtotals, from plain English to execution. |
| [02-resources.md](02-resources.md) | Verified video lectures, documentation and articles. |
| [03-cheatsheet.md](03-cheatsheet.md) | Syntax, frames, patterns, `EXPLAIN` nodes and dialect differences. |
| [04-conceptual-practice.md](04-conceptual-practice.md) | Prediction puzzles and concept checks with hidden answers. |
| [interview-questions.md](interview-questions.md) | Interview questions at three levels. |
| [exercises/](exercises/) | Seven exercises, ending with an RFM customer segmentation. |
| [solutions/](solutions/) | Runnable solutions and explanations. |

## Suggested order

1. Read Part 1 of `01-concepts.md` (sections 1 to 3), then do Exercise 1.
2. Read Part 2 (sections 4 to 7), then do Exercises 2 and 3.
3. Read Part 3 (frames) slowly, then do Exercise 4.
4. Read Part 4 (classic patterns), then do Exercise 5.
5. Read Part 5 (pivots and subtotals), then do Exercise 6.
6. Read Parts 6 and 7, then do Exercise 7.
7. Compare against `solutions/`, then self-test with `04-conceptual-practice.md` and
   `interview-questions.md`.

## Completion checklist

Tick these off honestly before moving to Week 05.

- [ ] I can put a group-level value next to every row without `GROUP BY`, and explain where window
      functions sit in the evaluation order.
- [ ] I can say what `ROW_NUMBER`, `RANK` and `DENSE_RANK` return on ties, and I always add a unique
      tie-breaker when it matters.
- [ ] I filter on window results in an outer query, never in `WHERE`.
- [ ] I know the default frame with and without `ORDER BY`, and why `LAST_VALUE` needs an explicit frame.
- [ ] I can explain the difference between `ROWS` and `RANGE` with the 48,000 salary tie.
- [ ] I build a complete calendar before using `LAG` or moving averages on periods.
- [ ] I can write top N per group, deduplication, Nth highest value and gaps and islands from memory.
- [ ] I can produce subtotals with `ROLLUP` and label them correctly with `GROUPING()`.
- [ ] My running total in Exercise 4.1 ends exactly at the total revenue from Week 02.
- [ ] I can answer every Level 1 question in `interview-questions.md` out loud, without notes.

## Common traps this week

- Window functions in `WHERE` (an error) or `GROUP BY` combined with a window over an ungrouped column.
- `ROW_NUMBER` or `NTILE` without a unique tie-breaker, giving results that change between runs.
- `LAST_VALUE` with the default frame.
- Running totals that "jump" on tied `ORDER BY` values because of the default `RANGE` frame.
- `LAG` and moving averages over data with missing periods.
- `RANK` where `DENSE_RANK` was needed for "Nth highest value".
- `COALESCE` instead of `GROUPING()` to label subtotal rows.

---

Previous: [Week 03 - Subqueries, CTEs and Set Operations](../week-03-subqueries-ctes-and-set-operations/README.md) |
Up: [Course index](../index/README.md) |
Next: [Week 05 - Database Design and Normalisation](../week-05-database-design-and-normalization/README.md)

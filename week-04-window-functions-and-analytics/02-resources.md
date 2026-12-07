# Week 04 Resources - Window Functions and Analytics

Every video link was checked against YouTube when this course was written. If a link breaks, search for
the title and channel.

## Watch first (pick one)

### 1. SQL Window Functions | Clearly Explained | PARTITION BY, ORDER BY, ROW_NUMBER, RANK, DENSE_RANK
- **Channel**: Maven Analytics
- **Link**: https://www.youtube.com/watch?v=rIcB4zMYMas
- **Level**: Beginner
- **Why**: A clear visual introduction to what a window is, how `PARTITION BY` and `ORDER BY` work, and
  how the ranking functions differ. Matches Parts 1 and 2 of the concepts file.

### 2. SQL Window Functions in 10 Minutes
- **Channel**: Colt Steele
- **Link**: https://www.youtube.com/watch?v=y1KCM8vbYe4
- **Level**: Beginner
- **Why**: The shortest good overview. Watch it if you want the idea quickly before reading.

## Then: the full toolkit (both parts)

### 3. SQL Window Function | How to write SQL Query using RANK, DENSE RANK, LEAD/LAG
- **Channel**: techTFQ
- **Link**: https://www.youtube.com/watch?v=Ww71knvhQ-s
- **Level**: Intermediate
- **Why**: Works through `ROW_NUMBER`, `RANK`, `DENSE_RANK`, `LAG` and `LEAD` with practical queries, such
  as top N per group and comparing with the previous row. Watch before Exercises 2 and 3.

### 4. SQL Window Function | How to write SQL Query using Frame Clause, CUME_DIST
- **Channel**: techTFQ
- **Link**: https://www.youtube.com/watch?v=zAmJPdZu8Rg
- **Level**: Intermediate to advanced
- **Why**: Part 2 of the series: `FIRST_VALUE`, `LAST_VALUE`, `NTH_VALUE`, `NTILE`, `CUME_DIST`,
  `PERCENT_RANK` and, most importantly, **frame clauses**. It explains the `LAST_VALUE` surprise. Watch
  before Exercise 4.

## The main course

**SQL Full Course (30 Hours) - Data with Baraa** (https://www.youtube.com/watch?v=SSKVgrwhzus) has a long
section on window functions (aggregate, ranking and value functions, with frames). If you have been
following it, continue there.

## Official documentation

| Topic | Link |
| --- | --- |
| Tutorial: window functions (start here) | https://www.postgresql.org/docs/current/tutorial-window.html |
| Window function list (`ROW_NUMBER`, `LAG`, `NTILE`, ...) | https://www.postgresql.org/docs/current/functions-window.html |
| Window call syntax, frames, `ROWS` / `RANGE` / `GROUPS`, `EXCLUDE` | https://www.postgresql.org/docs/current/sql-expressions.html#SYNTAX-WINDOW-FUNCTIONS |
| The `WINDOW` clause (named windows) | https://www.postgresql.org/docs/current/sql-select.html#SQL-WINDOW |
| `GROUPING SETS`, `CUBE`, `ROLLUP` | https://www.postgresql.org/docs/current/queries-table-expressions.html#QUERIES-GROUPING-SETS |
| Ordered-set aggregates (`PERCENTILE_CONT`, `MODE`) | https://www.postgresql.org/docs/current/functions-aggregate.html#FUNCTIONS-ORDEREDSET-TABLE |

## Articles worth reading

- **Use The Index, Luke: Window Functions** (Markus Winand):
  https://use-the-index-luke.com/sql/partial-results/window-functions
  How window functions interact with indexes and sorting. Short and directly relevant to Part 6.
- **Window Functions for Data Analysis with Postgres** (Crunchy Data):
  https://www.crunchydata.com/blog/window-functions-for-data-analysis-with-postgres
  Practical analytics examples in PostgreSQL: running totals, moving averages, ranking.
- **Modern SQL: FILTER** (Markus Winand): https://modern-sql.com/feature/filter
  The `FILTER` clause used for pivots in Exercise 6, its support across databases, and the `CASE`
  fallback.
- **SQL Window Functions Cheat Sheet** (LearnSQL.com):
  https://learnsql.com/blog/sql-window-functions-cheat-sheet/
  A printable two-page summary to keep next to you this week.

## Practice platforms

| Platform | Link | What to do this week |
| --- | --- | --- |
| Window Functions (interactive) | https://www.windowfunctions.com/ | All exercises; built specifically to teach window functions |
| SQLZoo | https://sqlzoo.net/wiki/Window_functions | The "Window functions" tutorial |
| Mode SQL Tutorial | https://mode.com/sql-tutorial/sql-window-functions | Read-and-try lessons on window functions |
| DataLemur | https://datalemur.com/sql-tutorial/sql-window-functions | Tutorial, then medium-level interview questions using window functions |
| LeetCode SQL 50 | https://leetcode.com/studyplan/top-sql-50/ | The advanced sections; many problems there are easiest with window functions |

## How much of this to actually consume

1. One introduction (Maven Analytics or Colt Steele).
2. Both techTFQ videos: the second one, on frames, is the one most people skip and later regret.
3. The PostgreSQL window function tutorial (15 minutes).
4. After the exercises: all of windowfunctions.com, then DataLemur's medium window-function questions.

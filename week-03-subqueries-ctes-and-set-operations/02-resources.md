# Week 03 Resources - Subqueries, CTEs and Set Operations

Every video link was checked against YouTube when this course was written. If a link breaks, search for
the title and channel.

## Watch first: subqueries (pick one)

### 1. Subquery in SQL | Correlated Subquery + Complete SQL Subqueries Tutorial
- **Channel**: techTFQ
- **Link**: https://www.youtube.com/watch?v=nJIEIzF7tDw
- **Level**: Beginner to intermediate
- **Why**: Covers scalar, multi-row and correlated subqueries, and where each may appear, with worked
  examples. Maps directly onto sections 1 to 4 of the concepts file.

### 2. Advanced SQL Tutorial | Subqueries
- **Channel**: Alex The Analyst
- **Link**: https://www.youtube.com/watch?v=m1KcNV-Zhmc
- **Level**: Beginner
- **Why**: Short and practical: subqueries in `SELECT`, `FROM` and `WHERE`. Good if you prefer a quicker
  overview.

## Then: CTEs and recursion

### 3. SQL WITH Clause | How to write SQL Queries using WITH Clause | SQL CTE
- **Channel**: techTFQ
- **Link**: https://www.youtube.com/watch?v=QNfnuK-1YYY
- **Level**: Intermediate
- **Why**: Shows how a nested query becomes a readable CTE pipeline, and when a CTE helps. Watch before
  Exercise 4.

### 4. Advanced SQL Tutorial | CTE (Common Table Expression)
- **Channel**: Alex The Analyst
- **Link**: https://www.youtube.com/watch?v=K1WeoKxLZ5o
- **Level**: Beginner
- **Why**: A short alternative to video 3.

### 5. Recursive SQL Queries Tutorial | Learn to write SQL Queries using Recursion
- **Channel**: techTFQ
- **Link**: https://www.youtube.com/watch?v=7hZYh9qXxe4
- **Level**: Intermediate
- **Why**: Walks through anchor, recursive member and termination with an employee hierarchy, which is
  exactly the shape of Exercise 5.

## The main course

If you are following one of the long courses from Week 01, watch its sections on subqueries, CTEs and
set operations. **SQL Full Course (30 Hours) - Data with Baraa**
(https://www.youtube.com/watch?v=SSKVgrwhzus) has particularly thorough chapters on subqueries, CTEs
(including recursive CTEs) and set operators.

## Official documentation

| Topic | Link |
| --- | --- |
| `WITH` queries: CTEs, recursion, data-modifying CTEs | https://www.postgresql.org/docs/current/queries-with.html |
| Recursive queries, `SEARCH` and `CYCLE` | https://www.postgresql.org/docs/current/queries-with.html#QUERIES-WITH-RECURSIVE |
| CTE materialisation (`MATERIALIZED` / `NOT MATERIALIZED`) | https://www.postgresql.org/docs/current/queries-with.html#QUERIES-WITH-CTE-MATERIALIZATION |
| Subquery expressions: `EXISTS`, `IN`, `NOT IN`, `ANY`, `ALL` | https://www.postgresql.org/docs/current/functions-subquery.html |
| `LATERAL` subqueries | https://www.postgresql.org/docs/current/queries-table-expressions.html#QUERIES-LATERAL |
| `UNION`, `INTERSECT`, `EXCEPT` | https://www.postgresql.org/docs/current/queries-union.html |

## Articles worth reading

- **Don't Do This** (PostgreSQL wiki): https://wiki.postgresql.org/wiki/Don%27t_Do_This
  A list of common PostgreSQL mistakes maintained by the community. Read the "Don't use NOT IN" section
  after Exercise 3, then skim the rest; several items come up again in later weeks.
- **NOT IN vs. NOT EXISTS vs. LEFT JOIN / IS NULL: PostgreSQL** (Explain Extended):
  https://explainextended.com/2009/09/16/not-in-vs-not-exists-vs-left-join-is-null-postgresql/
  Compares the three anti-join forms for correctness and execution plans. Old, but the reasoning still
  holds.
- **Modern SQL: WITH** (Markus Winand): https://modern-sql.com/feature/with
  What the standard says about CTEs, how databases differ, and the history of CTEs as optimisation fences.
- **DataLemur: SQL CTE vs. Subquery**: https://datalemur.com/sql-tutorial/sql-cte-subquery
  Interview-oriented comparison with practice problems.

## Practice platforms

| Platform | Link | What to do this week |
| --- | --- | --- |
| SQLZoo | https://sqlzoo.net/wiki/SELECT_within_SELECT_Tutorial | "SELECT within SELECT" tutorial, then the "Nested SELECT" quiz |
| PostgreSQL Exercises | https://pgexercises.com/ | The "Joins and Subqueries" section, then the "Recursive" section |
| LeetCode SQL 50 | https://leetcode.com/studyplan/top-sql-50/ | The "Subqueries" section |
| DataLemur | https://datalemur.com/ | Medium-level questions tagged CTE or subquery |

## How much of this to actually consume

1. One subquery video (techTFQ, video 1).
2. The techTFQ `WITH` clause video and the recursive queries video.
3. The "Don't use NOT IN" section of the PostgreSQL wiki.
4. After the exercises: the "Recursive" section of PostgreSQL Exercises and the "Subqueries" section of
   LeetCode SQL 50.

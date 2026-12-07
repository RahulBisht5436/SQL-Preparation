# Week 02 Resources - Aggregations and Joins

Every video link was checked against YouTube when this course was written. If a link breaks, search for
the title and channel.

## Watch first: joins (pick one)

### 1. SQL Joins Explained
- **Channel**: Socratica
- **Link**: https://www.youtube.com/watch?v=9yeOJ0ZMUYw
- **Level**: Beginner
- **Why**: Short, precise and well produced. Covers inner, left, right and full joins with clear
  visuals. The best ten-minute introduction available.

### 2. SQL Joins Tutorial for Beginners - Inner Join, Left Join, Right Join, Full Outer Join
- **Channel**: Joey Blue
- **Link**: https://www.youtube.com/watch?v=2HVMiPPuPIM
- **Level**: Beginner
- **Why**: Slower and more hands-on, building each join type step by step on real tables. Good if the
  Socratica video felt too fast.

## The main course: go back to the course you chose in Week 01

Each of the long courses from Week 01 covers aggregation and joins. Continue with the one you picked, and
watch its sections on `GROUP BY`, `HAVING`, aggregate functions and joins:

| Course | Link |
| --- | --- |
| Learn PostgreSQL - freeCodeCamp (Amigoscode) | https://www.youtube.com/watch?v=qw--VYLpxG4 |
| SQL Tutorial - Full Database Course - freeCodeCamp (Mike Dane) | https://www.youtube.com/watch?v=HXV3zeQKqGY |
| SQL Course for Beginners - Programming with Mosh | https://www.youtube.com/watch?v=7S_tz1z_5bA |
| Learn SQL Beginner to Advanced in Under 4 Hours - Alex The Analyst | https://www.youtube.com/watch?v=OT1RErkfLNQ |
| SQL Full Course (30 Hours) - Data with Baraa | https://www.youtube.com/watch?v=SSKVgrwhzus |

Data with Baraa's course is especially strong on joins: it has dedicated sections on every join type,
including anti-joins, with animated row-by-row explanations.

## For the senior-level sections

- **Secret To Optimizing SQL Queries - Understand The SQL Execution Order** - ByteByteGo -
  https://www.youtube.com/watch?v=BHwzDmr6d7s
  Rewatch it now that `GROUP BY` and `HAVING` are in play.
- **01 - Course Introduction & Relational Model (CMU Database Systems, Fall 2019)** - CMU Database Group -
  https://www.youtube.com/watch?v=oeYBdghaIjc
  The first lecture of Andy Pavlo's university course. It explains the relational model and relational
  algebra (selection, projection, join), which is the theory underneath this week. The full course
  playlist covers join algorithms in depth; see https://15445.courses.cs.cmu.edu/ for the current
  semester's lectures.

## Official documentation

| Topic | Link |
| --- | --- |
| Aggregate functions (full list) | https://www.postgresql.org/docs/current/functions-aggregate.html |
| Aggregate expressions, `FILTER`, `DISTINCT`, `ORDER BY` inside aggregates | https://www.postgresql.org/docs/current/sql-expressions.html#SYNTAX-AGGREGATES |
| `GROUP BY` and `HAVING` (tutorial) | https://www.postgresql.org/docs/current/tutorial-agg.html |
| Joins (tutorial) | https://www.postgresql.org/docs/current/tutorial-join.html |
| Table expressions: every join type, formally | https://www.postgresql.org/docs/current/queries-table-expressions.html |
| How the planner uses statistics | https://www.postgresql.org/docs/current/planner-stats.html |
| Using `EXPLAIN` | https://www.postgresql.org/docs/current/using-explain.html |

## Articles worth reading

- **Say NO to Venn Diagrams When Explaining JOINs** (Lukas Eder, jOOQ blog):
  https://blog.jooq.org/say-no-to-venn-diagrams-when-explaining-joins/
  Why the circles mislead, and a better mental model. Directly supports section 6 of the concepts file.
- **A Visual Explanation of SQL Joins** (Jeff Atwood, Coding Horror):
  https://blog.codinghorror.com/a-visual-explanation-of-sql-joins/
  The famous Venn-diagram article. Read it *after* the jOOQ article and decide for yourself where the
  analogy holds and where it breaks.
- **Use The Index, Luke: The Join Operation** (Markus Winand):
  https://use-the-index-luke.com/sql/join
  Nested loops, hash joins and merge joins explained with indexing in mind. Written for developers and
  free online. Preview for Week 06.

## Practice platforms

| Platform | Link | What to do this week |
| --- | --- | --- |
| SQLBolt | https://sqlbolt.com/ | Lessons 6 to 12 (joins, NULLs, expressions, aggregates) |
| SQLZoo | https://sqlzoo.net/ | "SUM and COUNT", "JOIN", "More JOIN" and "Using NULL" |
| PostgreSQL Exercises | https://pgexercises.com/ | The "Joins and Subqueries" and "Aggregation" sections |
| LeetCode SQL 50 | https://leetcode.com/studyplan/top-sql-50/ | The "Basic Joins" and "Basic Aggregate Functions" sections |
| DataLemur | https://datalemur.com/ | Easy-level SQL interview questions from real companies |

## How much of this to actually consume

1. One join video (Socratica, about 10 minutes).
2. The `GROUP BY` and join sections of your chosen main course.
3. The jOOQ "Say NO to Venn diagrams" article.
4. After the exercises: the "Aggregation" section of PostgreSQL Exercises and the "Basic Joins" section of
   LeetCode SQL 50, for repetitions under interview-like conditions.

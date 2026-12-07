# Week 01 Resources - SQL Foundations

Every video link below was checked against YouTube when this course was written. Each entry also lists
the title and channel, so if a link ever breaks you can still find the material by searching for those
two things.

The course uses **PostgreSQL**. Many popular videos use MySQL or SQL Server. That is fine: for Week 01
material, more than 90% of the syntax is identical. Where it differs (`LIMIT` vs `TOP`, `ILIKE`, string
concatenation), [03-cheatsheet.md](03-cheatsheet.md) has a dialect table.

## Watch first (pick one or two, under 15 minutes)

### 1. SQL Explained in 100 Seconds
- **Channel**: Fireship
- **Link**: https://www.youtube.com/watch?v=zsjvFFKOm3c
- **Length**: about 2 minutes
- **Level**: Absolute beginner
- **Why**: The fastest correct overview of what SQL is: tables, queries and joins. Watch it before
  reading anything.

### 2. What is SQL? [in 4 minutes for beginners]
- **Channel**: Danielle Thé
- **Link**: https://www.youtube.com/watch?v=27axs9dO7AE
- **Length**: about 4 minutes
- **Level**: Absolute beginner, non-technical
- **Why**: Explains databases and SQL with no jargon. Good if you come from a non-programming
  background.

### 3. Secret To Optimizing SQL Queries - Understand The SQL Execution Order
- **Channel**: ByteByteGo
- **Link**: https://www.youtube.com/watch?v=BHwzDmr6d7s
- **Length**: about 5 minutes
- **Level**: Beginner to intermediate
- **Why**: An animated walkthrough of the logical evaluation order in section 4 of the concepts file.
  Rewatch it after the exercises; it will make much more sense.

## The main course (choose ONE and stick with it)

Do not try to watch all of these. Pick the one whose teaching style suits you, and watch only the parts
that cover this week's topics: `SELECT`, `WHERE`, `ORDER BY`, `LIMIT`, `DISTINCT`, NULL, functions,
`CREATE TABLE`, `INSERT`, `UPDATE`, `DELETE`.

### 4. Learn SQL In 60 Minutes
- **Channel**: Web Dev Simplified
- **Link**: https://www.youtube.com/watch?v=p3qvj9hO_Bo
- **Length**: about 1 hour
- **Level**: Beginner, developer-focused
- **Why**: Dense and fast. Good if you already program in another language and want the syntax quickly.

### 5. Learn PostgreSQL Tutorial - Full Course for Beginners
- **Channel**: freeCodeCamp.org (instructor: Amigoscode)
- **Link**: https://www.youtube.com/watch?v=qw--VYLpxG4
- **Length**: about 4 hours
- **Level**: Beginner
- **Why**: Uses **PostgreSQL** and `psql`, exactly like this course, so you see the same tools and error
  messages. The best match for this repository.

### 6. SQL Tutorial - Full Database Course for Beginners
- **Channel**: freeCodeCamp.org (instructor: Mike Dane)
- **Link**: https://www.youtube.com/watch?v=HXV3zeQKqGY
- **Length**: about 4 hours 20 minutes
- **Level**: Beginner
- **Why**: One of the most-watched SQL courses online. Calm, thorough, and strong on schema design
  basics. Uses MySQL.

### 7. SQL Course for Beginners [Full Course]
- **Channel**: Programming with Mosh
- **Link**: https://www.youtube.com/watch?v=7S_tz1z_5bA
- **Length**: about 3 hours
- **Level**: Beginner
- **Why**: Very clearly structured, with exercises after each topic. Uses MySQL.

### 8. Learn SQL Beginner to Advanced in Under 4 Hours
- **Channel**: Alex The Analyst
- **Link**: https://www.youtube.com/watch?v=OT1RErkfLNQ
- **Level**: Beginner to intermediate, analyst-focused
- **Why**: Framed around data-analysis questions rather than application development. Good if you are
  preparing for data analyst or data engineer roles. Its later sections also cover Weeks 02 to 04.

### 9. SQL Full Course for Beginners (30 Hours) - From Zero to Hero
- **Channel**: Data with Baraa
- **Link**: https://www.youtube.com/watch?v=SSKVgrwhzus
- **Level**: Beginner to advanced
- **Why**: The most complete free course available, with excellent visual explanations. Too long to
  watch in one week; use it as a reference you return to throughout the course. Uses SQL Server.

### Alternatives

- **SQL Tutorial for Beginners** - Kevin Stratvert - https://www.youtube.com/watch?v=h0nxCDiD-zg
- **SQL Full Course for free** - Bro Code - https://www.youtube.com/watch?v=5OdVJbNCSso

## For the senior-level sections

- **A Deep Dive in How Slow SELECT \* is** - Hussein Nasser - https://www.youtube.com/watch?v=wybjsKtA9hI
  Why `SELECT *` costs more than it looks: I/O, network, and lost index-only scans.
- **How to learn SQL for free | Roadmap to learning SQL** - techTFQ - https://www.youtube.com/watch?v=a-hFbr-4VQQ
  A useful outside view of how the 8 weeks of this course fit into a wider learning path.

## Official documentation (the source of truth)

| Topic | Link |
| --- | --- |
| PostgreSQL tutorial (official, short) | https://www.postgresql.org/docs/current/tutorial.html |
| `SELECT` reference | https://www.postgresql.org/docs/current/sql-select.html |
| Data types | https://www.postgresql.org/docs/current/datatype.html |
| Comparison operators, `IS DISTINCT FROM` | https://www.postgresql.org/docs/current/functions-comparison.html |
| Pattern matching (`LIKE`, `ILIKE`, regex) | https://www.postgresql.org/docs/current/functions-matching.html |
| Date and time functions | https://www.postgresql.org/docs/current/functions-datetime.html |
| `CASE`, `COALESCE`, `NULLIF` | https://www.postgresql.org/docs/current/functions-conditional.html |
| Constraints | https://www.postgresql.org/docs/current/ddl-constraints.html |
| `CREATE TABLE` | https://www.postgresql.org/docs/current/sql-createtable.html |

## Deeper reading (senior perspective)

- **A Beginner's Guide to the True Order of SQL Operations** (Lukas Eder, jOOQ blog):
  https://blog.jooq.org/a-beginners-guide-to-the-true-order-of-sql-operations/
  The definitive article on logical evaluation order, including the details this week skips.
- **Don't Do This** (PostgreSQL wiki): https://wiki.postgresql.org/wiki/Don%27t_Do_This
  A short list of common practices that are wrong, from `BETWEEN` on timestamps to `money` and `char(n)`.
  Every item is worth understanding.
- **Modern SQL** (Markus Winand): https://modern-sql.com/
  What standard SQL can do today, and which databases support each feature.

## Practice platforms

Use these after finishing this week's exercises, for extra repetitions.

| Platform | Link | Best for |
| --- | --- | --- |
| SQLBolt | https://sqlbolt.com/ | Interactive beginner lessons in the browser, no setup |
| SQLZoo | https://sqlzoo.net/ | Graded exercises on real-looking data |
| Select Star SQL | https://selectstarsql.com/ | A free interactive book built around one dataset |
| PostgreSQL Exercises | https://pgexercises.com/ | PostgreSQL-specific; the "Basic" section matches this week exactly |
| DB Fiddle | https://www.db-fiddle.com/ | Running SQL in the browser if you cannot install anything |

## How much of this to actually consume

You do not need all of it. A realistic Week 01 media diet:

1. Fireship (2 minutes) for the shape of the thing.
2. The first hour or so of the freeCodeCamp PostgreSQL course, or the Web Dev Simplified video.
3. ByteByteGo's execution-order video after Exercise 2.
4. The "Basic" section of PostgreSQL Exercises as extra practice.

Everything else is reference material for when you get stuck or want more depth.

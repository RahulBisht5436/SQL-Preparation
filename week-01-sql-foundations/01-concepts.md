# Week 01 Concepts - SQL Foundations

Each section starts in plain English and then goes deeper. If a section's technical half feels heavy
on a first read, skip ahead and come back after the exercises; it will make more sense once you have
typed a few queries.

## 1. In plain English: what a database is, and why SQL exists

Most people meet data in a spreadsheet first. A spreadsheet is fine for one person and a few thousand
rows. It falls apart when:

- **Many people edit at once.** Two people change the same cell; whose change wins?
- **The data gets big.** Ten million rows will not open, let alone filter quickly.
- **Rules matter.** Nothing stops someone typing `"N/A"` into a price column or deleting a customer who
  still has open orders.
- **Questions get complicated.** "Which customers bought a laptop last year but nothing this year?"
  turns into an afternoon of VLOOKUPs.

A **relational database** (PostgreSQL, MySQL, SQL Server, Oracle, SQLite) solves all four. It stores
data in tables, enforces rules on that data, lets thousands of users read and write safely at the same
time, and answers questions quickly, even over billions of rows.

**SQL (Structured Query Language)** is how you talk to it. You describe *what* you want and the
database works out *how* to get it.

> SQL is a declarative language for defining, querying and changing data in a relational database.
> You state the result you want; the database decides how to compute it.

### The restaurant analogy

When you order in a restaurant you say "a margherita pizza, no basil." You do not walk into the kitchen
and tell the chef which oven to use or in what order to add the toppings. SQL works the same way:

```sql
SELECT first_name, last_name
FROM   customers
WHERE  country = 'India';
```

You never said "open this file, loop over every row, compare a column, collect the matches." The
database's **query planner** (the chef) chooses the method: scan the whole table, use an index, or run
in parallel. That separation is the most important idea in SQL, and it explains why the same query can
be fast one day and slow the next: the plan changed, not the SQL. Week 06 is about reading those plans.

## 2. In plain English: tables, rows, columns and keys

| Term | Plain English | Formal name |
| --- | --- | --- |
| Table | A sheet with a fixed set of columns | Relation |
| Row | One record: one customer, one order | Tuple |
| Column | One attribute, with one data type | Attribute |
| Primary key | The column (or columns) that uniquely identifies a row | Candidate key chosen as the identifier |
| Foreign key | A column that points at a primary key in another table | Referential integrity constraint |

Open [../datasets/README.md](../datasets/README.md) and look at the diagram. `orders.customer_id` is a
**foreign key** to `customers.customer_id`. The database will refuse an order for a customer who does
not exist, and will refuse to delete a customer who still has orders. That is the database *enforcing
the truth* rather than trusting every application to get it right.

Two things beginners assume that are false:

1. **Rows have no inherent order.** A table is a *set* of rows, not a list. If you do not write
   `ORDER BY`, the database may return rows in any order, and that order can change between runs. It
   often looks stable on small tables, which makes this bug hide until production.
2. **A table is not a file you read top to bottom.** It is an abstraction. Physically the rows live in
   fixed-size pages (8 KB in PostgreSQL), and indexes let the database jump straight to the right page.

## 3. In plain English: the five sub-languages of SQL

SQL is really several small languages under one name. Interviewers like this question.

| Group | Purpose | Statements |
| --- | --- | --- |
| **DQL** - Data Query Language | Read data | `SELECT` |
| **DML** - Data Manipulation Language | Change rows | `INSERT`, `UPDATE`, `DELETE`, `MERGE` |
| **DDL** - Data Definition Language | Change structure | `CREATE`, `ALTER`, `DROP`, `TRUNCATE` |
| **DCL** - Data Control Language | Permissions | `GRANT`, `REVOKE` |
| **TCL** - Transaction Control Language | Group changes atomically | `BEGIN`, `COMMIT`, `ROLLBACK`, `SAVEPOINT` |

This week is mostly DQL, plus enough DDL, DML and TCL to create a table and change data safely.

## 4. Mental model: the order in which a query is evaluated

This is the single most useful idea of the week. You **write** a query in this order:

```sql
SELECT   DISTINCT column_list     -- 5, 6
FROM     table                    -- 1
WHERE    row_filter               -- 2
GROUP BY grouping                 -- 3   (Week 02)
HAVING   group_filter             -- 4   (Week 02)
ORDER BY sort_keys                -- 7
LIMIT    n OFFSET m;              -- 8
```

But the database **evaluates** it logically in this order:

```mermaid
graph LR
    A["1. FROM<br/>pick the table(s)"] --> B["2. WHERE<br/>filter rows"]
    B --> C["3. GROUP BY<br/>form groups"]
    C --> D["4. HAVING<br/>filter groups"]
    D --> E["5. SELECT<br/>compute columns"]
    E --> F["6. DISTINCT<br/>remove duplicates"]
    F --> G["7. ORDER BY<br/>sort"]
    G --> H["8. LIMIT / OFFSET<br/>cut"]
```

Almost every confusing beginner error is explained by this diagram:

- **"column `total` does not exist"** when you use a `SELECT` alias in `WHERE`. `WHERE` runs at step 2;
  the alias is only created at step 5.
- **Aliases work in `ORDER BY`** because it runs at step 7, after `SELECT`.
- **`LIMIT` without `ORDER BY` gives "random" rows**, because there is no step 7 to make them
  deterministic.

> **Logical vs physical order.** This is the order that defines what the query *means*. The planner is
> free to execute it physically in any order that produces the same result, for example by applying a
> `WHERE` filter while reading an index. Senior engineers keep both pictures in mind: logical order to
> reason about correctness, physical plan to reason about speed.

## 5. SELECT: choosing columns (projection)

```sql
SELECT first_name,
       last_name,
       salary,
       salary * 12                    AS annual_salary,
       first_name || ' ' || last_name AS full_name
FROM   employees;
```

- **Expressions** are allowed anywhere a column is: arithmetic, string concatenation (`||` in standard
  SQL and PostgreSQL), function calls.
- **`AS` gives a column alias**, which becomes the column header. Use `"double quotes"` only if the alias
  needs spaces or capitals: `AS "Annual Salary"`.
- **`DISTINCT`** removes duplicate *result rows*, considering every selected column together.
  `SELECT DISTINCT country, city` returns unique *pairs*, not unique countries.

### Single quotes vs double quotes

This catches everyone who comes from another language:

- `'single quotes'` are **string values**: `WHERE country = 'India'`.
- `"double quotes"` are **identifiers** (table and column names): `SELECT "first_name"`.

`WHERE country = "India"` fails in PostgreSQL with *column "India" does not exist*, because you just
referred to a column named India. (MySQL accepts double-quoted strings by default, which is why people
carry the habit around. It is non-standard.)

### Why `SELECT *` is a code smell outside exploration

It is perfect for poking at a table. In application code and views it causes real problems:

1. **It fetches columns you do not need**, which wastes I/O and network, and prevents index-only scans
   (Week 06).
2. **It breaks silently** when someone adds, removes or reorders a column, because code that reads
   columns by position now reads the wrong one.
3. **It hides intent.** A reviewer cannot tell which columns the code actually depends on.

## 6. WHERE: choosing rows (selection)

`WHERE` keeps only the rows for which the condition is **true**. Not "not false": *true*. That
distinction matters as soon as NULLs appear (section 7).

| Operator | Example | Notes |
| --- | --- | --- |
| `=`, `<>` (or `!=`), `<`, `>`, `<=`, `>=` | `salary >= 90000` | `<>` is the standard form |
| `AND`, `OR`, `NOT` | `country = 'UK' AND city = 'London'` | `AND` binds tighter than `OR` |
| `IN (...)` | `status IN ('shipped', 'delivered')` | Shorthand for several `OR`s |
| `BETWEEN a AND b` | `salary BETWEEN 50000 AND 80000` | **Inclusive on both ends** |
| `LIKE` | `email LIKE '%@gmail.com'` | `%` = any run of characters, `_` = exactly one |
| `ILIKE` | `email ILIKE '%@gmail.com'` | Case-insensitive `LIKE`, PostgreSQL only |
| `IS NULL`, `IS NOT NULL` | `city IS NULL` | The only correct way to test for NULL |

### Operator precedence: the bug that ships to production

```sql
-- Intent: Indian customers in Mumbai or Delhi
SELECT * FROM customers
WHERE country = 'India' AND city = 'Mumbai' OR city = 'Delhi';
```

`AND` binds before `OR`, so this means `(country = 'India' AND city = 'Mumbai') OR city = 'Delhi'`,
which would also return a customer in Delhi, Canada. **Rule: whenever you mix `AND` and `OR`, use
parentheses**, even when you know the precedence. The next reader may not.

### Dates and timestamps: use half-open ranges

`orders.order_date` is a `TIMESTAMP` (date and time). This looks right and is wrong:

```sql
WHERE order_date BETWEEN '2024-01-01' AND '2024-12-31'
```

`'2024-12-31'` becomes `2024-12-31 00:00:00`, so an order at `2024-12-31 23:30` is silently excluded.
The dataset contains exactly such an order. The professional pattern is a **half-open range**:

```sql
WHERE order_date >= '2024-01-01'
  AND order_date <  '2025-01-01'
```

It is correct for any precision (seconds, microseconds), it never double-counts at boundaries when you
split a year into months, and it can use an index on `order_date`. Wrapping the column in a function,
for example `WHERE EXTRACT(YEAR FROM order_date) = 2024`, is also correct, but it usually *cannot* use a
plain index on the column. Week 06 calls this property **SARGability**.

## 7. NULL and three-valued logic

### In plain English

`NULL` does not mean zero, and it does not mean an empty string. It means **unknown** or **not
applicable**. Pooja's `city` is NULL: we do not know where she lives.

Now ask: "Does Pooja live in Mumbai?" The honest answer is not *yes* and not *no*. It is *unknown*.
SQL takes that literally. Comparisons with NULL return a third truth value, **UNKNOWN**:

```sql
NULL = NULL      -- UNKNOWN (two unknown things are not known to be equal)
NULL <> 'Mumbai' -- UNKNOWN
NULL + 100       -- NULL    (unknown plus 100 is still unknown)
```

And `WHERE` keeps only rows that are **TRUE**, so UNKNOWN rows silently disappear.

### Technically: the truth tables

| `AND` | TRUE | FALSE | UNKNOWN |
| --- | --- | --- | --- |
| **TRUE** | TRUE | FALSE | UNKNOWN |
| **FALSE** | FALSE | FALSE | FALSE |
| **UNKNOWN** | UNKNOWN | FALSE | UNKNOWN |

| `OR` | TRUE | FALSE | UNKNOWN |
| --- | --- | --- | --- |
| **TRUE** | TRUE | TRUE | TRUE |
| **FALSE** | TRUE | FALSE | UNKNOWN |
| **UNKNOWN** | TRUE | UNKNOWN | UNKNOWN |

`NOT UNKNOWN` is still UNKNOWN. The intuition: FALSE dominates `AND`, TRUE dominates `OR`, and
everything else stays unknown.

### The consequences you must know

```sql
-- Returns ZERO rows, always. "= NULL" is never true.
SELECT * FROM customers WHERE city = NULL;

-- Correct
SELECT * FROM customers WHERE city IS NULL;

-- "Everyone not in Mumbai" silently drops customers whose city is NULL
SELECT * FROM customers WHERE city <> 'Mumbai';

-- If you want them, say so
SELECT * FROM customers WHERE city <> 'Mumbai' OR city IS NULL;
-- or, in PostgreSQL / standard SQL:
SELECT * FROM customers WHERE city IS DISTINCT FROM 'Mumbai';
```

`IS DISTINCT FROM` is a **null-safe** comparison: it treats two NULLs as equal and NULL vs a value as
different, so it always returns TRUE or FALSE. MySQL spells the opposite operator `<=>`.

### Tools for handling NULL

| Function | What it does | Example |
| --- | --- | --- |
| `COALESCE(a, b, c)` | First non-NULL argument | `COALESCE(city, 'Unknown')` |
| `NULLIF(a, b)` | NULL if `a = b`, else `a` | `total / NULLIF(qty, 0)` avoids division by zero |
| `IS [NOT] NULL` | Test for NULL | `commission_pct IS NULL` |
| `IS [NOT] DISTINCT FROM` | Null-safe `<>` and `=` | `a IS NOT DISTINCT FROM b` |

**Senior perspective.** NULL handling is a design decision, not just a querying problem. Every nullable
column forces every future query author to remember three-valued logic. Good schemas make columns
`NOT NULL` unless "unknown" is a genuine business state, and they document what NULL *means* in each
nullable column. In this dataset, `orders.employee_id IS NULL` means "online order." That meaning lives
only in documentation, which is exactly the kind of thing that gets misread in a report.

## 8. ORDER BY and LIMIT: sorting and paging

```sql
SELECT first_name, last_name, salary
FROM   employees
ORDER  BY salary DESC, last_name ASC   -- tie-breaker
LIMIT  5;
```

- **Sort by several keys**: the second key only breaks ties in the first.
- **You can sort by an alias** or an expression: `ORDER BY annual_salary`.
- **NULL placement varies by database.** PostgreSQL and Oracle treat NULL as larger than any value
  (last in `ASC`); MySQL and SQL Server treat it as smaller (first in `ASC`). Be explicit when it
  matters: `ORDER BY city NULLS LAST` (PostgreSQL, Oracle).
- **`LIMIT` without a deterministic `ORDER BY` is a bug.** If two employees both earn 48,000 and you ask
  for "the top 10," which one makes the cut? Without a unique tie-breaker (such as the primary key) the
  answer can change between runs. Ending sort keys with the primary key is a cheap habit that prevents a
  whole class of flaky reports and duplicate rows across pages.

**Dialect differences for "first N rows":**

| Database | Syntax |
| --- | --- |
| PostgreSQL, MySQL, SQLite | `LIMIT 10 OFFSET 20` |
| SQL Server | `SELECT TOP (10) ...` or `OFFSET 20 ROWS FETCH NEXT 10 ROWS ONLY` |
| Oracle 12c+, standard SQL | `OFFSET 20 ROWS FETCH FIRST 10 ROWS ONLY` (PostgreSQL also accepts this) |

**Senior preview.** `OFFSET 100000` still makes the database produce and throw away 100,000 rows, so deep
pagination gets slower the further you page. Large systems use **keyset pagination**
(`WHERE id > :last_seen_id ORDER BY id LIMIT 20`) instead. Week 06 covers it.

## 9. CASE expressions and built-in functions

### CASE: if/else inside a query

```sql
SELECT name,
       unit_price,
       CASE
           WHEN unit_price >= 1000 THEN 'premium'
           WHEN unit_price >= 100  THEN 'mid-range'
           ELSE 'budget'
       END AS price_band
FROM   products;
```

- Conditions are tested **top to bottom**; the first true one wins. Order your `WHEN`s from most to least
  specific.
- With no `ELSE`, unmatched rows get **NULL**. Always write the `ELSE`, even if only to make the NULL
  explicit.
- `CASE` is an expression, so it works in `SELECT`, `WHERE`, `ORDER BY`, and inside aggregates (which is
  the basis of pivoting in Week 04).

### Functions you will use every week

| Area | PostgreSQL | Notes |
| --- | --- | --- |
| String | `UPPER`, `LOWER`, `LENGTH`, `TRIM`, `SUBSTRING(s FROM 1 FOR 3)`, `REPLACE`, `POSITION('@' IN email)`, `SPLIT_PART(email, '@', 2)` | `SPLIT_PART` is PostgreSQL-specific |
| Concatenation | `a \|\| b`, `CONCAT(a, b)` | `\|\|` returns NULL if any part is NULL; `CONCAT` treats NULL as empty |
| Numeric | `ROUND(x, 2)`, `CEIL`, `FLOOR`, `ABS`, `MOD(a, b)` | |
| Date | `CURRENT_DATE`, `NOW()`, `EXTRACT(YEAR FROM d)`, `DATE_TRUNC('month', ts)`, `AGE(a, b)`, `d + INTERVAL '30 days'` | `DATE_TRUNC` is PostgreSQL; others vary by database |
| Conversion | `CAST(x AS NUMERIC)`, `x::numeric` | `::` is PostgreSQL shorthand |

### Integer division

```sql
SELECT 7 / 2;           -- 3 in PostgreSQL and SQL Server (integer division)
SELECT 7 / 2.0;         -- 3.5000000000000000
SELECT 7::numeric / 2;  -- 3.5000000000000000
```

MySQL returns `3.5000` for `7 / 2`. A percentage calculation like `count_a / count_b * 100` that returns
0 is almost always integer division. Cast one side first.

## 10. Data types: choosing them is a design decision

| Need | Use | Avoid | Why |
| --- | --- | --- | --- |
| Money, exact quantities | `NUMERIC(p, s)` / `DECIMAL` | `REAL`, `FLOAT`, `DOUBLE PRECISION` | Floats are binary approximations: `0.1 + 0.2` is `0.30000000000000004` |
| Whole numbers | `INTEGER`, `BIGINT` | Storing numbers as text | Text sorts `'10'` before `'9'` and cannot be range-checked |
| Text | `TEXT` or `VARCHAR(n)` | `CHAR(n)` | `CHAR` pads with spaces. In PostgreSQL `TEXT` and `VARCHAR` perform identically; `VARCHAR(n)` is just a length check |
| A point in time | `TIMESTAMPTZ` (timestamp with time zone) | `TIMESTAMP` for events across time zones | `TIMESTAMPTZ` stores an absolute instant; plain `TIMESTAMP` is a wall-clock reading with no zone |
| A calendar date | `DATE` | Text like `'05/03/2024'` | Is that 5 March or 3 May? |
| Yes/no | `BOOLEAN` | `'Y'/'N'` strings, magic integers | |
| Identifiers | `BIGINT GENERATED ALWAYS AS IDENTITY` or `UUID` | `SERIAL` in new PostgreSQL code | Identity columns are the SQL-standard form |

The practice dataset uses plain `TIMESTAMP` to keep the examples simple. In a real multi-region system
you would use `TIMESTAMPTZ`; Week 05 discusses this properly.

## 11. Changing data: DDL, DML and the transaction habit

### Creating a table

```sql
CREATE TABLE product_reviews (
    review_id    BIGINT        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id   INTEGER       NOT NULL REFERENCES products (product_id),
    customer_id  INTEGER       NOT NULL REFERENCES customers (customer_id),
    rating       SMALLINT      NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_text  TEXT,
    created_at   TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    UNIQUE (product_id, customer_id)      -- one review per customer per product
);
```

Every constraint is a business rule the database now enforces for every application, script and
manual fix, forever. `CHECK`, `NOT NULL`, `UNIQUE` and `REFERENCES` are your first line of data quality.

### Inserting, updating, deleting

```sql
INSERT INTO product_reviews (product_id, customer_id, rating, review_text)
VALUES (1, 3, 5, 'Fast and light'),
       (4, 2, 4, NULL)
RETURNING review_id, created_at;          -- PostgreSQL: get generated values back

UPDATE products
SET    unit_price = unit_price * 1.10
WHERE  category_id = 4;

DELETE FROM product_reviews
WHERE  rating = 1;
```

**An `UPDATE` or `DELETE` without a `WHERE` touches every row.** This is the most expensive typo in
software. Two habits make it survivable:

1. **Run the `WHERE` as a `SELECT` first.** `SELECT COUNT(*) FROM products WHERE category_id = 4;`
   If the count is not what you expect, stop.
2. **Wrap manual changes in a transaction.**

```sql
BEGIN;
UPDATE products SET unit_price = unit_price * 1.10 WHERE category_id = 4;
SELECT product_id, name, unit_price FROM products WHERE category_id = 4;   -- check
ROLLBACK;   -- or COMMIT; once you are sure
```

Most clients (including `psql`) run in **autocommit** mode: every statement commits immediately unless
you start a transaction with `BEGIN`. Week 07 explains transactions in depth.

### DELETE vs TRUNCATE vs DROP

| Statement | Removes | Speed | WHERE allowed | Fires row triggers | Notes |
| --- | --- | --- | --- | --- | --- |
| `DELETE` | Some or all rows | Row by row, slow on big tables | Yes | Yes | DML; can be rolled back |
| `TRUNCATE` | All rows | Very fast, deallocates storage | No | No | Resets identity with `RESTART IDENTITY`. Transactional in PostgreSQL and SQL Server; causes an implicit commit in MySQL and Oracle |
| `DROP TABLE` | The table itself | Fast | No | No | Structure, indexes and permissions are gone too |

## 12. Technically speaking: what happens when you run a query

```mermaid
sequenceDiagram
    participant C as Client (psql, app)
    participant P as Parser
    participant R as Rewriter
    participant O as Planner / Optimizer
    participant E as Executor
    participant S as Storage (pages, buffer cache)
    C->>P: SQL text
    P->>P: Syntax check, build parse tree
    P->>R: Resolve names, check types and permissions
    R->>R: Expand views, apply rules
    R->>O: Query tree
    O->>O: Enumerate plans, estimate cost from table statistics
    O->>E: Cheapest plan
    E->>S: Read pages (from memory if cached, else disk)
    S-->>E: Rows
    E-->>C: Result rows, streamed
```

What a senior engineer takes from this:

- **Syntax errors and "column does not exist" come from the parser and analyzer**, before any data is
  touched. That is why they are cheap and instant.
- **The planner chooses the algorithm using statistics** (row counts, value distributions) gathered by
  `ANALYZE`. Stale statistics produce bad plans. "The query was fast yesterday" is very often a
  statistics problem.
- **Data is read in pages, not rows.** Reading one row from an uncached page costs a whole page of I/O.
  That is why indexes, row width and `SELECT *` matter at scale.
- **`EXPLAIN` shows the plan; `EXPLAIN ANALYZE` runs it and shows the real timings.** Try
  `EXPLAIN SELECT * FROM orders WHERE customer_id = 3;` now just to see the shape. Week 06 teaches you to
  read it.

## 13. Common pitfalls

**"`WHERE city = NULL` returns nothing."** Use `IS NULL`. `=` with NULL is UNKNOWN, never TRUE.

**"`column "x" does not exist`" for an alias.** You used a `SELECT` alias in `WHERE`. Repeat the
expression, or wrap the query in a subquery or CTE (Week 03).

**"`column "India" does not exist`."** You used double quotes for a string. Strings use single quotes.

**"My percentage is always 0."** Integer division. Cast to `NUMERIC` first.

**"The report missed the last day of the month."** `BETWEEN` with a timestamp column. Use a half-open
range.

**"My `NOT ... <>` filter lost some rows."** They had NULLs. Decide explicitly whether NULLs belong in
the result.

**"`LIMIT 10` returned different rows this time."** No `ORDER BY`, or an `ORDER BY` with ties. Add a
unique tie-breaker.

**"`O'Brien` broke my query."** Escape a single quote by doubling it: `'O''Brien'`. In application code,
never build SQL by string concatenation at all; use parameterised queries. Otherwise you have built a
**SQL injection** vulnerability. Week 08 covers security properly, but the habit starts on day one.

## 14. Self-check questions

Answer out loud, in your own words, before looking anything up. Answers are in
[04-conceptual-practice.md](04-conceptual-practice.md).

1. What does "SQL is declarative" mean, and what part of the database turns your query into steps?
2. In what order is a `SELECT ... FROM ... WHERE ... ORDER BY ... LIMIT` query logically evaluated?
3. Why can an alias defined in `SELECT` be used in `ORDER BY` but not in `WHERE`?
4. What does `NULL = NULL` evaluate to, and why does `WHERE` drop such rows?
5. What is the difference between `COUNT(*)` and `COUNT(city)`? (Preview of Week 02.)
6. Why is `BETWEEN '2024-01-01' AND '2024-12-31'` wrong for a timestamp column?
7. Why should money never be stored as `FLOAT`?
8. What is the difference between `DELETE`, `TRUNCATE` and `DROP`?
9. Why is `LIMIT` without `ORDER BY` a bug?
10. Why does `SELECT 7 / 2` return 3 in PostgreSQL?

## 15. Where this goes next

So far every query has looked at one row at a time from one table. Week 02 adds the two ideas that
make SQL powerful: **aggregation** (summarising many rows into one) and **joins** (combining tables).

---

Study material: [02-resources.md](02-resources.md) | Syntax: [03-cheatsheet.md](03-cheatsheet.md) |
Conceptual practice: [04-conceptual-practice.md](04-conceptual-practice.md) |
Hands-on: [exercises/](exercises/) | Interview prep: [interview-questions.md](interview-questions.md)

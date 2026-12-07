# Exercise 6 - Explanation

Before the scenarios, the method. Every broken query falls into one of two buckets, and you should know
which one you are in:

```mermaid
graph LR
    A[Query misbehaves] --> B{Does it raise an error?}
    B -- Yes --> C["Read the error message literally.<br/>Which word does the database not understand?"]
    B -- No --> D["It ran, so the result is wrong.<br/>Check against a known count or a hand-picked row."]
    D --> E["Suspects, in order:<br/>NULL handling, AND/OR precedence,<br/>boundaries, data types"]
```

**Errors are the easy bugs.** The database tells you exactly what it could not understand. **Wrong
results are the dangerous bugs**: four of these six queries run without complaint and produce plausible
numbers.

---

## A. Alias used in WHERE

**Symptom**: `ERROR: column "annual_salary" does not exist`.

**Root cause**: `WHERE` is evaluated before `SELECT`, so the alias does not exist yet when the filter runs.

**Fix**: repeat the expression (`WHERE salary * 12 > 1500000`), or wrap the query:

```sql
SELECT * FROM (
    SELECT first_name, salary * 12 AS annual_salary FROM employees
) AS t
WHERE annual_salary > 1500000;
```

**Senior note**: repeating the expression does not make the database compute it twice in any way that
matters. The planner treats both as the same expression. Prefer whichever version is clearer.

## B. Double quotes for a string

**Symptom**: `ERROR: column "UK" does not exist`.

**Root cause**: double quotes delimit **identifiers**, so `"UK"` is read as a column name. Strings take
single quotes.

**Fix**: `WHERE country = 'UK'`. Returns 3 rows.

**Why it is common**: MySQL accepts double-quoted strings by default, so the habit travels with people.
It is non-standard and fails in PostgreSQL, Oracle, SQL Server (with default settings) and SQLite's strict
modes.

## C. `= NULL`

**Symptom**: no error, zero rows. The most dangerous kind of bug: an empty result looks like a legitimate
answer ("nobody lacks a commission").

**Root cause**: `commission_pct = NULL` evaluates to UNKNOWN for every row, and `WHERE` only keeps TRUE.

**Fix**: `WHERE commission_pct IS NULL`. Returns 12 rows.

## D. AND/OR precedence

**Symptom**: no error, 4 rows instead of 2. Sophie and James (London, UK) appear in a list of Indian
customers.

**Root cause**: `AND` binds tighter than `OR`, so the condition is
`(country = 'India' AND city = 'Mumbai') OR city = 'London'`.

**Fix**: `WHERE country = 'India' AND (city = 'Mumbai' OR city = 'London')`, or better,
`AND city IN ('Mumbai', 'London')`.

**How to catch it in review**: any `WHERE` clause that contains both `AND` and `OR` without parentheses
deserves a comment, even if it happens to be correct. Linters such as SQLFluff can flag it.

## E. Integer division

**Symptom**: no error. Every product shows 0 except Wireless Mouse, which shows 100.

**Root cause**: `stock_qty` and `300` are both integers, so `stock_qty / 300` is integer division and
truncates to 0 for anything under 300. Multiplying by 100 afterwards multiplies 0.

**Fix**: make one operand a decimal, and multiply before dividing:

```sql
ROUND(stock_qty * 100.0 / 300, 1)
-- or
ROUND(stock_qty::numeric / 300 * 100, 1)
```

**Why it is common**: it behaves differently by database. MySQL's `/` always returns a decimal, so a query
that worked in MySQL silently breaks after a migration to PostgreSQL or SQL Server.

## F. BETWEEN on a timestamp

**Symptom**: no error, 1 row instead of 2. Order 30, placed at `2024-12-31 23:30`, is missing.

**Root cause**: `'2024-12-31'` is converted to `2024-12-31 00:00:00`, so `BETWEEN` stops at the first
instant of the last day.

**Fix**: a half-open range:

```sql
WHERE order_date >= '2024-12-01' AND order_date < '2025-01-01'
```

**Why it matters**: in a real business the last day of a month or year is often the busiest. This bug
under-reports revenue exactly when finance looks most closely.

---

## The meta-lesson

Of six bugs, two raised errors and four produced wrong answers silently. The defence against silent bugs
is **verification against an independent fact**: a row count you know, a total from another system, a
hand-checked sample row. Every exercise in this course gives you an expected count for that reason. When
you write SQL at work, give yourself one too.

# Exercise 2 - Explanation

## 2.1: combining conditions

```sql
WHERE department_id = 2 AND salary > 90000
```

Vikram earns exactly 90,000 and is excluded because the requirement says *more than*. Boundary
conditions (`>` vs `>=`) are where most filtering bugs live. When a requirement is ambiguous ("over
90k"), ask; in a code review, look for it.

## 2.2: `IN` versus `OR`

`status IN ('shipped', 'delivered')` is exactly `status = 'shipped' OR status = 'delivered'`. Prefer `IN`:
it is shorter, and it avoids precedence bugs when other conditions are added later.

**Senior note**: string status columns are fragile. A typo such as `'deliverd'` matches nothing and raises
no error. The schema protects inserts with a `CHECK` constraint, but queries are not checked. Some teams
use an enum type or a lookup table with a foreign key to get the same protection everywhere.

## 2.3: `BETWEEN` is inclusive

`BETWEEN 100 AND 500` means `>= 100 AND <= 500`. Pixel Lite at 499 is included; Office Desktop Mini at
649 is not. `BETWEEN` is perfectly fine for discrete values and prices. It is only dangerous with
timestamps (2.5).

## 2.4: case-insensitive matching

Three correct options:

```sql
WHERE email ILIKE '%@gmail.com'           -- PostgreSQL only
WHERE LOWER(email) LIKE '%@gmail.com'     -- portable
WHERE email ~* '@gmail\.com$'             -- PostgreSQL regular expression
```

With plain `LIKE '%@gmail.com'` you get 14 rows: `Neha.Gupta@Gmail.com` is missed. Whether comparisons are
case-sensitive depends on the database and its **collation**. PostgreSQL and Oracle are case-sensitive by
default; MySQL and SQL Server usually are not. Know which one you are on.

**Performance note for later**: a pattern with a leading wildcard (`'%@gmail.com'`) cannot use a normal
B-tree index, so the database reads every row. Week 06 shows the alternatives (expression indexes,
trigram indexes, or storing the domain in its own column).

**Design note**: the real fix for mixed-case emails is at write time. Normalise them to lower case on
insert, or use PostgreSQL's `citext` type, or add a unique index on `LOWER(email)`. Without one of those,
`Amit@x.com` and `amit@x.com` can both register as different customers.

## 2.5: half-open date ranges

```sql
WHERE order_date >= '2024-01-01' AND order_date < '2025-01-01'
```

With `BETWEEN '2024-01-01' AND '2024-12-31'` you get 15 rows. Order 30 (`2024-12-31 23:30`) is lost,
because `'2024-12-31'` is converted to `2024-12-31 00:00:00`.

Alternatives and their trade-offs:

| Approach | Correct? | Can use an index on `order_date`? |
| --- | --- | --- |
| `>= '2024-01-01' AND < '2025-01-01'` | Yes | Yes |
| `EXTRACT(YEAR FROM order_date) = 2024` | Yes | No, unless you build an expression index |
| `order_date::date BETWEEN '2024-01-01' AND '2024-12-31'` | Yes | No, same reason |
| `BETWEEN '2024-01-01' AND '2024-12-31 23:59:59'` | Breaks at sub-second precision | Yes |

The half-open range is the one to make a habit.

## 2.6: precedence

```sql
WHERE country = 'India' AND city IN ('Mumbai', 'Delhi')
```

Using `IN` sidesteps the `AND`/`OR` problem entirely. The explicit form needs parentheses:
`country = 'India' AND (city = 'Mumbai' OR city = 'Delhi')`. Exercise 6D shows what happens without them.

## 2.7: `LIKE` patterns

`'%Engineer%'` matches *Software Engineer*, *Junior Engineer*, *Contract Engineer*, and also
*VP Engineering* (Engineer is a substring of Engineering). Priya is excluded here only because of her hire
date. If the requirement were "titles containing the *word* Engineer," you would need a word-boundary
regular expression: `job_title ~ '\mEngineer\M'` in PostgreSQL.

This is a good example of a query that returns the right answer *for this data* while being subtly wrong
in general. Test with data that would expose the bug.

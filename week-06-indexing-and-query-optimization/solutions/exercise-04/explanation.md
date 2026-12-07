# Exercise 4 - Explanation

An index on `order_date` is a sorted list of `order_date` values. It can answer "which rows have
`order_date` between X and Y?" by jumping into the list. It cannot answer "which rows have
`EXTRACT(MONTH FROM order_date) = 3`?", because that value is not what the list is sorted by. A
predicate is **SARGable** (Search ARGument-able) when the indexed column stands **alone** on one side
of the comparison, so the condition maps to a range of the index.

## Measured on perf

| Pattern | Slow form | Plan, time | Fix | Plan, time |
| --- | --- | --- | --- | --- |
| Function on the column | `order_date::date = '2024-06-15'` | Parallel Seq Scan, ~18 ms | `order_date >= '2024-06-15' AND order_date < '2024-06-16'` | Index Only Scan, ~0.1 ms |
| Function on the column | `EXTRACT(YEAR ...) = 2024 AND EXTRACT(MONTH ...) = 6` | Parallel Seq Scan, ~40 ms | half-open range for the month | Index Only Scan |
| Type mismatch | `order_id = 123456.0` | Parallel Seq Scan, ~25 ms | `order_id = 123456` | Index Scan on the primary key, ~0.1 ms |
| Case-insensitive | `LOWER(email) = '...'` | Seq Scan, ~20 ms | expression index on `LOWER(email)` | Index Scan, ~0.05 ms |
| Substring | `email LIKE '%4000%'` | Seq Scan, ~6 ms | trigram GIN index | Bitmap Index Scan, ~0.08 ms |
| OR, both branches indexed | `customer_id = ? OR order_date >= ?` | BitmapOr, ~0.2 ms | (already fine) | |
| OR, one branch unindexed | same, no index on `order_date` | Parallel Seq Scan, ~16 ms | index the other branch | BitmapOr |

## 4.1 and 4.2: date ranges

Write every date filter as a **half-open range**: `>= start AND < next start`.

- It is SARGable.
- It is correct for `DATE`, `TIMESTAMP` and `TIMESTAMPTZ` alike, with no "last moment of the day"
  arithmetic.
- Consecutive ranges tile exactly: no gaps, no overlaps.

**4.2 is a correctness bug, not only a performance one.** `order_date BETWEEN '2024-12-01' AND
'2024-12-31'` compares a timestamp with `2024-12-31 00:00:00`, so order 30 (`2024-12-31 23:30`) is
silently dropped. The common patch, `'2024-12-31 23:59:59'`, misses `23:59:59.5` (timestamps have
microsecond precision). Half-open ranges avoid the whole class of bug.

For "this month" in application code, compute the boundaries once:
`order_date >= date_trunc('month', now()) AND order_date < date_trunc('month', now()) + INTERVAL '1 month'`.
The functions are applied to the constant, not to the column, so the predicate stays SARGable.

**`TIMESTAMPTZ` and time zones**: "December" depends on whose time zone. Compute the boundaries in the
business's zone (`TIMESTAMP '2024-12-01' AT TIME ZONE 'Asia/Kolkata'`) rather than casting the column.

## B2: implicit casts

`order_id` is `BIGINT`; `123456.0` is `NUMERIC`. There is no `bigint = numeric` operator, so
PostgreSQL casts the **column** to numeric for every row, and the primary key is unusable. The same
happens with `WHERE varchar_column = 123` in some databases, or a UUID column compared with text.

In practice this comes from the application: a driver binding a Java `BigDecimal` or a JavaScript
float, or an ORM declaring a parameter with the wrong type. The symptom is a query that is instant in
`psql` and slow from the application. `auto_explain` or `pg_stat_statements` shows the parameter types
the application actually sent.

## 4.3: case-insensitive lookups

`LOWER(email) = ...` cannot use an index on `email`. Two good options:

- An **expression index**: `CREATE UNIQUE INDEX ON customers (LOWER(email));`. The query must use the
  *same expression*. `UNIQUE` also enforces "one account per email, whatever the capitalisation", which
  is usually the real business rule.
- Store the data normalised: lower-case on write, with `CHECK (email = LOWER(email))` (Week 05, 6.2).
  Then a plain index works.

The `citext` extension (a case-insensitive text type) is a third option.

`ILIKE` and `LOWER()` on both sides work, but are not SARGable on a B-tree.

## 4.4: OR

PostgreSQL can combine two indexes with a **BitmapOr**: each branch produces a bitmap of matching
pages, the bitmaps are OR-ed, and the table is read once. So an `OR` is fine when **every branch** can
use an index. If one branch cannot, the planner needs to check every row for that branch anyway, and
the whole query becomes a sequential scan.

Rewriting as `UNION` (or `UNION ALL` with care for duplicates) is the fix in databases that cannot
combine indexes. In PostgreSQL it is rarely needed; index the missing branch instead. `UNION` *can*
help when the branches want different index orders, such as with `ORDER BY ... LIMIT`.

## 4.5: substring search

A B-tree is sorted from the first character, so it can serve `LIKE 'Pro%'` (a prefix), with one
caveat: in a non-C collation, the index must use `text_pattern_ops` (or the column must use the `C`
collation) for `LIKE` to use it. Nothing in a B-tree helps with `'%Pro%'`.

A **trigram index** (`pg_trgm`) splits text into every 3-character sequence (`"user4000"` contains
`"use"`, `"ser"`, `"er4"`, `"r40"`, `"400"`, `"000"`). A GIN index maps each trigram to the rows that
contain it, so `LIKE '%4000%'` becomes "rows containing `400` and `000`", followed by a recheck. It
serves `LIKE`, `ILIKE` and regular expressions, and similarity search (`%`, `similarity()`).

Costs: on `perf.customers`, the trigram index is about 3.5 MB, against 6.6 MB for the whole email B-tree.
That is fine, but on long text columns GIN indexes become large and slow to update. Patterns shorter than
3 characters cannot use it. For word search in documents, full-text search (`tsvector`) is the better tool.

**Why `extensions.gin_trgm_ops`**: the extension is installed in the `extensions` schema, which is not
on the learner's `search_path`, so its operator class needs the schema name.

## The general rules

- Never apply a function or an arithmetic operation to an indexed column in `WHERE`: `col + 1 = 5`,
  `DATE(col) = ...`, `SUBSTRING(col, 1, 3) = ...`, `COALESCE(col, 0) = 0`. Move the operation to the
  constant, or index the expression.
- Compare a column with a value of **the same type**.
- An expression index must match the query's expression exactly, and costs as much as any index.

## Common mistakes

- `BETWEEN` on timestamps.
- `DATE(order_date) = CURRENT_DATE` in a dashboard, run every few seconds over the whole table.
- Fixing a case-insensitive lookup by lower-casing the column on both sides and wondering why it is
  slow.
- Adding a trigram index for a prefix search that a B-tree with `text_pattern_ops` would serve.

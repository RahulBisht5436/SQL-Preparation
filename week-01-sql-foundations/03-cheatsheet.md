# Week 01 Cheatsheet - SQL Foundations

PostgreSQL syntax unless marked otherwise. A dialect table is at the end.

## Query skeleton and evaluation order

```sql
SELECT   [DISTINCT] expr [AS alias], ...      -- 5, 6
FROM     table [AS t]                         -- 1
WHERE    condition                            -- 2
GROUP BY expr, ...                            -- 3  (Week 02)
HAVING   condition                            -- 4  (Week 02)
ORDER BY expr [ASC|DESC] [NULLS FIRST|LAST]   -- 7
LIMIT    n OFFSET m;                          -- 8
```

Aliases from `SELECT` work in `ORDER BY`, not in `WHERE` or `HAVING`.

## Filtering

| Need | Syntax |
| --- | --- |
| Compare | `=`, `<>`, `<`, `<=`, `>`, `>=` |
| Combine | `AND`, `OR`, `NOT` (use parentheses when mixing) |
| Set membership | `status IN ('shipped', 'delivered')` |
| Inclusive range | `price BETWEEN 100 AND 500` |
| Timestamp range | `ts >= '2024-01-01' AND ts < '2025-01-01'` |
| Pattern | `LIKE 'A%'` (`%` = any run, `_` = one character) |
| Case-insensitive pattern | `ILIKE '%@gmail.com'` or `LOWER(col) LIKE ...` |
| Regex | `col ~ 'pattern'`, case-insensitive `~*` |
| NULL test | `IS NULL`, `IS NOT NULL` |
| Null-safe compare | `a IS DISTINCT FROM b`, `a IS NOT DISTINCT FROM b` |
| Literal quote | `'O''Brien'` |

## NULL toolkit

```sql
COALESCE(city, 'Unknown')          -- first non-NULL
NULLIF(qty, 0)                     -- NULL if equal, else the first value
total / NULLIF(qty, 0)             -- division that cannot fail on zero
col IS DISTINCT FROM 'x'           -- TRUE/FALSE, never UNKNOWN
```

Three-valued logic in one line: **FALSE wins in `AND`, TRUE wins in `OR`, everything else involving NULL
is UNKNOWN, and `WHERE` keeps only TRUE.**

## Sorting and paging

```sql
ORDER BY salary DESC, employee_id          -- always end with a unique tie-breaker
ORDER BY category_id NULLS FIRST
LIMIT 10 OFFSET 20                         -- page 3 of 10
FETCH FIRST 10 ROWS WITH TIES              -- standard; include ties at the cut-off
```

## CASE

```sql
CASE
    WHEN cond1 THEN result1
    WHEN cond2 THEN result2
    ELSE default_result          -- without ELSE, unmatched rows get NULL
END

CASE status WHEN 'pending' THEN 1 WHEN 'shipped' THEN 2 ELSE 3 END   -- "simple" form
```

## Functions

| Category | Function | Example result |
| --- | --- | --- |
| String | `UPPER('ab')`, `LOWER('AB')` | `AB`, `ab` |
| | `LENGTH('hello')` | `5` |
| | `TRIM('  x ')` | `x` |
| | `SUBSTRING('abcdef' FROM 2 FOR 3)` | `bcd` |
| | `REPLACE('a-b', '-', '+')` | `a+b` |
| | `POSITION('@' IN 'a@b.com')` | `2` |
| | `SPLIT_PART('a@b.com', '@', 2)` | `b.com` |
| | `'a' \|\| 'b'`, `CONCAT('a', NULL, 'b')` | `ab`, `ab` (`\|\|` with NULL gives NULL) |
| Numeric | `ROUND(3.14159, 2)` | `3.14` |
| | `CEIL(2.1)`, `FLOOR(2.9)` | `3`, `2` |
| | `ABS(-5)`, `MOD(10, 3)` | `5`, `1` |
| Date | `CURRENT_DATE`, `NOW()` | today, current timestamp |
| | `EXTRACT(YEAR FROM ts)` | `2024` |
| | `DATE_TRUNC('month', ts)` | `2024-03-01 00:00:00` |
| | `AGE(d1, d2)` | `9 years 11 mons 22 days` |
| | `ts + INTERVAL '7 days'` | one week later |
| | `TO_CHAR(ts, 'YYYY-MM-DD')`, `TO_CHAR(ts, 'FMDay')` | `2024-03-01`, `Friday` |
| Cast | `CAST(x AS NUMERIC)`, `x::numeric`, `ts::date` | |

**Integer division**: `7 / 2 = 3`. Use `7 / 2.0`, `7::numeric / 2`, or `x * 100.0 / y`.

## DDL

```sql
CREATE TABLE t (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_id   INTEGER NOT NULL REFERENCES parent (parent_id),
    code        VARCHAR(20) NOT NULL UNIQUE,
    amount      NUMERIC(10,2) NOT NULL CHECK (amount >= 0),
    note        TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_t_parent_code UNIQUE (parent_id, code)
);

ALTER TABLE t ADD COLUMN status VARCHAR(20) NOT NULL DEFAULT 'new';
ALTER TABLE t DROP COLUMN note;
DROP TABLE IF EXISTS t;
TRUNCATE t RESTART IDENTITY;
```

## DML

```sql
INSERT INTO t (parent_id, code, amount) VALUES (1, 'A', 10), (1, 'B', 20) RETURNING id;
UPDATE t SET amount = amount * 1.1 WHERE code = 'A' RETURNING id, amount;
DELETE FROM t WHERE amount = 0 RETURNING id;
```

## TCL: the safety habit

```sql
SELECT COUNT(*) FROM t WHERE <condition>;   -- 1. check the blast radius
BEGIN;                                      -- 2. start a transaction
UPDATE t SET ... WHERE <condition>;         -- 3. change
SELECT ... ;                                -- 4. inspect
ROLLBACK;  -- or COMMIT;                    -- 5. decide
```

## psql commands you will use

| Command | Does |
| --- | --- |
| `\l` | List databases |
| `\c sql_practice` | Connect to a database |
| `\dt` | List tables |
| `\d orders` | Describe a table: columns, types, indexes, foreign keys |
| `\x` | Toggle expanded (vertical) output for wide rows |
| `\i path/file.sql` | Run a SQL file |
| `\timing` | Show how long each query takes |
| `\e` | Edit the last query in your editor |
| `\q` | Quit |

## Dialect differences for this week

| Feature | PostgreSQL | MySQL 8 | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| First N rows | `LIMIT n` | `LIMIT n` | `TOP (n)` / `OFFSET ... FETCH` | `FETCH FIRST n ROWS ONLY` |
| Concatenate | `\|\|`, `CONCAT` | `CONCAT` | `+`, `CONCAT` | `\|\|`, `CONCAT` (2 args) |
| Case-insensitive LIKE | `ILIKE` | `LIKE` (default collation is case-insensitive) | `LIKE` (usually case-insensitive) | `UPPER(col) LIKE` |
| String literal | `'x'` only | `'x'` or `"x"` | `'x'` only | `'x'` only |
| Quoted identifier | `"col"` | `` `col` `` | `[col]` or `"col"` | `"col"` |
| `7 / 2` | `3` | `3.5000` | `3` | `3.5` |
| NULLs in `ORDER BY ... ASC` | Last | First | First | Last |
| `NULLS FIRST/LAST` | Yes | No | No | Yes |
| Null-safe equal | `IS NOT DISTINCT FROM` | `<=>` | `IS NOT DISTINCT FROM` (2022+) | `DECODE(a, b, 1, 0) = 1` |
| Auto-increment | `GENERATED ... AS IDENTITY` | `AUTO_INCREMENT` | `IDENTITY(1,1)` | `GENERATED ... AS IDENTITY` |
| Return changed rows | `RETURNING` | No (MariaDB has `RETURNING`) | `OUTPUT` | `RETURNING ... INTO` |
| Current timestamp | `NOW()`, `CURRENT_TIMESTAMP` | `NOW()` | `SYSDATETIME()`, `GETDATE()` | `SYSTIMESTAMP` |
| `TRUNCATE` in a transaction | Can roll back | Implicit commit | Can roll back | Implicit commit |

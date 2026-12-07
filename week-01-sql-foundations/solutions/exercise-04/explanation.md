# Exercise 4 - Explanation

## 4.1: deterministic top-N

```sql
ORDER BY salary DESC, employee_id
LIMIT 5
```

There are no ties in the top 5 here, so `ORDER BY salary DESC` alone happens to work. Add the primary key
anyway. Ask for the "top 10" and you hit the two employees on 48,000; without a tie-breaker the database
may return either one, and the choice can change between runs or after an index is added.

"Top N" with ties has a business question hidden in it: if positions 10 and 11 tie, do you show 10 rows or
11? `LIMIT` cannot express "include ties." The standard SQL `FETCH FIRST 10 ROWS WITH TIES` can
(PostgreSQL 13+, Oracle, SQL Server's `TOP (10) WITH TIES`), and so can `RANK()` in Week 04.

## 4.2: NULL placement

PostgreSQL sorts NULLs **last** in ascending order by default, so you need `NULLS FIRST`. In MySQL and SQL
Server NULLs sort first by default, and neither supports `NULLS FIRST`; the portable trick is to add a
sort key in front:

```sql
ORDER BY CASE WHEN category_id IS NULL THEN 0 ELSE 1 END, category_id, unit_price DESC
```

## 4.3: CASE order matters

```sql
CASE
    WHEN unit_price >= 1000 THEN 'premium'
    WHEN unit_price >= 100  THEN 'mid-range'
    ELSE 'budget'
END
```

Because the first true branch wins, the second branch does not need `AND unit_price < 1000`. Reverse the
order of the first two and *everything* from 100 upwards becomes mid-range. Always order branches from
most specific to least specific, and always write an `ELSE`.

**Senior note**: if price bands are used in several reports, they are business rules hiding in SQL. When
marketing redefines "premium" as 1,500, you have to find every copy. Put rules like this in one place, such
as a view, a lookup table, or a generated column, so there is a single definition.

## 4.4: string functions

```sql
SPLIT_PART(LOWER(email), '@', 2)
```

`SPLIT_PART` is PostgreSQL. Portable equivalents:

- Standard: `SUBSTRING(email FROM POSITION('@' IN email) + 1)`
- MySQL: `SUBSTRING_INDEX(email, '@', -1)`
- SQL Server: `SUBSTRING(email, CHARINDEX('@', email) + 1, LEN(email))`

Lower-casing before splitting matters: without it, `Gmail.com` and `gmail.com` become two different
domains.

## 4.5: date functions

- `order_date::date` drops the time. `CAST(order_date AS DATE)` is the portable spelling.
- `TO_CHAR(order_date, 'FMDay')` gives the weekday name. `FM` removes the padding that `Day` adds to make
  all names nine characters wide. Try it without `FM` and look at the trailing spaces.
- `DATE_TRUNC('month', order_date)` returns the first instant of the month. It is the workhorse of
  reporting: "group by month" in Week 02 is `GROUP BY DATE_TRUNC('month', order_date)`.

## 4.6: why a fixed date

`AGE(DATE '2025-01-01', hire_date)` returns an interval such as `9 years 11 mons 22 days`, and `EXTRACT`
pulls out the years. With `CURRENT_DATE`, the expected answers in the exercise sheet would be wrong by next
year, and a test built on it would start failing for no visible reason. **Queries that depend on the
current time are hard to test.** In application code, pass "now" in as a parameter so tests can control it.

Note that `hire_date` ordering and years of service do not line up perfectly: Aditya was hired before Divya
but both show 2 completed years. "Years" is a calendar calculation, not a day count divided by 365.

## 4.7: OFFSET pagination

```sql
ORDER BY name, product_id
LIMIT 5 OFFSET 5
```

Page `n` (starting at 1) is `OFFSET (n - 1) * page_size`. Two production problems with this approach,
both covered in Week 06:

1. **Cost grows with depth.** `OFFSET 50000` makes the database find and discard 50,000 rows.
2. **Rows shift between requests.** If a product is inserted on page 1 while a user is reading page 2, the
   last row of page 2 slides onto page 3 and the user sees it twice.

Keyset pagination (`WHERE (name, product_id) > (:last_name, :last_id)`) solves both.

# Exercise 1 - Explanation

## 1.1: three counts, three meanings

| Expression | Value | Meaning |
| --- | --- | --- |
| `COUNT(*)` | 20 | Rows in the table |
| `COUNT(city)` | 18 | Rows where `city` is not NULL |
| `COUNT(DISTINCT country)` | 5 | Distinct non-NULL countries |

There is no "best" count, only the one that answers the question asked. "How many customers?" is
`COUNT(*)`. "How many customers have we got an address for?" is `COUNT(city)`.

## 1.2: salary statistics

Nothing tricky here, but notice `ROUND(AVG(salary), 2)`. In PostgreSQL, `AVG` of a `NUMERIC` returns a
`NUMERIC` with many decimal places, so round it for presentation. In SQL Server, `AVG` of an `INTEGER`
column returns an integer (truncated), which is a classic migration bug.

## 1.3: COUNT(DISTINCT) and MIN/MAX on timestamps

`COUNT(DISTINCT customer_id)` is 17: three customers never ordered. `MIN` and `MAX` work on any orderable
type, so they work on dates, timestamps and text as well as numbers.

**Performance note**: `COUNT(DISTINCT ...)` requires sorting or hashing every value. On large tables it is
one of the more expensive aggregates, and at very large scale teams sometimes accept approximate answers
(HyperLogLog, which some databases offer as `APPROX_COUNT_DISTINCT`) in exchange for speed.

## 1.4: revenue definition

```sql
SUM(oi.quantity * oi.unit_price * (1 - oi.discount))
```

Three decisions are embedded in this one line, and each is a business rule:

1. **Price at time of sale** (`order_items.unit_price`), not today's price in `products`. Order 11 sold
   the UltraBook at 1,249; it now costs 1,299.
2. **Discount applied per line.**
3. **Only delivered and shipped orders.** Cancelled, returned and pending orders are excluded.

`18738.25` is your reference total for the rest of the week. Every breakdown of revenue (by category, rep,
month) must add back up to it, which makes it a free correctness check.

## 1.5: conditional aggregation

`COUNT(*) FILTER (WHERE status = 'pending')` is the cleanest form, but only PostgreSQL and SQLite support
it. The `SUM(CASE WHEN ... THEN 1 ELSE 0 END)` form works everywhere. `COUNT(CASE WHEN ... THEN 1 END)` also
works (no `ELSE`, so non-matches are NULL and are not counted).

The important idea is that **all five counts come from a single scan of the table**. Five separate
`SELECT COUNT(*) ... WHERE status = ...` queries would scan five times.

## 1.6: two averages

| Expression | Value | Divides by |
| --- | --- | --- |
| `AVG(commission_pct)` | 0.0825 | 4 employees with a commission |
| `AVG(COALESCE(commission_pct, 0))` | 0.0206 | all 16 employees |

Neither is wrong. For "what commission rate do commissioned staff get?" use the first. For "what is the
commission cost per employee?" use the second. A report should label which one it shows; an unlabelled
"average commission" will be misread.

## 1.7: aggregates over zero rows

`COUNT` returns 0 but `SUM` returns NULL. This is defined by the SQL standard: the sum of an empty set of
values is unknown, not zero. When zero is the correct business answer, as it usually is for money and
quantities, write `COALESCE(SUM(x), 0)`. Check every `SUM` that feeds a dashboard, an API response or
further arithmetic.

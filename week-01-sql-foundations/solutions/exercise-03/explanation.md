# Exercise 3 - Explanation

The whole exercise rests on one rule: **`WHERE` keeps a row only if the condition is TRUE.** FALSE and
UNKNOWN are both discarded, and any comparison involving NULL is UNKNOWN.

## 3.1 and 3.2: testing for NULL

`IS NULL` is the only correct test. `= NULL` is valid syntax that never matches anything. Some databases
accept it without complaint (SQL Server with the legacy `ANSI_NULLS OFF` setting even makes it work),
which is exactly why it survives in old code.

## 3.3: the missing customers

Evaluate `city <> 'Mumbai'` for three customers:

| Customer | city | `city <> 'Mumbai'` | Kept? |
| --- | --- | --- | --- |
| Amit Kumar | Mumbai | FALSE | No |
| John Smith | New York | TRUE | Yes |
| Pooja Nair | NULL | **UNKNOWN** | **No** |

So the naive query returns 16 rows: Pooja and David are lost. Two correct fixes:

```sql
WHERE city <> 'Mumbai' OR city IS NULL
WHERE city IS DISTINCT FROM 'Mumbai'
```

`IS DISTINCT FROM` is in the SQL standard and supported by PostgreSQL and SQL Server 2022+. MySQL uses
`NOT (city <=> 'Mumbai')`. Not every database supports a null-safe operator, so the `OR ... IS NULL`
form is the most portable.

**Which answer is right depends on the business question.** "Customers outside Mumbai" for a marketing
campaign probably should not include people whose city is unknown. The bug is not choosing one or the
other; the bug is not realising you made a choice.

## 3.5: NULL is contagious in arithmetic

`salary * (1 + commission_pct)` is NULL for the 12 employees with no commission, because any arithmetic
involving NULL is NULL. `COALESCE(commission_pct, 0)` substitutes 0.

Whether "no commission" really means 0 is again a business decision. Here it clearly does. For a column
like "discount negotiated," NULL might mean "not yet negotiated," and treating it as 0 would be wrong.

## 3.6: the three predictions

| Query | Rows | Why |
| --- | --- | --- |
| `commission_pct <> 0.10` | 2 | Only Karan (0.05) and Divya (0.08). The 12 NULLs are UNKNOWN |
| `NOT (commission_pct = 0.10)` | 2 | `NOT UNKNOWN` is still UNKNOWN |
| `commission_pct IS DISTINCT FROM 0.10` | 14 | Null-safe: NULL is "distinct from" 0.10, so it is TRUE |

Many people expect the first query to return 14. That gap between intuition and result is why NULL-related
bugs reach production: the query runs, returns plausible numbers, and nobody notices.

## 3.7: what NULL *means*

`employee_id IS NULL` means "online order" in this dataset, but nothing in the schema says so. A reader
might assume it means "data missing" and exclude those orders from a sales report. Senior engineers push
for meanings to be explicit: a `channel` column with values `'online'` and `'sales_rep'` is
self-documenting, and NULL can then go back to meaning "unknown."

## 3.8: `NULLIF` as a division guard

```sql
quantity * unit_price / NULLIF(quantity, 0)
```

`NULLIF(quantity, 0)` returns NULL when quantity is 0, and dividing by NULL gives NULL instead of an error.
One bad row would otherwise make an entire report fail. The idiom `x / NULLIF(y, 0)` is worth memorising;
you will use it in nearly every ratio calculation in Week 02.

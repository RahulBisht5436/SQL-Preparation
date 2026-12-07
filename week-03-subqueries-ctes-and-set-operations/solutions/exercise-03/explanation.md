# Exercise 3 - Explanation

This exercise is about a bug that fails silently. A `NOT IN` against a column containing even one NULL
returns no rows at all: no error, no warning, just an empty result that looks plausible.

## Why the original query returns 0 rows

```sql
WHERE customer_id NOT IN (SELECT referred_by_customer_id FROM customers)
```

The subquery returns the referrer ids (1, 2, 3, 5, 6 and 13, some more than once) **plus a NULL for
every customer who was not referred**. For customer 4, the condition expands to:

```
4 <> 1 AND 4 <> 2 AND 4 <> 3 AND ... AND 4 <> NULL
TRUE   AND TRUE   AND TRUE   AND ... AND UNKNOWN     =  UNKNOWN
```

`WHERE` keeps only rows where the condition is TRUE, so customer 4 is dropped, and so is every other
customer. With three-valued logic, `AND` with UNKNOWN can be FALSE or UNKNOWN but **never** TRUE.

```mermaid
graph TD
    A["x NOT IN (list)"] --> B{"x equals a list value?"}
    B -->|yes| F["FALSE: row removed"]
    B -->|no| C{"list contains NULL?"}
    C -->|no| T["TRUE: row kept"]
    C -->|yes| U["UNKNOWN: row removed"]
```

`IN` does not have this problem in practice: `4 IN (1, NULL)` is UNKNOWN, which is filtered out just as
FALSE would be. Only the negation turns "I don't know" into "nothing matches".

## Three correct fixes (3.1 to 3.3)

| Fix | Code | Notes |
| --- | --- | --- |
| `NOT EXISTS` | `WHERE NOT EXISTS (SELECT 1 FROM customers r WHERE r.referred_by_customer_id = c.customer_id)` | **Recommended.** Never returns UNKNOWN, planned as an anti-join |
| `NOT IN` + filter | `NOT IN (SELECT ... WHERE referred_by_customer_id IS NOT NULL)` | Correct, but every future maintainer must remember the filter |
| `LEFT JOIN` anti-join | `LEFT JOIN customers r ON r.referred_by_customer_id = c.customer_id WHERE r.customer_id IS NULL` | Correct; test a NOT NULL column of the right table (here its primary key) |

All three return the same 14 customers. In PostgreSQL, `NOT EXISTS` and the `LEFT JOIN` version
usually produce the same "Hash Anti Join" plan. `NOT IN` with a subquery often **cannot** be turned into
an anti-join, precisely because of the NULL semantics, and may be much slower on large tables.

## 3.4 and 3.5: the same trap elsewhere

- `employees.manager_id` is NULL for the CEO, so `NOT IN (SELECT manager_id FROM employees)` returns 0
  rows. The correct answer is 9 employees.
- `employees.department_id` is NULL for Tanvi, so `NOT IN (SELECT department_id FROM employees)` also
  returns 0 rows. The correct answer is Legal.

The pattern: **any nullable column used in `NOT IN` is a bug waiting to happen**, even if it contains no
NULLs today.

## 3.6: when `NOT IN` is safe

`order_items.product_id` is declared `NOT NULL`, so the subquery can never produce a NULL and `NOT IN`
is correct (16 products). The safety comes from the **constraint**, not from the current data. If you
are not sure, check `\d order_items` in psql, or just use `NOT EXISTS`.

## The senior rule

Default to `NOT EXISTS` for "rows with no match". It is correct regardless of NULLs, it reads the way the
requirement is phrased, and it gives the planner the most freedom.

# Exercise 1 - Explanation

A subquery is just a query used where a value, a list or a table is expected. The *shape* of its result
decides where it can go.

| Subquery returns | Name | Where it can appear | Used in |
| --- | --- | --- | --- |
| One row, one column | Scalar | Anywhere a single value can: `SELECT`, `WHERE`, `HAVING` | 1.1, 1.2, 1.6 |
| One column, many rows | List | After `IN`, `NOT IN`, `= ANY`, `> ALL` | 1.3, 1.4, 1.5 |
| Many rows and columns | Table (derived table) | In `FROM`, with an alias | 1.7 |

## 1.1 and 1.2: scalar subqueries

```sql
WHERE salary > (SELECT AVG(salary) FROM employees)
```

The subquery does not depend on the outer row, so PostgreSQL evaluates it **once** and reuses the value
(you will see it as an `InitPlan` in `EXPLAIN`). The average is 101125, and 6 employees earn more.

If a scalar subquery returns **more than one row**, the query fails at runtime with
`more than one row returned by a subquery used as an expression`. If it returns **zero rows**, it yields
NULL, and any comparison with NULL is UNKNOWN, so the outer row is filtered out without any error.

## 1.3: `> ALL` versus `MAX`

```sql
WHERE unit_price > ALL (SELECT unit_price FROM products WHERE category_id = 4)
WHERE unit_price >     (SELECT MAX(unit_price) FROM products WHERE category_id = 4)
```

Both return the same 9 products here, but they differ at the edges:

| Inner result | `> ALL (...)` | `> (SELECT MAX ...)` |
| --- | --- | --- |
| Empty | TRUE for every row (vacuous truth) | `MAX` is NULL, so no rows |
| Contains a NULL | Never TRUE (UNKNOWN) | `MAX` ignores NULLs, so normal result |

Prefer `MAX` for readability unless you specifically want the "empty means everything" behaviour.

## 1.4 and 1.5: `IN` with a list

`IN (subquery)` is a **semi-join**: each outer row is kept once if at least one match exists, however
many matches there are. That is why customer 1 appears once even though they have 4 orders. Writing it as
a plain `JOIN` would return 4 rows for customer 1 and need a `DISTINCT` to fix it.

## 1.6: "the latest" without `LIMIT`

`WHERE order_date = (SELECT MAX(order_date) FROM orders)` returns **every** order at the latest
timestamp. `ORDER BY order_date DESC LIMIT 1` returns an arbitrary one of them. When ties are possible
and matter, the subquery version is more honest; Week 04 shows `RANK()` as a third option.

## 1.7: a derived table, and the "average of what?" question

```sql
SELECT ROUND(AVG(order_value), 2)
FROM  (SELECT order_id, SUM(quantity * unit_price * (1 - discount)) AS order_value
       FROM order_items GROUP BY order_id) AS per_order;
```

Result: `791.60` over 30 orders.

`AVG(quantity * unit_price * (1 - discount))` over `order_items` directly gives the average **line**
value (53 lines), which is a different question. Whenever you average, ask "one value per *what*?" and
aggregate to that grain first. This is the same grain idea as the Week 02 fan-out trap.

PostgreSQL requires an alias on a derived table (`AS per_order`) before version 16; giving one is
good practice anyway.

## Common mistakes

- Hard-coding the average (`WHERE salary > 101125`). It is wrong the moment the data changes.
- `=` with a subquery that can return several rows. Use `IN` or make the subquery provably single-row.
- Forgetting that a scalar subquery returning no rows becomes NULL, not 0.

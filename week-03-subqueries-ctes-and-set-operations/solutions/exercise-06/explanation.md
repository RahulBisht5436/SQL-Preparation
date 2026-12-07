# Exercise 6 - Explanation

Joins combine tables **side by side** (more columns). Set operations combine result sets **one on top of
the other** (more or fewer rows). They treat each row as a whole value.

```mermaid
graph LR
    subgraph setUnion ["A UNION B"]
      U["rows in A or B<br/>(duplicates removed)"]
    end
    subgraph setIntersect ["A INTERSECT B"]
      I["rows in both"]
    end
    subgraph setExcept ["A EXCEPT B"]
      E["rows in A, not in B"]
    end
```

## The rules

- Both sides must have the **same number of columns**, with compatible types, matched **by position**,
  not by name. The result takes its column names from the first query.
- `UNION`, `INTERSECT` and `EXCEPT` remove duplicates. The `ALL` variants keep them.
- An `ORDER BY` at the end applies to the **combined** result, and can only use output column names or
  positions.
- Set operations compare rows with "is not distinct from" semantics: two NULLs count as equal. This is
  different from `=` in a `WHERE` clause.
- Precedence: `INTERSECT` binds tighter than `UNION` and `EXCEPT`. Use parentheses when you mix them.

## 6.1 to 6.3: cohort membership

| Question | Operation | Result |
| --- | --- | --- |
| Ordered in 2023 **and** 2024 | `INTERSECT` | 9 customers |
| Ordered in 2023, **not** 2024 (churned) | 2023 `EXCEPT` 2024 | customer 8 |
| Ordered in 2024, **not** 2023 (new) | 2024 `EXCEPT` 2023 | 7 customers |

`EXCEPT` is not symmetric: swapping the sides answers a different question. Note how the result is a
**set** of customer ids even though customers have several orders per year; the implicit `DISTINCT`
is exactly what we want here.

The same answers can be written with `EXISTS` / `NOT EXISTS`, which is more flexible when you need other
columns. Set operations are clearer when you are comparing two lists of the same thing.

## 6.4: `UNION ALL` for disjoint inputs

Employees and customers are separate populations, and the `kind` column makes every row distinct
anyway. `UNION` would sort or hash all 36 rows to remove duplicates that cannot exist. **Use `UNION ALL`
unless you need de-duplication**, and when you do use `UNION`, be able to say which duplicates you
expect.

## 6.5: when `UNION` is right

The same city appears several times (several customers share a city, and a city can host both
customers and a department office). `UNION` returns 16 distinct cities; `UNION ALL` would return 23 rows. Two customers and one department have no
city, which is why both sides filter `IS NOT NULL`. Without the filters, the result would contain a
single NULL row, since `UNION` treats NULLs as equal.

## 6.6: orders with items but no payment

`SELECT order_id FROM order_items EXCEPT SELECT order_id FROM payments`

Five orders: the two cancelled ones never paid, and three pending ones have not paid yet. Order 29 is
pending but prepaid, so it is not in the list. This is a compact reconciliation check.

## 6.7: comparing tuples

`SELECT product_id, unit_price FROM order_items EXCEPT SELECT product_id, unit_price FROM products`

The comparison is on the **pair** of columns. The 4 rows are prices charged at checkout that differ from
today's list price (for example, the UltraBook was charged at 1249.00 against a list price of 1299.00). That is
legitimate: order lines store the price **at the time of sale** precisely so that history does not change
when the catalogue does. Never compute historical revenue from `products.unit_price`.

## Portability

| Feature | PostgreSQL | MySQL | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| `UNION [ALL]` | Yes | Yes | Yes | Yes |
| `INTERSECT`, `EXCEPT` | Yes | 8.0.31+ | Yes | Yes (`MINUS` before 21c) |
| `INTERSECT ALL`, `EXCEPT ALL` | Yes | 8.0.31+ | No | 21c+ |

## Common mistakes

- Columns in a different order on each side. If the types happen to be compatible, you get wrong data
  without any error.
- `UNION` where `UNION ALL` was meant, silently removing legitimate duplicate rows (two identical order
  lines, for example).
- Putting `ORDER BY` on the first query instead of at the very end.

# Exercise 2 - Explanation

A **correlated** subquery refers to a column of the outer query, so logically it runs once per outer
row. This exercise is about recognising when that is what you want, and which form to use.

```mermaid
graph LR
    O["Outer row<br/>e.department_id = 3"] --> S["Inner query runs with 3<br/>AVG(salary) WHERE department_id = 3"]
    S --> R["77600"]
    R --> C{"e.salary > 77600?"}
    C -->|yes| K["Keep row"]
    C -->|no| D["Discard row"]
```

## 2.1: per-group comparison

```sql
WHERE e.salary > (SELECT AVG(e2.salary) FROM employees e2
                  WHERE  e2.department_id = e.department_id)
```

5 rows. **Tanvi is missing** because her `department_id` is NULL: the inner `WHERE e2.department_id = NULL`
matches nothing, `AVG` over zero rows is NULL, and `85000 > NULL` is UNKNOWN. If she should be compared
with "other unassigned employees", use `IS NOT DISTINCT FROM` instead of `=`.

PostgreSQL does not literally rerun the subquery 16 times if it can avoid it, but you should reason as if
it did. Week 04 solves the same problem with `AVG(salary) OVER (PARTITION BY department_id)`, which reads
the table once.

## 2.2: latest row per group

`WHERE o.order_date = (SELECT MAX(o2.order_date) FROM orders o2 WHERE o2.customer_id = o.customer_id)`

This is the classic "greatest-n-per-group" problem. Three common solutions:

| Approach | Ties | Notes |
| --- | --- | --- |
| Correlated `MAX` (this solution) | Returns all tied rows | Portable, easy to read |
| `DISTINCT ON (customer_id) ... ORDER BY customer_id, order_date DESC` | Returns one row | PostgreSQL only, very concise |
| `ROW_NUMBER() OVER (PARTITION BY ...)` (Week 04) | Returns one row (or use `RANK`) | Portable, most flexible |

## 2.3 and 2.4: `EXISTS` and `NOT EXISTS`

`EXISTS (subquery)` is TRUE as soon as the subquery produces **one** row; what it selects does not
matter, which is why the convention is `SELECT 1`. It never returns UNKNOWN, so `NOT EXISTS` has none of
the NULL problems of `NOT IN` (Exercise 3).

The planner turns `EXISTS` into a **semi-join** and `NOT EXISTS` into an **anti-join**. With an index on
`orders(customer_id)` both are efficient on large tables.

## 2.5: scalar subquery in the `SELECT` list

`(SELECT COUNT(*) FROM employees r WHERE r.manager_id = e.employee_id) AS direct_reports`

`COUNT(*)` over zero rows is 0, so leaf employees correctly show 0 without a `COALESCE`. Compare with the
`LEFT JOIN ... GROUP BY` version from Week 02, where you had to remember `COUNT(r.employee_id)` instead of
`COUNT(*)`. A scalar subquery is often the clearest way to add **one** derived number per row; for several
numbers from the same child table, a join or a `LATERAL` is cheaper.

## 2.6: relational division with double `NOT EXISTS`

"Customers who bought from **every** Electronics sub-category" is equivalent to:

> there is **no** Electronics sub-category for which there is **no** purchase by this customer.

```sql
WHERE NOT EXISTS (                         -- no sub-category ...
        SELECT 1 FROM categories cat
        WHERE  cat.parent_category_id = (SELECT category_id FROM categories WHERE name = 'Electronics')
          AND  NOT EXISTS (                -- ... that this customer has not bought from
                 SELECT 1 FROM orders o JOIN order_items oi ... JOIN products p ...
                 WHERE o.customer_id = c.customer_id AND p.category_id = cat.category_id))
```

Only Neha Gupta (customer 2) qualifies: she bought a laptop, a phone and headphones.

The alternative is counting: `GROUP BY customer HAVING COUNT(DISTINCT p.category_id) = (SELECT COUNT(*)
FROM sub-categories)`. It is easier to read, but you must restrict the counted categories to the
sub-categories you care about, or a customer who also bought a book would have too many.

## 2.7: top-N per group with `LATERAL`

```sql
FROM categories c
CROSS JOIN LATERAL (SELECT name, unit_price FROM products
                    WHERE  products.category_id = c.category_id
                    ORDER  BY unit_price DESC, product_id
                    LIMIT  2) AS p
```

A `LATERAL` subquery in `FROM` may refer to tables listed before it, so it runs once per category and
can use `ORDER BY` and `LIMIT`. That is something a plain derived table cannot do per row.

- `CROSS JOIN LATERAL` drops categories where the subquery returns nothing (Toys has no products). Use
  `LEFT JOIN LATERAL (...) ON TRUE` to keep them.
- `product_id` in the `ORDER BY` makes the result deterministic if two products share a price.
- With an index on `products(category_id, unit_price DESC)`, each lateral call reads only two index
  entries. On a large table this is often faster than the window-function version.

## Common mistakes

- Forgetting the correlation (`WHERE e2.department_id = e.department_id`), which turns 2.1 into
  "compare with the company average".
- Using the same alias inside and outside (`employees e` twice). The inner `e` then hides the outer one,
  and the subquery is no longer correlated.
- Solving 2.6 with `IN` (which means "bought from **any** sub-category").

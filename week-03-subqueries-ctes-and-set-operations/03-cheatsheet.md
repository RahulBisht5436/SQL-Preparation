# Week 03 Cheatsheet - Subqueries, CTEs and Set Operations

## Subquery shapes

```sql
-- Scalar: one value (NULL if no rows, error if 2+ rows)
SELECT * FROM employees WHERE salary > (SELECT AVG(salary) FROM employees);
SELECT name, unit_price - (SELECT AVG(unit_price) FROM products) AS diff FROM products;

-- List: one column, many rows
SELECT * FROM orders WHERE customer_id IN (SELECT customer_id FROM customers WHERE country = 'India');
SELECT * FROM products WHERE unit_price > ALL (SELECT unit_price FROM products WHERE category_id = 4);

-- Table (derived table): alias recommended (required before PostgreSQL 16)
SELECT AVG(v) FROM (SELECT order_id, SUM(quantity * unit_price) AS v
                    FROM order_items GROUP BY order_id) AS t;

-- Row: several columns at once
SELECT * FROM orders WHERE (customer_id, order_date) IN
       (SELECT customer_id, MAX(order_date) FROM orders GROUP BY customer_id);
```

## Correlated subqueries

```sql
-- Compare with a per-group value
SELECT * FROM employees e
WHERE  salary > (SELECT AVG(salary) FROM employees e2 WHERE e2.department_id = e.department_id);

-- One derived number per row
SELECT e.*, (SELECT COUNT(*) FROM employees r WHERE r.manager_id = e.employee_id) AS reports
FROM   employees e;
```

## Semi-joins and anti-joins

| Need | Write | Avoid |
| --- | --- | --- |
| Rows with a match | `WHERE EXISTS (SELECT 1 FROM b WHERE b.a_id = a.id)` or `IN` | `JOIN` + `DISTINCT` |
| Rows with no match | `WHERE NOT EXISTS (SELECT 1 FROM b WHERE b.a_id = a.id)` | `NOT IN` on a nullable column |
| Rows with no match (join form) | `LEFT JOIN b ON b.a_id = a.id WHERE b.id IS NULL` | Testing a nullable column of `b` |
| Bought from every X (division) | Double `NOT EXISTS`, or `HAVING COUNT(DISTINCT x) = (SELECT COUNT(*) ...)` | `IN` (means "any") |

```sql
-- The trap: 0 rows if the subquery returns any NULL
WHERE id NOT IN (SELECT nullable_col FROM t)
-- Safe versions
WHERE NOT EXISTS (SELECT 1 FROM t WHERE t.nullable_col = outer.id)
WHERE id NOT IN (SELECT nullable_col FROM t WHERE nullable_col IS NOT NULL)
```

## CTEs

```sql
WITH step1 AS (                         -- one row per order
    SELECT order_id, SUM(...) AS order_value FROM order_items GROUP BY order_id
),
step2 AS (                              -- may refer to step1
    SELECT * FROM step1 WHERE order_value > 1000
)
SELECT * FROM step2;                    -- CTEs exist for this one statement only

-- PostgreSQL 12+: control inlining
WITH x AS MATERIALIZED     (...)        -- compute once, store
WITH x AS NOT MATERIALIZED (...)        -- inline into each reference
```

## Recursive CTEs

```sql
WITH RECURSIVE tree AS (
    SELECT category_id, name::text AS path, 1 AS depth          -- anchor (cast to fix the type)
    FROM   categories WHERE parent_category_id IS NULL
    UNION ALL
    SELECT c.category_id, t.path || ' > ' || c.name, t.depth + 1        -- recursive member
    FROM   categories c JOIN tree t ON c.parent_category_id = t.category_id   -- walk DOWN
)
SELECT * FROM tree ORDER BY path;

-- Walk UP: anchor on the leaf, join ON parent.category_id = chain.parent_category_id
-- Generate rows:
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 10) SELECT i FROM n;
```

**Cycle protection** (PostgreSQL 14+):

```sql
WITH RECURSIVE org AS (
    SELECT employee_id, manager_id FROM employees WHERE manager_id IS NULL
    UNION ALL
    SELECT e.employee_id, e.manager_id FROM employees e JOIN org o ON e.manager_id = o.employee_id
) CYCLE employee_id SET is_cycle USING visited
SELECT * FROM org WHERE NOT is_cycle;
```

Older versions: carry `ARRAY[employee_id] AS visited` and add `WHERE NOT e.employee_id = ANY(o.visited)`.

## Set operations

```sql
SELECT customer_id FROM orders WHERE order_date <  '2024-01-01'
INTERSECT                                    -- in both
SELECT customer_id FROM orders WHERE order_date >= '2024-01-01';

a UNION     b   -- in either, duplicates removed (sort/hash cost)
a UNION ALL b   -- everything, duplicates kept (cheap; the default choice)
a EXCEPT    b   -- in a, not in b (order matters)

-- Regression test for a refactor: both must return 0 rows
(old_query) EXCEPT (new_query);
(new_query) EXCEPT (old_query);
```

Rules: same column count, compatible types, matched **by position**; names come from the first query;
one `ORDER BY` at the end; NULLs compare equal; `INTERSECT` binds tighter than `UNION`/`EXCEPT`.

## LATERAL

```sql
-- Top N per group
SELECT c.name, p.*
FROM   categories c
CROSS  JOIN LATERAL (SELECT name, unit_price FROM products
                     WHERE category_id = c.category_id
                     ORDER BY unit_price DESC LIMIT 2) p;

-- Keep outer rows with no match
LEFT JOIN LATERAL (...) p ON TRUE

-- Nth row per group
LEFT JOIN LATERAL (SELECT order_date FROM orders o WHERE o.customer_id = c.customer_id
                   ORDER BY order_date OFFSET 1 LIMIT 1) second ON TRUE
```

## Which tool?

| Question | Tool |
| --- | --- |
| Compare with a global aggregate | Scalar subquery |
| Compare with a per-group aggregate | Correlated subquery (or a window function, Week 04) |
| Does a related row exist? | `EXISTS` / `NOT EXISTS` |
| Need columns from the related table | `JOIN` (check the grain) |
| Latest / top N per group | `LATERAL ... LIMIT`, `DISTINCT ON`, or `ROW_NUMBER` (Week 04) |
| More than ~3 logical steps | CTE pipeline |
| Hierarchy or graph of unknown depth | `WITH RECURSIVE` |
| Compare two lists of the same thing | `INTERSECT` / `EXCEPT` |
| Stack two populations into one list | `UNION ALL` |

## Reading EXPLAIN for subqueries

| Node | Meaning |
| --- | --- |
| `InitPlan` | Non-correlated subquery, evaluated once |
| `SubPlan` | Correlated subquery, evaluated per outer row (watch out at scale) |
| `hashed SubPlan` | `IN`/`NOT IN` list built once into a hash table |
| `Hash Semi Join` / `Nested Loop Semi Join` | `IN` / `EXISTS` turned into a join |
| `Hash Anti Join` | `NOT EXISTS` or `LEFT JOIN ... IS NULL` |
| `CTE Scan` | A materialised CTE being read |
| `Recursive Union` + `WorkTable Scan` | A recursive CTE |

## Dialect differences for this week

| Feature | PostgreSQL | MySQL 8 | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| CTEs | `WITH` | `WITH` | `WITH` | `WITH` |
| Recursive CTE keyword | `WITH RECURSIVE` (required) | `WITH RECURSIVE` (required) | `WITH` (no keyword) | `WITH` (no keyword), or `CONNECT BY` |
| CTE materialisation | Inlined if used once (12+); hints `MATERIALIZED` | Optimizer decides | Always inlined | Optimizer decides; `/*+ MATERIALIZE */` hint |
| Cycle detection | `CYCLE` clause (14+) | Manual | `MAXRECURSION` option (default 100) | `CYCLE` clause, `NOCYCLE` with `CONNECT BY` |
| `LATERAL` | `LATERAL` | `LATERAL` (8.0.14+) | `CROSS APPLY` / `OUTER APPLY` | `LATERAL`, `CROSS APPLY` (12c+) |
| `INTERSECT` / `EXCEPT` | Yes | 8.0.31+ | Yes | Yes (`MINUS`; `EXCEPT` from 21c) |
| Derived-table alias | Optional (16+) | Required | Required | Optional |
| Data-modifying CTEs | Yes | No | `OUTPUT` clause instead | No |
| `DISTINCT ON` | Yes | No | No | No |

# Week 02 Cheatsheet - Aggregations and Joins

## Aggregate functions

| Function | Counts / computes | Over zero rows |
| --- | --- | --- |
| `COUNT(*)` | Rows | `0` |
| `COUNT(col)` | Non-NULL values | `0` |
| `COUNT(DISTINCT col)` | Distinct non-NULL values | `0` |
| `SUM(col)` | Total of non-NULL values | `NULL` |
| `AVG(col)` | Mean of non-NULL values | `NULL` |
| `MIN(col)` / `MAX(col)` | Smallest / largest non-NULL | `NULL` |
| `STRING_AGG(col, ', ' ORDER BY col)` | Concatenated values | `NULL` |
| `BOOL_AND(cond)` / `BOOL_OR(cond)` | All / any true (PostgreSQL) | `NULL` |

```sql
COALESCE(SUM(x), 0)                                  -- zero instead of NULL
COUNT(*) FILTER (WHERE status = 'delivered')         -- conditional (PostgreSQL, SQLite)
SUM(CASE WHEN status = 'delivered' THEN 1 ELSE 0 END) -- conditional (everywhere)
AVG(CASE WHEN cond THEN 1.0 ELSE 0 END)              -- share of rows matching cond
ROUND(100.0 * COUNT(*) FILTER (WHERE cond) / NULLIF(COUNT(*), 0), 1)   -- percentage
```

## GROUP BY and HAVING

```sql
SELECT   dept_id, COUNT(*) AS n, AVG(salary)
FROM     employees
WHERE    hire_date >= '2020-01-01'     -- filter ROWS (before grouping)
GROUP BY dept_id
HAVING   COUNT(*) >= 2                 -- filter GROUPS (after aggregating)
ORDER BY n DESC;
```

- Every selected column is either grouped or aggregated (or functionally dependent on a grouped primary key).
- Time buckets: `GROUP BY DATE_TRUNC('month', ts)`.
- NULLs form one group.
- `GROUP BY 1, 2` (by position) works in PostgreSQL and MySQL; fine for ad-hoc queries, fragile in code.

## Join types

```sql
FROM a JOIN b       ON b.a_id = a.id     -- INNER: matched pairs only
FROM a LEFT JOIN b  ON b.a_id = a.id     -- all of a; b columns NULL when unmatched
FROM a RIGHT JOIN b ON b.a_id = a.id     -- all of b (prefer swapping to LEFT)
FROM a FULL JOIN b  ON b.a_id = a.id     -- all of both (not in MySQL)
FROM a CROSS JOIN b                      -- every combination
FROM t x JOIN t y   ON y.id = x.parent_id   -- self join
FROM a JOIN b       ON a.v BETWEEN b.lo AND b.hi   -- non-equi join
FROM a JOIN b USING (id)                 -- shorthand when names match
```

## Patterns

**Count children, including zero**

```sql
SELECT p.id, COUNT(c.id) AS children          -- COUNT(c.id), never COUNT(*)
FROM   parent p LEFT JOIN child c ON c.parent_id = p.id
GROUP  BY p.id;
```

**Anti-join: rows in A with no match in B**

```sql
SELECT a.* FROM a LEFT JOIN b ON b.a_id = a.id WHERE b.id IS NULL;
-- or (Week 03): WHERE NOT EXISTS (SELECT 1 FROM b WHERE b.a_id = a.id)
```

**Filter the optional side of a LEFT JOIN: in ON, not WHERE**

```sql
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
                  AND o.status = 'delivered'
```

**Complete grid, zeros for missing combinations**

```sql
FROM dim1 CROSS JOIN dim2
LEFT JOIN facts f ON f.dim1 = dim1.key AND f.dim2 = dim2.key
-- then COALESCE(SUM(f.x), 0)
```

**Avoid fan-out: aggregate children to the parent's grain first**

```sql
SELECT o.id, i.items_total, COALESCE(p.paid, 0) AS paid
FROM   orders o
JOIN  (SELECT order_id, SUM(amount) AS items_total FROM order_items GROUP BY order_id) i ON i.order_id = o.id
LEFT  JOIN (SELECT order_id, SUM(amount) AS paid FROM payments GROUP BY order_id) p ON p.order_id = o.id;
```

**Inline lookup table**

```sql
JOIN (VALUES ('a', 1), ('b', 2)) AS lookup (code, value) ON lookup.code = t.code
```

## Grain checklist (before every aggregate over a join)

1. What does one row represent after the joins? Say it in one sentence.
2. Does any join go from "one" to "many"? Then columns from the "one" side repeat.
3. Are there two independent "many" joins from the same parent? Then you have fan-out. Pre-aggregate.
4. Does any `INNER JOIN` use a nullable foreign key? Then rows may be dropped. Consider `LEFT JOIN`.
5. Verify the total against an independent number.

## Reading EXPLAIN (preview)

| Node | Meaning |
| --- | --- |
| `Seq Scan` | Read the whole table |
| `Index Scan` | Look up rows through an index |
| `Nested Loop` | For each outer row, probe the inner side |
| `Hash Join` + `Hash` | Build a hash table on one side, probe it with the other |
| `Merge Join` | Walk two sorted inputs together |
| `HashAggregate` | GROUP BY using a hash table |
| `GroupAggregate` | GROUP BY over sorted input |

## Dialect differences for this week

| Feature | PostgreSQL | MySQL 8 | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| `FILTER (WHERE ...)` | Yes | No (use `CASE`) | No (use `CASE`) | No (use `CASE`) |
| `FULL OUTER JOIN` | Yes | No (emulate with `LEFT` + `UNION` + anti-join) | Yes | Yes |
| String aggregation | `STRING_AGG(x, ',')` | `GROUP_CONCAT(x)` | `STRING_AGG(x, ',')` (2017+) | `LISTAGG(x, ',')` |
| Non-grouped columns allowed | Only if functionally dependent on grouped PK | Only with `ONLY_FULL_GROUP_BY` disabled (do not) | No | No |
| `GROUP BY` alias | Yes | Yes | No | Yes (23ai+) |
| `GROUP BY` position (`GROUP BY 1`) | Yes | Yes | No | Yes (23ai+, with a setting) |
| Integer `AVG` | Returns numeric | Returns decimal | **Returns integer** for integer input | Returns number |
| Inline rows | `(VALUES (...)) AS t (c1, c2)` | `VALUES ROW(...)` (8.0.19+) | `(VALUES (...)) AS t (c1, c2)` | `SELECT ... FROM dual UNION ALL ...` |

The SQL Server `AVG` behaviour is a classic migration bug: `AVG(int_column)` truncates. Write
`AVG(CAST(col AS DECIMAL(10,2)))` or `AVG(col * 1.0)` there.

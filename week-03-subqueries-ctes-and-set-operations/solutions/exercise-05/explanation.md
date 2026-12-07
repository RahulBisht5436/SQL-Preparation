# Exercise 5 - Explanation

A recursive CTE is the SQL way of saying "start here, then keep applying this step until nothing new
appears". It is how you query hierarchies of unknown depth (org charts, category trees, bills of
materials) and generate rows that are not stored anywhere.

## How it executes

```mermaid
graph TD
    A["Run the anchor<br/>(manager_id IS NULL: Aarav)"] --> W["Working table = anchor rows<br/>Result = anchor rows"]
    W --> R["Run the recursive member<br/>joining employees to the working table"]
    R --> Q{"New rows?"}
    Q -->|yes| N["Append to result<br/>Working table = new rows only"]
    N --> R
    Q -->|no| S["Stop: return the result"]
```

The recursive member only ever sees the rows produced by the **previous** iteration, not the whole
result so far. For the org chart that means: iteration 1 finds Aarav's direct reports, iteration 2 their
reports, and so on, until a level has no reports.

## 5.1: the termination condition

```sql
WITH RECURSIVE numbers (n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM numbers WHERE n < 10
)
```

Remove `WHERE n < 10` and the query never ends. In psql press Ctrl+C. In application code always set
`statement_timeout` so a runaway query cannot hold a connection forever.

## 5.2: level and path

- `1 AS level` in the anchor and `o.level + 1` in the recursive member give the depth.
- `first_name::text AS path` is required. The anchor's column type fixes the CTE's column type; without
  the cast, the type is `varchar(50)`, the concatenation in the recursive member is an unlimited-length
  string, and PostgreSQL rejects the mismatch: `recursive query "org" column 5 has type character
  varying(50) in non-recursive term but type character varying overall`.
- Sorting by `path` produces a readable tree because each child's path starts with its parent's path.

## 5.3 and 5.4: walking down and walking up

The only difference is the join direction:

| Direction | Anchor | Join in the recursive member |
| --- | --- | --- |
| Down (everyone under Priya) | `WHERE manager_id = 2` | `e.manager_id = t.employee_id` |
| Up (Vikram's chain) | `WHERE employee_id = 5` | `m.employee_id = c.manager_id` |

5.3 starts from Priya's **reports**, not Priya herself, so she is not included. Starting from
`employee_id = 2` and filtering her out at the end works too.

## 5.6: team size (transitive closure)

```sql
WITH RECURSIVE reports_to AS (
    SELECT manager_id AS boss_id, employee_id FROM employees WHERE manager_id IS NOT NULL
    UNION ALL
    SELECT e.manager_id, r.employee_id
    FROM   reports_to r JOIN employees e ON e.employee_id = r.boss_id
    WHERE  e.manager_id IS NOT NULL
)
SELECT boss_id, COUNT(*) FROM reports_to GROUP BY boss_id;
```

The CTE produces every (boss, subordinate) pair at any distance: each pair is "pushed up" one manager
per iteration. Aarav ends up with all 15 other employees. This "closure table" idea is also a real
schema design for trees that are read far more often than they change.

## 5.7: generating a calendar

```sql
WITH RECURSIVE months AS (
    SELECT DATE '2024-01-01' AS month
    UNION ALL
    SELECT (month + INTERVAL '1 month')::date FROM months WHERE month < DATE '2024-12-01'
)
```

The `::date` cast keeps the column type stable (`date + interval` is a `timestamp`). In PostgreSQL,
`generate_series('2024-01-01'::date, '2024-12-01', interval '1 month')` does the same in one line; the
recursive version is portable to databases that lack `generate_series`. Then `LEFT JOIN` the facts and
`COALESCE` the gaps to 0, exactly as with the `CROSS JOIN` grid in Week 02. February, September,
November and December 2024 have no completed revenue; the 12 months add up to 6127.55.

## Cycles and safety

The employee and category data form trees, so recursion ends naturally. Real data can contain cycles (A
manages B, B manages A) through a bad update, and then a recursive CTE runs forever. Defences:

- Carry an array of visited ids and stop when you see one again:
  `WHERE NOT e.employee_id = ANY(o.visited)`, with `ARRAY[employee_id]` in the anchor and
  `o.visited || e.employee_id` in the recursive member.
- PostgreSQL 14 and later support `CYCLE employee_id SET is_cycle USING path` for the same purpose.
- Add a depth limit (`WHERE o.level < 50`) as a last resort.
- Use `UNION` instead of `UNION ALL` when duplicate rows can only come from cycles: it discards rows
  already produced, at the cost of a duplicate check every iteration.

## Common mistakes

- Missing the type cast in the anchor (5.2, 5.5).
- Joining in the wrong direction, which returns only the anchor row.
- Forgetting `RECURSIVE` after `WITH` (PostgreSQL requires it if any CTE in the list is recursive).

# Week 03 Solutions

## How to use this folder

Each `exercise-0N/` folder contains `solution.sql` (runnable, with expected results noted) and
`explanation.md` (the reasoning, the alternatives and the common mistakes). The `-- @check` comment above
a query marks it as the reference the [SQL Lab](../../lab/README.md) grades your answer against.

Check your answer against the expected results in [../exercises/README.md](../exercises/README.md)
**before** opening a solution. This week many tasks have two or three correct shapes (subquery, join,
CTE, set operation). When your answer matches but looks different from the solution, read the
explanation anyway: the interesting part is usually *why* one shape is preferred.

## Run a whole solution file

```bash
docker exec -i sql-practice-db psql -U postgres -d sql_practice < week-03-subqueries-ctes-and-set-operations/solutions/exercise-03/solution.sql
```

```powershell
Get-Content week-03-subqueries-ctes-and-set-operations/solutions/exercise-03/solution.sql -Raw | docker exec -i sql-practice-db psql -U postgres -d sql_practice
```

## Contents

| Folder | Exercise |
| --- | --- |
| [exercise-01/](exercise-01/) | Subqueries as values and lists |
| [exercise-02/](exercise-02/) | Correlated subqueries, EXISTS and LATERAL |
| [exercise-03/](exercise-03/) | The NOT IN trap |
| [exercise-04/](exercise-04/) | Refactor with CTEs |
| [exercise-05/](exercise-05/) | Recursive CTEs |
| [exercise-06/](exercise-06/) | Set operations |
| [exercise-07/](exercise-07/) | Mini-capstone: first and second orders |

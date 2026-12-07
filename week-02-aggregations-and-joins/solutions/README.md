# Week 02 Solutions

## How to use this folder

Each `exercise-0N/` folder contains `solution.sql` (runnable, with expected results noted) and
`explanation.md` (the reasoning, the alternatives and the common mistakes). The `-- @check` comment above
a query marks it as the reference the [SQL Lab](../../lab/README.md) grades your answer against.

Check your answer against the expected results in [../exercises/README.md](../exercises/README.md)
**before** opening a solution. This week, if your number is different, the most useful thing you can do
is find out *which rows* differ: run both queries without aggregation and compare. That debugging skill is
worth more than the answer itself.

## Run a whole solution file

```bash
docker exec -i sql-practice-db psql -U postgres -d sql_practice < week-02-aggregations-and-joins/solutions/exercise-05/solution.sql
```

```powershell
Get-Content week-02-aggregations-and-joins/solutions/exercise-05/solution.sql -Raw | docker exec -i sql-practice-db psql -U postgres -d sql_practice
```

## Contents

| Folder | Exercise |
| --- | --- |
| [exercise-01/](exercise-01/) | Aggregate functions |
| [exercise-02/](exercise-02/) | GROUP BY and HAVING |
| [exercise-03/](exercise-03/) | INNER and OUTER joins |
| [exercise-04/](exercise-04/) | Self, cross, non-equi and multi-table joins |
| [exercise-05/](exercise-05/) | The fan-out trap |
| [exercise-06/](exercise-06/) | Mini-capstone: business reports |

# Week 04 Solutions

## How to use this folder

Each `exercise-0N/` folder contains `solution.sql` (runnable, with expected results noted) and
`explanation.md` (the reasoning, the alternatives and the common mistakes). The `-- @check` comment above
a query marks it as the reference the [SQL Lab](../../lab/README.md) grades your answer against.

Check your answer against the expected results in [../exercises/README.md](../exercises/README.md)
**before** opening a solution. When a window-function answer is wrong, it is almost always one of three
things: the wrong `PARTITION BY`, a missing tie-break in `ORDER BY`, or the default frame. Check those
first.

## Run a whole solution file

```bash
docker exec -i sql-practice-db psql -U postgres -d sql_practice < week-04-window-functions-and-analytics/solutions/exercise-04/solution.sql
```

```powershell
Get-Content week-04-window-functions-and-analytics/solutions/exercise-04/solution.sql -Raw | docker exec -i sql-practice-db psql -U postgres -d sql_practice
```

## Contents

| Folder | Exercise |
| --- | --- |
| [exercise-01/](exercise-01/) | Aggregates that keep detail |
| [exercise-02/](exercise-02/) | Ranking |
| [exercise-03/](exercise-03/) | Comparing rows |
| [exercise-04/](exercise-04/) | Running totals, moving averages and frames |
| [exercise-05/](exercise-05/) | Classic interview puzzles |
| [exercise-06/](exercise-06/) | Pivots and subtotals |
| [exercise-07/](exercise-07/) | Mini-capstone: RFM segmentation |

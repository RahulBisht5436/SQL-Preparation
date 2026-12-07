# Week 06 Solutions

## How to use this folder

Each `exercise-0N/` folder contains `solution.sql` (runnable, with the expected results and measured
plans noted) and `explanation.md` (why the plan is what it is, the alternatives, and the common
mistakes). The `-- @check` comment above a query marks it as the reference the
[SQL Lab](../../lab/README.md) grades your answer against.

Check your answer against the expected results in [../exercises/README.md](../exercises/README.md)
**before** opening a solution. For the `perf` measurements, compare plan shapes, row counts and
buffers with the solution, not milliseconds: timings depend on your machine and on what is cached.

## Before you start

Build the large dataset once (about 10 seconds, about 280 MB):

```powershell
.\lab.ps1 bigdata      # Windows
./lab.sh bigdata       # macOS / Linux
```

Running it again rebuilds `perf` from scratch, with the same data, and removes every index the
exercises added. Do that whenever you want to repeat an exercise from a clean state.

## Run a solution file

Run solutions **as the learner role**, so that the indexes and statistics they create belong to the
same user as the lab:

```bash
docker exec -i sql-practice-db psql -U learner -d sql_practice < week-06-indexing-and-query-optimization/solutions/exercise-03/solution.sql
```

```powershell
Get-Content week-06-indexing-and-query-optimization/solutions/exercise-03/solution.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
```

Order and dependencies:

- **Exercise 2 assumes a freshly built `perf`**, with no extra indexes. Run it before Exercise 3, or
  rebuild with `bigdata` first.
- **Exercise 3 creates the indexes** that Exercises 6 and 7 use. Exercise 4 creates its own indexes and
  drops them at the end.
- **Exercises 3, 6 and 7 must run through `psql`** (the commands above), not the lab's Run button:
  they use `VACUUM` or `REINDEX ... CONCURRENTLY`, which cannot run inside the single transaction that
  Run uses. Exercises 1, 2, 4 and 5 work either way.
- Statements that write (`EXPLAIN ANALYZE INSERT`, the bulk load in 6.3) run inside
  `BEGIN; ... ROLLBACK;`, so `perf` keeps its million rows.
- Every file is re-runnable.

## Contents

| Folder | Exercise | Leaves behind |
| --- | --- | --- |
| [exercise-01/](exercise-01/) | The indexes you already have | Nothing (catalog queries) |
| [exercise-02/](exercise-02/) | Read plans | Statistics on `public.orders` |
| [exercise-03/](exercise-03/) | Index design for a workload | Four indexes on `perf` |
| [exercise-04/](exercise-04/) | Make the predicate SARGable | `pg_trgm` in schema `extensions` (its indexes are dropped) |
| [exercise-05/](exercise-05/) | Pagination: OFFSET versus keyset | Nothing |
| [exercise-06/](exercise-06/) | When the planner guesses wrong | Extended statistics `perf.customers_city_country` |
| [exercise-07/](exercise-07/) | Mini-capstone: tune ShopSphere's slow pages | Nothing new (rebuilds one bloated index) |

To start over: `.\lab.ps1 bigdata` (or `./lab.sh bigdata`) rebuilds `perf`, and **Reset database**
rebuilds `public`.

# Week 08 Solutions

## How to use this folder

Each `exercise-0N/` folder contains `solution.sql` and `explanation.md` (why it behaves that way, the
alternatives, and the common mistakes). The capstone folder also holds `capstone.sql` (the build
script), `checks.sql` (its automated checks) and `adr.md` (the architecture decision record). The
`-- @check` comment above a query marks it as the reference the [SQL Lab](../../lab/README.md) grades
your answer against.

Check your answer against the expected results in [../exercises/README.md](../exercises/README.md)
**before** opening a solution.

## How each file runs

| Exercise | How to use the file |
| --- | --- |
| 1, 2, 3, 4 | Runs top to bottom in **one** psql session as the learner, on a fresh `mkt`. Statements that fail on purpose are marked "expected error" (left in, or commented out with the error they produce). Task 1.6 includes a two-session timeline to run by hand. |
| 5 | Runs top to bottom on `perf` (build it with `.\lab.ps1 bigdata`). It uses psql's `\timing` and `\gset`, so run it with psql, not the lab editor. |
| 6 | **Step by step.** Terminal commands (`pg_dump`, `pg_restore`, `pgbench`) are given as comments between the SQL steps. Run in one go, the SQL alone would delete seller 3's orders with no backup to restore them from. |
| 7 | Run `capstone.sql`, then `checks.sql`, then the load test and evidence in `solution.sql`. |

Run whole files as the learner, from the repository root:

```powershell
Get-Content week-08-production-sql-and-architecture/solutions/exercise-01/solution.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
```

```bash
docker exec -i sql-practice-db psql -U learner -d sql_practice < week-08-production-sql-and-architecture/solutions/exercise-01/solution.sql
```

## Before you start

Rebuild `mkt` before each of Exercises 1 to 4 and 6. Each exercise adds triggers, grants and policies
that change how later ones behave:

```powershell
Get-Content week-08-production-sql-and-architecture/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
```

The numbers in the solutions were measured on a laptop running Docker Desktop and PostgreSQL 17.
Timings, transactions per second and WAL volumes will differ on your machine; the correctness results
(counts, totals, fingerprints, which statements fail) will not.

## Contents

| Folder | Exercise | Leaves behind |
| --- | --- | --- |
| [exercise-01/](exercise-01/) | Views and materialised views | `public.support_customer_directory`; views and a materialised view in `mkt` |
| [exercise-02/](exercise-02/) | Functions, procedures and triggers | Functions, audit and `updated_at` triggers, a statement-level audit trigger on `mkt.orders`, `mkt.orders_archive` |
| [exercise-03/](exercise-03/) | Roles, least privilege and SQL injection | Grants to `shop_app` and `shop_analyst`, schema `mkt_reporting`, and a **global** default privilege (rebuild `mkt` to undo it) |
| [exercise-04/](exercise-04/) | Row-level security | Policies on `mkt.orders` and `mkt.listings`, an index, a `security_invoker` view |
| [exercise-05/](exercise-05/) | Partitioning | `perf.orders_part` (partitioned) and `perf.orders_flat`; `perf.orders` unchanged |
| [exercise-06/](exercise-06/) | Backup, restore and observability | Two indexes on `mkt.orders`; `/tmp/mkt.dump` inside the database container |
| [exercise-07/](exercise-07/) | Capstone | Schema `market`, rebuilt by `capstone.sql` |

To start over: run `setup.sql` again (for `mkt`), `capstone.sql` again (for `market`), or drop the two
`perf` tables from Exercise 5. **Reset database** rebuilds `public` only.

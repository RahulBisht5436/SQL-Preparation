# Week 07 Solutions

## How to use this folder

Each `exercise-0N/` folder contains `solution.sql` and `explanation.md` (why it behaves that way, the
alternatives, and the common mistakes). Exercises 4 to 6 also contain the fixed `pgbench-*.sql` load
scripts. The `-- @check` comment above a query marks it as the reference the
[SQL Lab](../../lab/README.md) grades your answer against.

Check your answer against the expected results in [../exercises/README.md](../exercises/README.md)
**before** opening a solution.

## Three kinds of solution file

| Exercise | How to use the file |
| --- | --- |
| 1, 6, 7 | Runs top to bottom in **one** psql session. A few statements fail on purpose, and are marked "expected error". |
| 2, 3, 5 | **Timelines** for two sessions. Lines are labelled `/* A1 */`, `/* B1 */`, `/* A2 */`...: run each in the named session, in that order. Running the file in one session executes the steps but shows none of the races. |
| 4 | The SQL for each fix, with the measured results; the load scripts themselves are the `pgbench-*.sql` files next to it. |

Open the sessions with `.\lab.ps1 session` (or `./lab.sh session`) in two terminals. Run whole files
as the learner:

```powershell
Get-Content week-07-transactions-and-concurrency/solutions/exercise-01/solution.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
```

```bash
docker exec -i sql-practice-db psql -U learner -d sql_practice < week-07-transactions-and-concurrency/solutions/exercise-01/solution.sql
```

## Before you start

Build (or rebuild) the practice schema. Rebuilding is also how you start an exercise over:

```powershell
Get-Content week-07-transactions-and-concurrency/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
```

The numbers in the solutions were measured on a laptop running Docker Desktop and PostgreSQL 17.
Transactions per second, deadlock counts and lost-update counts will differ on your machine; whether
the result is *correct* (final stock, `SUM(balance)`, duplicate jobs) will not.

## Contents

| Folder | Exercise | Leaves behind |
| --- | --- | --- |
| [exercise-01/](exercise-01/) | Atomic transfers | One transfer (accounts 1 and 3) and moved stock in `txn` |
| [exercise-02/](exercise-02/) | Reproduce the anomalies | Nothing (each timeline restores what it changes) |
| [exercise-03/](exercise-03/) | Isolation levels and MVCC | Nothing |
| [exercise-04/](exercise-04/) | Fix the lost update | Wireless Mouse stock as the last run left it |
| [exercise-05/](exercise-05/) | Deadlocks and blocking | Nothing (`SUM(balance)` stays `2000.00`) |
| [exercise-06/](exercise-06/) | A job queue in SQL | An index on queued jobs; the queue reset |
| [exercise-07/](exercise-07/) | Mini-capstone: a checkout that cannot oversell | `checkout_requests`, `shop_orders`, `outbox` and `txn.checkout()` |

To start over: run `setup.sql` again. **Reset database** rebuilds `public` only.

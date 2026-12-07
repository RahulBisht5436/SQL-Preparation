# Week 05 Solutions

## How to use this folder

Each `exercise-0N/` folder contains `solution.sql` (runnable, with expected results noted) and
`explanation.md` (the reasoning, the alternatives and the common mistakes). The `-- @check` comment above
a query marks it as the reference the [SQL Lab](../../lab/README.md) grades your answer against.

Check your answer against the expected results in [../exercises/README.md](../exercises/README.md)
**before** opening a solution. Design tasks have more than one good answer: compare your reasoning
with the explanation, and make sure your schema passes the acceptance criteria, rather than matching
the DDL line by line.

## Run a solution file

Run solutions **as the learner role**, so that the schemas they create belong to the same user as the
lab. Either paste the file into the lab and press **Run**, or:

```bash
docker exec -i sql-practice-db psql -U learner -d sql_practice < week-05-database-design-and-normalization/solutions/exercise-02/solution.sql
```

```powershell
Get-Content week-05-database-design-and-normalization/solutions/exercise-02/solution.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
```

Order and dependencies:

- Exercise 3 creates the `testing` helper functions used by Exercises 4 and 5. Run it first.
- Exercise 4 Part B upgrades the `clinic` schema from Exercise 3 and installs `btree_gist`, which
  Exercise 5 needs.
- **Exercise 6 must run through `psql`** (the commands above), not the lab's Run button: it commits
  per batch and uses `CREATE INDEX CONCURRENTLY`, neither of which can run inside the single
  transaction that Run uses.
- Every file is idempotent: running it again rebuilds what it created.

## Contents

| Folder | Exercise | Creates |
| --- | --- | --- |
| [exercise-01/](exercise-01/) | Spot the anomalies | Nothing (queries only) |
| [exercise-02/](exercise-02/) | Normalise to 3NF | Schema `legacy_clean` |
| [exercise-03/](exercise-03/) | Design from requirements: a clinic | Schemas `clinic` and `testing` |
| [exercise-04/](exercise-04/) | Constraints as business rules | Changes to `clinic`; schema `extensions` with `btree_gist` |
| [exercise-05/](exercise-05/) | Extend ShopSphere | Five tables and a view in `public` |
| [exercise-06/](exercise-06/) | A safe migration | Schema `migration_demo` |
| [exercise-07/](exercise-07/) | Mini-capstone: a star schema | Schema `mart` |

To remove everything this week created: `.\lab.ps1 reset` (the `public` tables), then
`DROP SCHEMA IF EXISTS legacy_clean, clinic, testing, migration_demo, mart CASCADE;`

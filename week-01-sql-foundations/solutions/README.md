# Week 01 Solutions

## How to use this folder

Each `exercise-0N/` folder contains:

- `solution.sql` - runnable reference answers, with the expected row count in a comment above each query
- `explanation.md` - why this solution, which alternatives are equally valid, and the mistakes people
  usually make

The `-- @check` comment above a query marks it as the reference the [SQL Lab](../../lab/README.md) grades
your answer against. It is an ordinary comment, so the file still runs anywhere.

**Use them to check your answer, not to produce it.** The expected results in
[../exercises/README.md](../exercises/README.md) are there so you can verify your own work first. If
your query differs from the solution but returns the same rows for the right reason, it is correct.
SQL almost always has several right answers.

A useful discipline: before reading `explanation.md`, write down *your* reasoning in one or two
sentences. The gaps between your reasoning and the explanation are the actual learning.

## Run a whole solution file

```bash
# From the repository root, with the Docker database running
docker exec -i sql-practice-db psql -U postgres -d sql_practice < week-01-sql-foundations/solutions/exercise-02/solution.sql
```

PowerShell does not support `<` redirection; use a pipe instead:

```powershell
Get-Content week-01-sql-foundations/solutions/exercise-02/solution.sql -Raw | docker exec -i sql-practice-db psql -U postgres -d sql_practice
```

## Contents

| Folder | Exercise |
| --- | --- |
| [exercise-01/](exercise-01/) | First queries: choosing columns |
| [exercise-02/](exercise-02/) | Filtering rows with WHERE |
| [exercise-03/](exercise-03/) | NULL and three-valued logic |
| [exercise-04/](exercise-04/) | Sorting, CASE and built-in functions |
| [exercise-05/](exercise-05/) | Changing data safely |
| [exercise-06/](exercise-06/) | Debug six broken queries |

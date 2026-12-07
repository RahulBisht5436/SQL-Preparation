# Getting Started

You need two things: a running **PostgreSQL** database with the ShopSphere data loaded, and a **client**
to type queries into. Option A gives you both, plus automatic answer checking, in about five minutes if
you already have Docker. Everything runs locally from this repository; no external website is needed.

## Why PostgreSQL?

- It is free, open source and runs everywhere.
- It follows the SQL standard more closely than most databases, so what you learn transfers to MySQL,
  SQL Server and Oracle. Each week's cheatsheet lists the differences.
- It supports every feature the course needs, from window functions to row-level security.
- It is one of the most widely used databases in industry, and the default choice for many new services.

## Option A - The SQL Lab in Docker (recommended)

**Prerequisite**: [Docker Desktop](https://docs.docker.com/get-started/get-docker/) installed and
running.

```powershell
# Windows PowerShell
git clone https://github.com/RahulBisht5436/SQL-Preparation.git
cd SQL-Preparation
.\lab.ps1 up
```

```bash
# macOS / Linux / WSL / Git Bash
git clone https://github.com/RahulBisht5436/SQL-Preparation.git
cd SQL-Preparation
./lab.sh up
```

This starts two containers from the `docker-compose.yml` at the repository root:

- `sql-practice-db`: PostgreSQL 17 with the `sql_practice` database. On the first start it runs
  `datasets/01-schema.sql` and `datasets/02-seed.sql` automatically.
- `sql-practice-lab`: the **SQL Lab** at **http://localhost:8080**, a browser SQL editor with every
  auto-checked exercise task of the ready weeks. Its **Check answer** button grades your query against
  the reference solution and tells you what is wrong without revealing the answer.

![SQL Lab](assets/lab-screenshot.png)

The lab can also grade a whole file of answers from the terminal:
`.\lab.ps1 check my-answers\week-01.sql`. How grading works, the answer-file format and the security
model are in [lab/README.md](../lab/README.md).

**Verify**: the lab's header shows *database connected*, or from a terminal:

```bash
docker exec -it sql-practice-db psql -U postgres -d sql_practice -c "SELECT COUNT(*) FROM orders;"
```

Expected output: `30`.

**Prefer a terminal?** Open a psql prompt with `.\lab.ps1 psql` (or
`docker exec -it sql-practice-db psql -U postgres -d sql_practice`). Type `\dt` to list tables,
`\d orders` to describe one, and `\q` to quit.

**Day-to-day commands** (from the repository root; `./lab.sh` on macOS/Linux):

| Task | Command |
| --- | --- |
| Start | `.\lab.ps1 up` (or `docker compose up -d --build`) |
| Stop (keeps data) | `.\lab.ps1 down` |
| Reset to the original data | **Reset database** in the lab, or `.\lab.ps1 reset` |
| Build the Week 06 large dataset (`perf`, 3 million rows) | `.\lab.ps1 bigdata` |
| Open a terminal session as the learner (Weeks 07 and 08) | `.\lab.ps1 session` |
| Open a terminal session as the learner (Weeks 07 and 08) | `.\lab.ps1 session` |
| Delete everything and start from scratch | `.\lab.ps1 wipe`, then `.\lab.ps1 up` |
| Use different ports | Copy `.env.example` to `.env` and set `PG_PORT` / `LAB_PORT` |

**Connection details** for GUI clients:

| Setting | Value |
| --- | --- |
| Host | `localhost` |
| Port | `5432` (or your `PG_PORT`) |
| Database | `sql_practice` |
| User | `postgres` |
| Password | `practice` (or your `POSTGRES_PASSWORD`) |

> **Security note**: both ports are bound to `127.0.0.1`, so the database and the lab are only
> reachable from your own machine, and the default passwords are for local practice only. Never reuse
> them, and never expose a database with a default password to a network.

## Option B - Install PostgreSQL natively

1. Download PostgreSQL 14 or newer from https://www.postgresql.org/download/ (on Windows, the EDB
   installer includes `psql` and pgAdmin).
2. Create the database and load the data:

```bash
psql -U postgres -c "CREATE DATABASE sql_practice;"
psql -U postgres -d sql_practice -f datasets/01-schema.sql
psql -U postgres -d sql_practice -f datasets/02-seed.sql
```

To reset, run the two `-f` commands again; the schema script drops and recreates every table. For
Week 06, also run `psql -U postgres -d sql_practice -f datasets/03-large-dataset.sql` once (about 10
seconds; it builds the `perf` schema).

You can still use the lab's checker with a native install, without Docker for the database. See
"Running the lab without Docker" in [lab/README.md](../lab/README.md#how-it-is-built).

## Choose a client

The SQL Lab is the simplest client for this course. When you want a full tool, use one of these:

| Client | Type | Good for |
| --- | --- | --- |
| `psql` | Terminal, included with PostgreSQL and the Docker image | Fast, scriptable, and what you will meet on servers. Worth learning |
| [DBeaver Community](https://dbeaver.io/) | Free desktop GUI, works with every database | A comfortable all-round GUI with an ER-diagram view |
| [pgAdmin](https://www.pgadmin.org/) | Free PostgreSQL GUI | PostgreSQL-specific administration and a visual `EXPLAIN` |
| VS Code + a PostgreSQL extension | Editor | Keeping your answer files and the query runner in one place |

Whatever you choose, keep your answers in `.sql` files (for example `my-answers/week-01.sql`; that folder
is git-ignored) so you can re-run and revise them. Put `-- @task 2.5` above each answer and
`.\lab.ps1 check my-answers\week-01.sql` grades the whole file.

## Running a solution file

```bash
# bash / zsh
docker exec -i sql-practice-db psql -U postgres -d sql_practice < week-01-sql-foundations/solutions/exercise-01/solution.sql
```

```powershell
# PowerShell
Get-Content week-01-sql-foundations/solutions/exercise-01/solution.sql -Raw | docker exec -i sql-practice-db psql -U postgres -d sql_practice
```

Inside `psql` you can also run a file with `\i path/to/file.sql`. With Docker, the path must be inside
the container, so the commands above are simpler.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `port is already allocated` / `address already in use` | Another program already uses 5432 or 8080 | Set `PG_PORT` / `LAB_PORT` in `.env` (copy `.env.example`), or stop the other program |
| `relation "orders" does not exist` | Connected to the wrong database, or the data was dropped | Connect to `sql_practice`; then `.\lab.ps1 reset` |
| Old data appears after editing the seed | The data loads only into an **empty** volume | `.\lab.ps1 reset` reloads both scripts; `.\lab.ps1 wipe` deletes the volume |
| `password authentication failed` | You changed a password in `.env` after the first start | The superuser password is set when the volume is created; `.\lab.ps1 wipe`, then `up` |
| `failed to connect to the docker API` | Docker Desktop is not running | Start Docker Desktop and wait until it reports that it is running |
| `container name "/sql-practice-db" is already in use` | A container from an older version of this repo (which started the database from `datasets/`) still exists | `docker rm -f sql-practice-db`, then `.\lab.ps1 up` |
| `psql: command not found` | Using Docker without a local install | Use `.\lab.ps1 psql` or `docker exec -it sql-practice-db psql ...` instead |
| `lab.ps1 cannot be loaded because running scripts is disabled` | PowerShell execution policy | `powershell -ExecutionPolicy Bypass -File .\lab.ps1 up` |

## Sanity check

Run this query. If every number matches, you are ready for Week 01.

```sql
SELECT (SELECT COUNT(*) FROM departments) AS departments,   -- 6
       (SELECT COUNT(*) FROM employees)   AS employees,     -- 16
       (SELECT COUNT(*) FROM customers)   AS customers,     -- 20
       (SELECT COUNT(*) FROM categories)  AS categories,    -- 8
       (SELECT COUNT(*) FROM products)    AS products,      -- 20
       (SELECT COUNT(*) FROM orders)      AS orders,        -- 30
       (SELECT COUNT(*) FROM order_items) AS order_items,   -- 53
       (SELECT COUNT(*) FROM payments)    AS payments;      -- 29
```

---

Back to the [course index](README.md) | Start: [Week 01 - SQL Foundations](../week-01-sql-foundations/README.md)

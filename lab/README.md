# SQL Lab

A self-hosted practice environment for this course: a PostgreSQL database with the ShopSphere data, and a
browser-based SQL editor that **runs your queries and checks your exercise answers**. Everything runs on
your machine from this repository. Once the images are built, it needs no internet connection and no
third-party website.

![SQL Lab screenshot](../index/assets/lab-screenshot.png)

## Start it

Prerequisite: [Docker Desktop](https://docs.docker.com/get-started/get-docker/) (or Docker Engine with
the Compose plugin), running.

```powershell
# Windows PowerShell, from the repository root
.\lab.ps1 up
```

```bash
# macOS / Linux / WSL / Git Bash, from the repository root
./lab.sh up        # or: bash lab.sh up
```

Then open **http://localhost:8080**. Without the helper scripts, `docker compose up -d --build` from the
repository root does the same thing.

The first start downloads two official images (`postgres:17-alpine` and `node:22-alpine`), installs the
lab's single npm dependency (the `pg` driver) into the image, and loads the data. Later starts take a few
seconds.

## Using the lab

| You want to... | In the browser | In the terminal |
| --- | --- | --- |
| Try anything | **Scratchpad**, then **Run** (Ctrl+Enter) | `.\lab.ps1 psql` |
| Solve a task | Pick it in the sidebar, write your query, **Check answer** (Ctrl+Shift+Enter) | Write it in `my-answers/week-NN.sql` (see below) |
| See what a correct result looks like | **Show expected result** | |
| Grade all your answers | | `.\lab.ps1 check my-answers\week-01.sql` |
| See which tasks are auto-checked | Sidebar | `.\lab.ps1 list` |
| Look up tables and columns | **Schema** panel (click a name to insert it) | `\d orders` in psql |
| Undo everything you changed | **Reset database** | `.\lab.ps1 reset` |

**Run** executes your SQL exactly as `psql` would: several statements, DDL and DML are all allowed, and
changes are kept until you reset. If you select part of the editor, only the selection runs. Anything
left inside an unfinished `BEGIN` is rolled back when the run ends.

**Check answer** grades a single query against the reference solution. It runs read-only, so it can
never change your data.

Your drafts and your list of passed tasks are saved in the browser (local storage). **Export answers**
downloads the current week's drafts as `week-NN.sql` in the format the terminal checker reads, so you can
keep them in `my-answers/`.

### Answer files for the terminal checker

Put a `-- @task` line above each answer. The week comes from the file name (`week-01.sql`), from
`--week 01`, or from a full id such as `-- @task 01/2.5`.

```sql
-- @task 2.5
SELECT order_id, order_date, status
FROM   orders
WHERE  order_date >= '2024-01-01'
  AND  order_date <  '2025-01-01';

-- @task 3.1
SELECT customer_id, first_name, last_name, country
FROM   customers
WHERE  city IS NULL;
```

```text
> .\lab.ps1 check my-answers\week-01.sql
PASS  01/2.5  Correct: 16 rows match the reference result.
FAIL  01/3.3  Expected 18 rows, but your query returned 16.
        hint: Too few rows usually means a filter that is too strict, NULLs silently dropped by a comparison, ...
```

The command exits with status 1 if any answer fails, so you can use it in a script or a Git hook.

## How grading works

The checker runs your query and the reference query **in the same read-only snapshot** of the database,
then compares the two results. It does not compare against stored numbers, so it stays correct even
after you change the data. The task panel's "Expected" hint comes from the exercises README and assumes
the original data.

| Rule | Why |
| --- | --- |
| Values are compared exactly as PostgreSQL prints them, except numbers, which compare by value (`1349.00` = `1349.0000`). | Formatting differences should not fail a correct answer; rounding differences should, when the task asks for rounding. |
| Columns are matched by their **values**, not their names or positions. | `full_name` vs `name`, or a different column order, is not a SQL mistake. |
| Extra columns are accepted, with a note. | A check is about correctness; the note keeps you honest. |
| Each task lists its **graded columns** in the panel. Every one must be present. | The panel tells you exactly what is graded. |
| Row order is ignored unless the task asks for an order. Then only the sort columns are compared, so ties may come back in any order. | "Sorted by salary" does not specify how equal salaries are ordered. |
| `NULL`, the text `'NULL'` and the empty string `''` are all different. | That distinction is the whole point of Week 01, Exercise 3. |

When a check fails, the message says *what* differs (row count, a missing or wrong column, values paired
into the wrong rows, or the order) and gives a hint about the usual cause. It deliberately does not show
the answer. **Show expected result** is there when you want it.

Tasks that cannot be graded by comparing one result set (writing DDL, changing data, "predict the output",
explanations) are not auto-checked. Use **Run** for them and compare with the acceptance criteria in the
exercises README.

## Security model

The lab executes arbitrary SQL that you type, so it is built to contain it:

- **Local only.** Both ports are published on `127.0.0.1`. The server also rejects requests whose `Host`
  header is not `localhost` (DNS-rebinding protection) and cross-origin or non-JSON `POST`s (CSRF
  protection). The page sends a strict Content-Security-Policy and never renders data as HTML.
- **Least privilege in the database.** Your queries run as `learner`, a role that owns the practice
  tables but is *not* a superuser. It can create tables and indexes and change data. Since Week 05 it
  can also create its own schemas and install **trusted** extensions such as `btree_gist` and `pg_trgm`
  (`GRANT CREATE ON DATABASE`); other extensions still need a superuser. It cannot read server files
  (`pg_read_file`), run programs (`COPY ... TO PROGRAM`), change server settings or create roles. The
  `postgres` superuser is used only to create that role, to install `pg_stat_statements` (Week 08; the
  learner may read its view and reset its own statistics) and to reset the data.
- **Practice roles.** Weeks 07 and 08 need more than one role, so the lab creates `shop_app` and
  `shop_analyst`: they cannot log in, start with no privileges and cannot bypass row-level security. The
  learner is a member of both, so it can `SET ROLE` to them; they only ever hold what the learner grants
  them.
- **Isolation.** Every run uses a fresh connection, so `SET`s, temp tables and open transactions never
  leak between runs. Checks run in a `READ ONLY` transaction that is always rolled back, and through the
  extended query protocol, which accepts exactly one statement.
- **Resource limits.** A 10-second statement timeout and a 3-second lock timeout apply. Results are
  capped at 1,000 displayed rows and request bodies at 64 KB. The lab container is read-only, runs as a
  non-root user with all Linux capabilities dropped, and is limited to 512 MB of memory.
- **Secrets.** The default passwords (`practice`, `learner`) are for a database that only your own
  machine can reach. To change them, copy `.env.example` to `.env`; that file is git-ignored. Change
  them *before* the first start, or run `.\lab.ps1 wipe` afterwards, because PostgreSQL stores the
  superuser password when it creates the data volume. The lab never logs your SQL.

## Commands

| PowerShell | bash | What it does |
| --- | --- | --- |
| `.\lab.ps1 up` | `./lab.sh up` | Build and start the database and the lab, wait until ready |
| `.\lab.ps1 open` | `./lab.sh open` | Open the lab in your browser |
| `.\lab.ps1 down` | `./lab.sh down` | Stop everything (data is kept) |
| `.\lab.ps1 reset` | `./lab.sh reset` | Restore the original data (seconds; containers keep running). Rebuilds the `public` schema only |
| `.\lab.ps1 bigdata` | `./lab.sh bigdata` | Build or rebuild the Week 06 `perf` schema (3 million rows, about 10 seconds), as the learner |
| `.\lab.ps1 wipe` | `./lab.sh wipe` | Stop and delete the data volume; the next `up` starts from scratch |
| `.\lab.ps1 session` | `./lab.sh session` | psql shell as the learner: for Weeks 07 and 08, which need several sessions, roles and `\timing` |
| `.\lab.ps1 psql` | `./lab.sh psql` | psql shell as `postgres` |
| `.\lab.ps1 check <file>` | `./lab.sh check <file>` | Grade an answers file |
| `.\lab.ps1 list [week]` | `./lab.sh list [week]` | List auto-checked tasks |
| `.\lab.ps1 selftest` | `./lab.sh selftest` | Prove every reference solution passes its own check |
| `.\lab.ps1 test` | `./lab.sh test` | Run the lab's unit tests (in the container, no local Node needed) |
| `.\lab.ps1 logs` | `./lab.sh logs` | Follow the lab's logs |

If PowerShell blocks the script: `powershell -ExecutionPolicy Bypass -File .\lab.ps1 up`.

Port 8080 or 5432 already in use? Set `LAB_PORT` or `PG_PORT` in `.env`, or for one session:
`$env:LAB_PORT="8090"; .\lab.ps1 up` (bash: `LAB_PORT=8090 ./lab.sh up`).

## Adding checks (for course authors)

Checks come straight from the solution files, so the answers exist in exactly one place. To make a task
auto-checked, put a marker on the line directly above its reference statement in
`week-NN-*/solutions/exercise-NN/solution.sql`:

```sql
-- 3.1 Every order with the customer's name
-- @check 3.1 columns=order_id,customer,status order=order_id
SELECT ...;
```

| Part | Meaning |
| --- | --- |
| `3.1` | The task number. It must start with the exercise number, and it is looked up in `exercises/README.md` for the prompt. |
| `columns=a,b` | Optional. Grade only these reference columns. Use it when the reference shows extra context the task did not ask for. |
| `order=a,b` | Optional. The rows must come back in the reference order of these columns. Use it only when the task asks for an order. |
| `: text` | Optional. The expected-result hint, used when the README has none for this task. |

Prompts are read from the exercises README: table rows (`| 2.3 | task | expected |`), lettered tasks
(`**A.** ...` followed by an optional ```` ```sql ```` block, which becomes the starter code), titled
tasks (`**6.1 Title.** ...` followed by `*Expected*: ...`) and numbered lists inside an exercise section.

Then verify:

```powershell
.\lab.ps1 selftest   # every reference must pass its own check
.\lab.ps1 test       # parser and comparison unit tests
```

The lab reads the course files live (mounted read-only), so solution and README edits appear without a
rebuild. Rebuild (`.\lab.ps1 up`) only after changing files under `lab/`.

## How it is built

```
lab/
├── Dockerfile          node:22-alpine, production dependencies only, runs as the non-root "node" user
├── src/
│   ├── server.js       HTTP server on node:http (no framework): static files + JSON API
│   ├── db.js           connections, learner role bootstrap, run / check / reset
│   ├── checker.js      check = run both queries + compare, column projection
│   ├── compare.js      pure result-set comparison (unit tested)
│   ├── catalog.js      builds the task list from solution files and exercise READMEs (unit tested)
│   ├── cli.js          terminal checker
│   └── config.js       environment variables, validated
├── public/             index.html, app.js, style.css: plain HTML/JS, no CDN, no build step
└── test/               node:test unit tests
```

| Endpoint | Purpose |
| --- | --- |
| `GET /api/health` | Lab and database status |
| `GET /api/catalog` | Weeks, exercises and tasks, without the reference SQL |
| `GET /api/schema` | Tables and columns |
| `POST /api/run` `{sql}` | Practice run |
| `POST /api/check` `{taskId, sql}` | Grade an answer |
| `POST /api/expected` `{taskId}` | The reference result |
| `POST /api/reset` | Restore the original data |

Running the lab without Docker (for development): start PostgreSQL with `docker compose up -d postgres`,
then run `cd lab; npm install; npm start`. The defaults point at `127.0.0.1:5432` with the default
passwords. `npm test` runs the unit tests.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| The page says "database unreachable" | `.\lab.ps1 status`; if `sql-practice-db` is not healthy, `.\lab.ps1 logs` and `docker logs sql-practice-db` |
| `password authentication failed` in the lab logs | You changed a password in `.env` after the first start. Run `.\lab.ps1 wipe`, then `up` |
| `Conflict. The container name "/sql-practice-db" is already in use` | A database container from an older version of this repo is still running. `docker rm -f sql-practice-db`, then `up` |
| A check fails although your numbers match the README | Did you change the data? The checker compares against the *current* data, and the README assumes the original. **Reset database**, then check again |
| `relation "..." does not exist` after a reset | A reset removes everything you created in `public`. Re-run your `CREATE` statements |
| `relation "perf.orders" does not exist` | The Week 06 dataset is built on demand: `.\lab.ps1 bigdata` |
| `permission denied for database sql_practice` when creating a schema or extension | Your lab predates Week 05. Run `.\lab.ps1 up` once to rebuild it; the lab grants the privilege when it starts |
| `role "shop_app" does not exist` | Your lab predates Week 07. Run `.\lab.ps1 up` once; the lab creates the practice roles when it starts |
| `relation "extensions.pg_stat_statements" does not exist`, or `pg_stat_statements must be loaded via shared_preload_libraries` | Your lab predates Week 08. Run `.\lab.ps1 up` once: it recreates the database container with the extension preloaded (your data is kept) and the lab installs it |
| `relation "txn...."` or `"mkt...."` does not exist | Build the week's schema with its `setup.sql` (see the week's README); **Reset database** does not touch it |

---

Back to the [course index](../index/README.md) | [Getting started](../index/getting-started.md)

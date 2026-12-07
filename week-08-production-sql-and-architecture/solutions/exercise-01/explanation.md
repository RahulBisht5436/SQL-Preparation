# Exercise 1 - Views and materialised views: explanation

## 1.1 and 1.2: the queries behind the views

1.1 is a typical reporting query: join, filter, aggregate. Two details matter. `COUNT(DISTINCT
o.order_id)`, because the join repeats an order once per line; and the half-open date range, so the
query stays SARGable (Week 06). Months with no delivered or shipped order simply do not appear; a
report that must show zero months joins to `generate_series` (Week 04).

1.2 is a **security view**: it exposes exactly what the support team needs to find a customer (a
display name, the country, enough of the email to confirm identity) and nothing else. Lower-casing
before masking matters: one customer's email is stored as `Neha.Gupta@Gmail.com`, and a mask should
not leak capitalisation. The point of making it a view is the grant in Exercise 3: support gets
`SELECT` on the view and nothing on `customers`. A view runs with its **owner's** privileges, so the
reader needs no access to the base table.

## 1.3: what a view pins down

A view is a stored query, expanded into every query that uses it. It costs nothing at rest and
always shows current data. It also creates **dependencies**:

- A column the view uses cannot change type (`cannot alter type of a column used by a view or rule`),
  and a table it reads cannot be dropped without `CASCADE`. CASCADE drops the view and every grant on
  it, so a migration that uses it can quietly take a reporting feature down.
- The column list is frozen at creation. `SELECT *` in a view is expanded to the columns that existed
  at that moment; new columns do not appear until the view is recreated.

The usual migration pattern is: in one transaction, `DROP VIEW`, alter the table, `CREATE VIEW`,
re-grant. Keep view definitions in version control with the migrations, so recreating them is
mechanical. `pg_depend` (or `\d+ table` in psql) shows what depends on a table before you change it.

## 1.4: updatable views and WITH CHECK OPTION

PostgreSQL makes simple views (one table, no aggregates, `DISTINCT`, `GROUP BY`, `LIMIT` or set
operations) updatable automatically: `UPDATE`, `INSERT` and `DELETE` through the view are rewritten
against the table. Without a check option, an update through the view can produce a row the view no
longer shows (stock set to 0 left `in_stock_listings`), and an insert can create rows the view hides.
`WITH CHECK OPTION` rejects such writes. `LOCAL` checks only this view's condition; `CASCADED` (the
default when you write just `WITH CHECK OPTION`) also checks the conditions of views it is built on.

This is useful when a role may write only through a view, for example a partner integration that may
only touch active listings. Row-level security (Exercise 4) is the stronger tool for "which rows may
this user see and change".

## 1.5: materialised views

A materialised view stores the result of its query as a table. Reading it is as cheap as reading a
small table (1 page against 281 here), and it can be indexed. The price:

- **It is stale** between refreshes. The order inserted for December did not appear until
  `REFRESH`. Every dashboard built on one must say how fresh it is ("data as of 06:00").
- **A refresh recomputes everything.** There is no built-in incremental refresh in PostgreSQL. For a
  large view refreshed often, a summary table maintained by the application or by triggers, or an
  incremental approach (aggregating only new data into a rollup table), may be better.
- **Time zones and determinism**: the month is computed `AT TIME ZONE 'UTC'`, because
  `date_trunc('month', timestamptz)` uses the session's time zone, and two refreshes from sessions
  with different settings would produce different months.

Use one when the query is expensive, the result is small, and some staleness is acceptable:
dashboards, leaderboards, search facets, pre-joined reporting tables.

## 1.6: refreshing without blocking readers

A plain `REFRESH MATERIALIZED VIEW` takes an `ACCESS EXCLUSIVE` lock: every query on the view waits
until the refresh commits (B waited 1.4 seconds, as long as A's transaction lasted). For a dashboard
refreshed every few minutes, that is a recurring outage.

`REFRESH ... CONCURRENTLY` computes the new result into a temporary table, compares it with the
current contents using a **unique index** (hence the error without one), and applies only the
differences with ordinary inserts, updates and deletes. Readers keep seeing the old contents until it
commits. It takes an `EXCLUSIVE` lock, which allows `SELECT` but stops a second refresh. It is slower
than a plain refresh when most rows change, and creates dead rows that need vacuuming.

Schedule refreshes with `pg_cron`, an external scheduler or a job queue (Week 07), and never let two
overlap: an advisory lock around the refresh job is the simplest guard.

## Views in other databases

| | PostgreSQL | MySQL | SQL Server | Oracle |
| --- | --- | --- | --- | --- |
| Materialised views | Yes, full refresh (`CONCURRENTLY` optional) | No (use summary tables) | Indexed views: maintained synchronously on every write | Yes, with fast (incremental) refresh using materialised view logs |
| Updatable views | Simple views automatically; others with `INSTEAD OF` triggers | Simple views | Simple views; `INSTEAD OF` triggers | Simple views; `INSTEAD OF` triggers |
| View privileges | Owner's privileges on base tables (unless `security_invoker`) | `SQL SECURITY DEFINER` (default) or `INVOKER` | Ownership chaining | Definer's rights |

## Common mistakes

- `SELECT *` in a view, then expecting new columns to appear.
- `DROP TABLE ... CASCADE` in a migration without checking what it drops.
- A dashboard on a materialised view with no indication of how stale it is.
- Plain `REFRESH` on a view that users query during the day.
- Computing dates from `timestamptz` in a materialised view without fixing the time zone.

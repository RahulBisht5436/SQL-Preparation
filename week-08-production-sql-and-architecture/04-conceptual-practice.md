# Week 08 Conceptual Practice

Answer each question before revealing the answer. Part B questions are "what happens?" puzzles on the
`mkt` and `perf` schemas: predict the result (a row count, an error, which partition), then run it to
check. Rebuild `mkt` with `setup.sql` before Part B and run the puzzles in a learner session
(`.\lab.ps1 session`), wrapping each in `BEGIN ... ROLLBACK` where it changes data. Part C is
engineering judgement, the kind of question senior interviews are made of.

---

## Part A - Concept checks

**A1.** A view and a materialised view are both "a saved query". Give three differences that matter
in production.

<details><summary>Answer</summary>

- **Freshness**: a view runs its query on every read and is always current; a materialised view returns
  the result of its last `REFRESH`.
- **Cost**: a view costs its full query on every read (the planner inlines it, so a simple view costs
  nothing extra); a materialised view is read like a small table but costs a full recomputation per
  refresh.
- **Locking and indexing**: a materialised view can be indexed; a plain refresh blocks readers, and
  `REFRESH ... CONCURRENTLY` needs a unique index.
- **Security**: neither applies row-level security of the caller by default. A view can be made
  `security_invoker`; a materialised view is a copy and never has RLS.
</details>

**A2.** Why does `ALTER TABLE mkt.orders ALTER COLUMN amount TYPE numeric(14,2)` fail when a view uses
the column, and how does a migration deal with it?

<details><summary>Answer</summary>

The view's stored definition depends on the column and its type (`cannot alter type of a column used by
a view or rule`). PostgreSQL does not silently rewrite dependent views. The migration drops the view,
alters the column and recreates the view (with its grants), in one transaction so no reader sees the
view missing. Find dependents first with `pg_depend` and `pg_rewrite`.
</details>

**A3.** What do `IMMUTABLE`, `STABLE` and `VOLATILE` promise, and what goes wrong if a function is
labelled more strictly than it behaves?

<details><summary>Answer</summary>

- `IMMUTABLE`: the same arguments always give the same result, and no tables are read. The planner may
  evaluate it once at planning time, and it may be used in index expressions.
- `STABLE`: the same result within one statement; may read tables. Evaluated once per statement where
  possible, and usable as an index condition.
- `VOLATILE`: no promise; called for every row, every time.

A function labelled `IMMUTABLE` that reads a table can return results frozen at planning time, and an
expression index built on it stores values that become wrong when the table changes. Wrong volatility
is a correctness bug, not just a performance one.
</details>

**A4.** Why was a PL/pgSQL function that looked up the commission rate per row ten times slower than the
same calculation with a join?

<details><summary>Answer</summary>

Because it ran a query for each of the 30,000 rows: 30,000 index lookups, each with function-call and
executor overhead (88 to 90 ms against 8 to 12 ms). It is the N+1 problem moved inside the database. A
set-based query joins `sellers` once. PL/pgSQL functions are also never inlined, while a simple
`LANGUAGE sql` function is.
</details>

**A5.** What can a procedure do that a function cannot, and when does that fail?

<details><summary>Answer</summary>

A procedure can `COMMIT` and `ROLLBACK` inside its body, so a batch job can commit in pieces, release
locks and let `VACUUM` work. It fails with `invalid transaction termination` when the `CALL` is inside an
explicit transaction block or a multi-statement string, and when the procedure has a `SET` clause or is
`SECURITY DEFINER`. Functions can never control transactions.
</details>

**A6.** Name two good uses and two bad uses of triggers.

<details><summary>Answer</summary>

Good: an audit trail no code path can bypass; maintaining `updated_at`; enforcing an invariant that
constraints cannot express.

Bad: business workflows (reserving stock, sending emails, updating loyalty points from an order
trigger), because the logic is invisible to application developers, fires in surprising orders,
multiplies the cost of bulk operations (6 times slower in Exercise 2.5) and cannot safely call
external systems from inside a transaction that may roll back.
</details>

**A7.** What is a `SECURITY DEFINER` function, and what are the three rules for writing one?

<details><summary>Answer</summary>

It runs with its owner's privileges instead of its caller's, like a setuid program, so a role can do one
precise thing it has no privilege for. The rules: pin `search_path` (`SET search_path = pg_catalog,
pg_temp`) so callers cannot substitute their own objects; revoke `EXECUTE` from `PUBLIC` and grant it to
specific roles; never build SQL from its arguments, because an injection then runs with the owner's
privileges.
</details>

**A8.** Inside a PL/pgSQL function you must sort by a column the caller chooses and filter by a search
term. How do you build the query safely?

<details><summary>Answer</summary>

Check the column against an allowlist and quote it with `format('%I', col)`; pass the search term as a
parameter with `EXECUTE ... USING`, never concatenated; escape `%`, `_` and `\` in the term if it is used
in `LIKE`. If nothing in the query needs to vary, use static SQL and no `EXECUTE` at all.
</details>

**A9.** Which roles are not subject to row-level security, and how do you make the owner subject to it?

<details><summary>Answer</summary>

Superusers, roles with `BYPASSRLS`, and the table's owner. `ALTER TABLE ... FORCE ROW LEVEL SECURITY`
subjects the owner too (then the owner needs a policy of its own to see anything). Superusers and
`BYPASSRLS` roles still bypass it. This is why the application role must not own its tables.
</details>

**A10.** Why must the primary key of a partitioned table include the partition key? Name two
consequences for the schema.

<details><summary>Answer</summary>

PostgreSQL has no global indexes: each partition has its own index, which can only enforce uniqueness
within that partition. A key without the partition column could be duplicated across partitions without
any single index noticing.

Consequences: uniqueness of the id alone is no longer enforced by the database (it relies on the
sequence); foreign keys referencing the table must include the partition key; anything that must be
globally unique (idempotency keys, external references) needs a separate unpartitioned table.
</details>

**A11.** Define RPO and RTO. Which backup technique improves each?

<details><summary>Answer</summary>

- **RPO**, recovery point objective: the maximum acceptable data loss, measured in time. Improved by
  continuous WAL archiving (point-in-time recovery) and synchronous replication.
- **RTO**, recovery time objective: the maximum acceptable downtime. Improved by physical backups
  (faster to restore than logical ones), standbys that can be promoted, automation, and practice
  (restore drills).
</details>

**A12.** Why is a replica not a backup?

<details><summary>Answer</summary>

A replica copies every change, including mistakes, within milliseconds: a `DELETE` without the right
`WHERE`, a bad migration or a ransomware `DROP` reaches every replica too. Replicas protect against
hardware and site failure; only backups (ideally with point-in-time recovery) protect against logical
errors. A delayed replica (`recovery_min_apply_delay`) is a partial exception.
</details>

**A13.** In PgBouncer's transaction pooling mode, what breaks, and how does the capstone's design cope?

<details><summary>Answer</summary>

Anything that relies on session state across transactions: session-level `SET`, session advisory locks,
`LISTEN`/`NOTIFY`, temporary tables kept across transactions, and (in older versions) protocol-level
prepared statements. The capstone sets the tenant per transaction with `set_config(..., true)` and
keeps all its logic inside single transactions, so each transaction carries everything it needs.
</details>

**A14.** What problem does each of these solve: partitioning, read replicas, caching, sharding?

<details><summary>Answer</summary>

- Partitioning: managing huge tables (retention by dropping partitions, smaller indexes, vacuum per
  partition) on one server.
- Read replicas: read throughput and availability, at the cost of replication lag.
- Caching: latency and load for hot reads, at the cost of staleness and invalidation.
- Sharding: write throughput and data size beyond one server, at the cost of cross-shard queries,
  transactions and operations.
</details>

---

## Part B - What happens?

Rebuild `mkt` first. Each puzzle lists its setup; predict, then run.

**B1.** A policy with only `USING`:

```sql
ALTER TABLE mkt.orders ENABLE ROW LEVEL SECURITY;
CREATE POLICY p ON mkt.orders TO shop_app
    USING (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);
GRANT USAGE ON SCHEMA mkt TO shop_app;
GRANT SELECT, INSERT ON mkt.orders TO shop_app;

BEGIN;
SET LOCAL ROLE shop_app;
SELECT set_config('app.seller_id', '2', true);
INSERT INTO mkt.orders VALUES (40001, 1, 1, 1, 1, 10, 'placed', now());   -- an order for seller 1
ROLLBACK;
```

<details><summary>Answer</summary>

`ERROR: new row violates row-level security policy for table "orders"`. With no `WITH CHECK` clause,
PostgreSQL applies the `USING` expression to new rows as well. Writing `WITH CHECK` explicitly is still
better: it documents the intent and lets reads and writes differ.
</details>

**B2.** Continuing B1, as the learner (the owner): `SELECT count(*) FROM mkt.orders;` Then
`ALTER TABLE mkt.orders FORCE ROW LEVEL SECURITY;` and count again.

<details><summary>Answer</summary>

`30000`, then `0`. The owner bypasses RLS; with `FORCE`, the owner is subject to the policies, and the
only policy applies `TO shop_app`, so none applies to the learner and every row is hidden. Undo with
`NO FORCE ROW LEVEL SECURITY`.
</details>

**B3.**

```sql
CREATE VIEW mkt.v1 AS SELECT listing_id, title, price FROM mkt.listings;
CREATE OR REPLACE VIEW mkt.v1 AS SELECT listing_id, title FROM mkt.listings;
CREATE OR REPLACE VIEW mkt.v1 AS SELECT listing_id, title, price, stock FROM mkt.listings;
```

<details><summary>Answer</summary>

The first replacement fails with `cannot drop columns from view`; the second succeeds. `CREATE OR
REPLACE VIEW` may only add columns at the end, with the existing columns unchanged in name, type and
order, because other objects may depend on them. To remove a column, drop and recreate the view.
</details>

**B4.**

```sql
CREATE FUNCTION mkt.nope() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NULL; END $$;
CREATE TRIGGER nope BEFORE UPDATE ON mkt.listings FOR EACH ROW EXECUTE FUNCTION mkt.nope();
UPDATE mkt.listings SET price = price + 1 WHERE listing_id = 1;
```

<details><summary>Answer</summary>

`UPDATE 0`, with no error. A `BEFORE` row trigger that returns `NULL` silently skips the operation for
that row. That is useful for filtering, and a nasty surprise when a trigger function forgets
`RETURN NEW`. (In an `AFTER` trigger the return value is ignored.) Drop the trigger afterwards.
</details>

**B5.** `shop_app` has only column privileges on sellers: `GRANT SELECT (seller_id, name) ON
mkt.sellers TO shop_app;`. As `shop_app`, run `SELECT count(*) FROM mkt.sellers;` and then
`SELECT count(*) FROM mkt.sellers WHERE payout_iban LIKE 'IN%';`.

<details><summary>Answer</summary>

The first returns `3`: `count(*)` needs `SELECT` on at least one column. The second fails with
`permission denied for table sellers`: a column used in `WHERE` needs `SELECT` privilege too, otherwise
a role could learn hidden values by filtering on them.
</details>

**B6.** `shop_app` has `UPDATE (status)` on orders but no `SELECT` (row-level security disabled). Which
of these succeed?

```sql
UPDATE mkt.orders SET status = 'delivered';
UPDATE mkt.orders SET status = 'delivered' WHERE order_id = 29950;
```

<details><summary>Answer</summary>

The first succeeds and changes all **30,000** rows. The second fails with `permission denied for table
orders`, because reading `order_id` in the `WHERE` clause needs `SELECT`. `UPDATE` privilege without
`SELECT` allows blind, table-wide updates: grant both, deliberately, and protect against mass updates
with row-level security or a function.
</details>

**B7.** A table with row-level security for `shop_app`, which also has `DELETE` and `TRUNCATE` on it:

```sql
CREATE TABLE mkt.notes (seller_id int, body text);
INSERT INTO mkt.notes SELECT 1 + g % 3, 'note ' || g FROM generate_series(1, 30) g;
ALTER TABLE mkt.notes ENABLE ROW LEVEL SECURITY;
CREATE POLICY p ON mkt.notes TO shop_app
    USING (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);
GRANT SELECT, DELETE, TRUNCATE ON mkt.notes TO shop_app;

BEGIN;
SET LOCAL ROLE shop_app;
SELECT set_config('app.seller_id', '2', true);
DELETE FROM mkt.notes;            -- how many rows?
TRUNCATE mkt.notes;               -- and now?
RESET ROLE;
SELECT count(*) FROM mkt.notes;
ROLLBACK;
```

<details><summary>Answer</summary>

`DELETE 10` (only seller 2's rows are visible), then `TRUNCATE` succeeds and the count is `0`: all 30
rows are gone. `TRUNCATE` is not subject to row-level security. Never grant `TRUNCATE` to a role that
relies on RLS for isolation.
</details>

**B8.** The analyst reads `mkt_reporting.r` (a view on `mkt.orders`) with no privileges on `mkt` at all.
What happens after `ALTER VIEW mkt_reporting.r SET (security_invoker = true)`?

<details><summary>Answer</summary>

Before: `30000` (the view reads with its owner's privileges). After: `permission denied for table
orders`. A `security_invoker` view checks the **caller's** privileges on the base tables, as well as
their RLS policies. It is the fix for leaky views over RLS tables, and it breaks views whose purpose is
to grant access the caller does not have. Choose per view.
</details>

**B9.** On `perf.orders_part` from Exercise 5 (monthly partitions), an order from March 2024 is updated
to `order_date = '2024-05-15 10:00'`. What happens?

<details><summary>Answer</summary>

`UPDATE 1`, and `tableoid::regclass` now shows `perf.orders_2024_05`. Since PostgreSQL 11, an update that
changes the partition key moves the row: internally a delete from one partition and an insert into
another, so it costs more than an ordinary update, and a concurrent update of the same row may fail
with a serialization error. Frequently changing partition keys are a design smell.
</details>

**B10.** A table partitioned by range on a date, with partitions for 2024 only and no default
partition. What happens when the application inserts a row dated `2025-01-15`?

<details><summary>Answer</summary>

`ERROR: no partition of relation "..." found for row`, with a `DETAIL` showing the key. The insert
fails. This is either a desired loud failure (if a job is meant to create partitions ahead and alerts
before it is too late) or an outage (if nobody created January's partition). A default partition
would accept the row, and then block creating the January partition later.
</details>

**B11.** Can `REFRESH MATERIALIZED VIEW CONCURRENTLY` run inside `BEGIN ... COMMIT`, like most
statements, or not, like `CREATE INDEX CONCURRENTLY`?

<details><summary>Answer</summary>

It can: `BEGIN; REFRESH MATERIALIZED VIEW CONCURRENTLY mkt.mv; COMMIT;` works. `CONCURRENTLY` here means
"do not block readers", achieved by computing a diff and applying it under a weaker lock, not by
spreading the work over several transactions as `CREATE INDEX CONCURRENTLY` and `DETACH PARTITION
CONCURRENTLY` do.
</details>

**B12.** A policy written as `USING (seller_id = current_setting('app.seller_id', true)::integer)`
(without `NULLIF`). In one session, as `shop_app`: `SET app.seller_id = '2'`, a query,
`RESET app.seller_id`, the same query again.

<details><summary>Answer</summary>

The first query returns seller 2's rows. The second fails with `invalid input syntax for type integer:
""`. After `RESET` (or at the end of a `SET LOCAL` transaction), a custom setting that has been used in
the session becomes an empty string, not NULL. It still fails closed, but as an error the application
reports as an outage. `NULLIF(current_setting(...), '')` turns it into NULL, which simply matches
nothing.
</details>

---

## Part C - Engineering judgement

**C1.** A product manager wants the "order placed" email sent from an `AFTER INSERT` trigger on orders,
"so it can never be forgotten". What do you propose?

<details><summary>Answer</summary>

Not from the trigger: a trigger cannot call an email service safely (the transaction may still roll
back after the email is sent, and a slow provider would hold row locks and connections). Use Week 07's
transactional outbox: the order transaction inserts an `order.placed` event into an outbox table (by the
application, or by a trigger if you want the guarantee in the database), and a relay or CDC pipeline
delivers it after commit, at least once, with an idempotent consumer. The "never forgotten" guarantee
is kept; the coupling is removed.
</details>

**C2.** A SaaS product has 40,000 small customers and 5 very large ones that demand data isolation and
their own backup schedule. How would you design tenancy?

<details><summary>Answer</summary>

A hybrid. The 40,000 small tenants share tables with a `tenant_id` column, row-level security
(per-transaction tenant setting, application role without ownership, tenant-leading indexes) and one
schema to migrate. The 5 large tenants get dedicated databases (or clusters) with the same schema,
giving them isolation, their own backup and restore, independent scaling and data residency if needed.
The application resolves a tenant to a connection (a routing table). Migrations run against the shared
database and each dedicated one through the same pipeline. The ADR should state the cost: six
databases to operate instead of one, and cross-tenant reporting through a warehouse rather than SQL
joins.
</details>

**C3.** The `events` table grows by 200 million rows a month and is kept 13 months. Queries are almost
always "events of customer X in the last 7 days". Partition it? By what?

<details><summary>Answer</summary>

Yes: monthly (or weekly) range partitions on the event time, because retention is the dominant operation
(dropping a month of 200 million rows instead of deleting them) and the common query has a time range,
so it prunes to one or two partitions. Inside each partition, an index on `(customer_id, created_at)`
serves the query. Hash partitioning by customer would serve the lookup but make retention a `DELETE`
again. Create partitions ahead with a scheduled job or `pg_partman`, monitor that future partitions
exist, and make sure every application query includes the time range.
</details>

**C4.** Leadership asks for "zero data loss and less than one minute of downtime" for the order
database. What does that require, and what does it cost?

<details><summary>Answer</summary>

- **RPO zero**: synchronous replication to at least one standby (preferably in another availability
  zone), so a commit returns only after the standby has the WAL. Cost: a network round trip added to
  every commit, and with a single synchronous standby, writes stall when it does (so configure two, with
  `ANY 1`).
- **RTO under a minute**: automatic failover (Patroni with etcd, or a managed Multi-AZ service), clients
  that reconnect to the new primary (a virtual IP, DNS with low TTL, or a proxy), and fencing to prevent
  split brain.
- **Still needed**: backups with point-in-time recovery, because replication does not protect against a
  bad `DELETE`, and regular failover and restore drills, because an untested failover is a hope.
Present it as a cost and complexity trade-off: many businesses accept an RPO of seconds with
asynchronous replication.
</details>

**C5.** An analyst's dashboard query takes 40 seconds and slows down checkout while it runs. Give three
options, from cheapest to most involved.

<details><summary>Answer</summary>

1. Look at the plan: an index or a rewrite may make it fast (Week 06). Run it with a
   `statement_timeout` and as a role with its own connection limit.
2. Pre-aggregate: a materialised view (refreshed concurrently on a schedule) or a summary table, so the
   dashboard reads thousands of rows instead of scanning millions.
3. Move it off the primary: a read replica for reporting (configured so long queries do not cancel
   replay, `max_standby_streaming_delay` or `hot_standby_feedback` with care), or a star schema in a
   warehouse fed by CDC or batch ELT.
</details>

**C6.** A colleague proposes moving all business logic into stored procedures "for performance and
security". What do you say?

<details><summary>Answer</summary>

Agree with part of it: integrity rules, security boundaries (privileges, RLS) and small set-based
operations that must be atomic with the data (an idempotent order placement) belong in the database,
and keeping them there is both safer and faster (fewer round trips). Disagree with "all": workflows,
calls to other systems and fast-changing rules are easier to test, review, deploy, observe and scale in
application code, and database CPU is the most expensive and hardest to scale CPU in the system. Agree
on a boundary, write it down (an ADR), and make sure database code goes through the same review, tests
and CI as application code.
</details>

**C7.** You inherit a database where the application connects as the owner of every table, functions
are executable by `PUBLIC`, and some `SECURITY DEFINER` functions build SQL by concatenation. Prioritise
the fixes.

<details><summary>Answer</summary>

1. **Injectable `SECURITY DEFINER` functions first**: they are exploitable privilege escalation today.
   Rewrite them with parameters and `format('%I')`, pin `search_path`, and revoke `EXECUTE` from
   `PUBLIC` while you do.
2. **Separate ownership from use**: create a migration role that owns the objects and an application
   role with only the privileges it needs (and column privileges for sensitive data). Roll it out per
   service, watching logs for `permission denied`.
3. **Secure defaults**: revoke `EXECUTE` on functions from `PUBLIC` (and the global default privilege),
   revoke unneeded privileges from `PUBLIC` on schemas.
4. **Prevent regression**: add the audit queries from the cheatsheet to CI or monitoring, and require
   review for any new `SECURITY DEFINER` function.
</details>

---

When you can answer these without looking, move on to [interview-questions.md](interview-questions.md).

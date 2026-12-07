# Week 08 Concepts - Production SQL and Architecture

Seven weeks taught you to ask a database good questions and to change it safely. This week is about
owning one: deciding what logic lives in it, who may touch which rows, how it copes with years of data,
how it survives mistakes and failures, and how it grows past one machine. Each part starts in plain
English, then gets precise, then looks at production systems and the trade-offs an interviewer will
probe.

Every behaviour in this file was reproduced on the lab's PostgreSQL 17, and every number was measured
on the `mkt` practice schema (30,000 orders), Week 06's `perf` schema (1,000,000 orders) or the
capstone's `market` schema (300,000 orders). Your timings will differ; the ratios and the outcomes will
not.

---

# Part 1 - Logic in the database

## 1. In plain English: a database can do more than store rows

So far the database has stored data and answered queries; the application did everything else. A
database can also hold **named queries** (views), **pre-computed results** (materialised views),
**code** (functions and procedures) and **reactions** (triggers). Each one moves a piece of logic from
the application into the database, where it applies to every application and every ad-hoc script that
touches the data, at the cost of being harder to see, test and deploy than application code.

The senior question is never "can the database do this?" (it almost always can) but "is the database
the right place for this rule?"

## 2. Views: a saved query as an interface

A **view** is a named `SELECT`. Querying it runs the query; it stores no data.

```sql
CREATE VIEW mkt.order_details AS
SELECT o.order_id, o.created_at, s.name AS seller, l.title AS listing, o.qty, o.amount, o.status
FROM   mkt.orders o
JOIN   mkt.sellers  s ON s.seller_id  = o.seller_id
JOIN   mkt.listings l ON l.listing_id = o.listing_id;
```

Views are good for three things:

- **Simplification.** Hide a five-table join behind one name.
- **A stable interface.** Reports and other teams query the view; you can restructure the tables
  behind it as long as the view keeps its shape.
- **Security.** Grant a role access to a view and nothing else: it reads the base tables with the
  view owner's privileges (Exercise 3.4: analysts read `orders_report` with no access to `mkt` at all).
  A view that masks columns (`n***@gmail.com`, Exercise 1.2) shares data without sharing personal data.

What a view **pins down** (Exercise 1.3):

| Change to a base table | Result |
| --- | --- |
| Change the type of a column the view uses | `ERROR: cannot alter type of a column used by a view or rule` |
| Drop the table | `ERROR: cannot drop table ... because other objects depend on it` (`CASCADE` drops the view and its grants too) |
| Add a column | The view does not see it: its column list was fixed when it was created, even if written as `SELECT *` |

A migration that changes a viewed column therefore drops the view, alters the table and recreates the
view, in one transaction. Find dependent views first with `pg_depend` (cheatsheet).

The planner **inlines** a view: `SELECT ... FROM order_details WHERE order_id = 12345` becomes the
underlying join with the filter pushed inside, so a simple view costs nothing. Views stacked on views
on views still inline, but become hard to read and easy to make slow (a join nobody needed, five
levels down).

## 3. Updatable views and WITH CHECK OPTION

A view over one table, without aggregates, `DISTINCT`, `GROUP BY`, set operations or window functions,
is **automatically updatable**: `INSERT`, `UPDATE` and `DELETE` on the view change the base table.
Without a check option an update can move a row out of the view: setting `stock = 0` through
`in_stock_listings` succeeded and the row disappeared from it (Exercise 1.4). `WITH LOCAL CHECK OPTION`
rejects such writes: `new row violates check option for view "in_stock_listings"`. (`CASCADED`, the
default when you write just `WITH CHECK OPTION`, also checks the conditions of views this one is built
on.) More complex views can be made writable with `INSTEAD OF` triggers, rarely worth the surprise.

## 4. Materialised views: a query's result, stored

A **materialised view** runs its query once and stores the result as a table. Reading it is as fast as
reading a small table; the result is as old as the last refresh.

```sql
CREATE MATERIALIZED VIEW mkt.seller_monthly_sales AS
SELECT seller_id, date_trunc('month', created_at AT TIME ZONE 'UTC')::date AS month,
       COUNT(*) AS orders, SUM(qty) AS units, SUM(amount) AS revenue
FROM   mkt.orders WHERE status = 'delivered'
GROUP  BY 1, 2;
```

Measured (Exercise 1.5): the aggregate over `mkt.orders` read 281 pages to produce 3 rows; the
materialised view read 1. A new delivered order did not appear until `REFRESH`: seller 1's December
count stayed at 708, then became 709.

**Refreshing**:

- `REFRESH MATERIALIZED VIEW v` recomputes everything and takes an `ACCESS EXCLUSIVE` lock: every
  reader waits until it finishes. A dashboard query waited 1.4 s behind a refresh in a transaction
  (Exercise 1.6).
- `REFRESH MATERIALIZED VIEW CONCURRENTLY v` builds the new result on the side, compares it with the
  old one and applies only the differences, holding a lock that still allows `SELECT`: the same query
  returned in 3 ms. It requires a **unique index** on the view (without one: `ERROR: cannot refresh
  materialized view ... concurrently`, with a `HINT`), and it is slower and writes more than a plain
  refresh on large views.
- PostgreSQL has no built-in incremental refresh. Schedule refreshes (cron, `pg_cron`, the application's
  scheduler) and show the data's age on the dashboard. When a full recomputation becomes too slow,
  maintain a summary table incrementally (per day or per partition), or move analytics elsewhere
  (Part 7).

| | View | Materialised view | Summary table maintained by code or triggers |
| --- | --- | --- | --- |
| Freshness | Always current | As of the last refresh | Current, if every write path maintains it |
| Read cost | The full query, every time | A table scan or index lookup | A table scan or index lookup |
| Write cost | None | A full recomputation per refresh | Extra work on every write |
| Use for | Interfaces, security, simplification | Dashboards and reports that tolerate minutes of delay | Counters and totals that must be exact and current |

## 5. Functions: language and volatility

A function packages a computation or a query behind a name:

```sql
CREATE FUNCTION mkt.seller_payout(p_seller integer, p_from date, p_to date)
RETURNS numeric LANGUAGE sql STABLE
AS $$
    SELECT COALESCE(ROUND(SUM(o.amount * (1 - s.commission_rate)), 2), 0)
    FROM mkt.orders o JOIN mkt.sellers s ON s.seller_id = o.seller_id
    WHERE o.seller_id = p_seller AND o.status = 'delivered'
      AND o.created_at >= p_from AND o.created_at < p_to
$$;
```

**Language.** `LANGUAGE sql` for a single query or expression; the planner can **inline** a simple SQL
function into the calling query, so it costs nothing (Exercise 2.2: the plan showed
`round((amount * 0.9), 2)`, no function call). `LANGUAGE plpgsql` for variables, loops, branches and
error handling; it is never inlined, and each call has overhead.

**Volatility** is a promise to the planner:

| Category | Promise | Example | The planner may |
| --- | --- | --- | --- |
| `IMMUTABLE` | Same arguments, same result, forever; reads no tables | `net_sql(amount, rate)` | Evaluate it once at planning time; use it in an index expression |
| `STABLE` | Same result within one statement; may read tables | `seller_payout`, `current_setting` | Evaluate it once per statement, use it as an index condition |
| `VOLATILE` (default) | Anything: may change data, may differ per call | `random()`, `nextval()`, anything that writes | Nothing: called for every row, every time |

A wrong label is a correctness bug, not just a performance one: an `IMMUTABLE` function that reads a
table can return stale results from an index built on it.

**The per-row cost** (Exercise 2.2, net amount of 30,000 orders):

| Version | Time |
| --- | --- |
| Inline expression | 8 to 12 ms |
| `LANGUAGE sql` function (inlined) | 8 to 9 ms |
| `LANGUAGE plpgsql` function | 14 ms |
| plpgsql function that looks up the commission rate itself | 88 to 90 ms |

The last row is the database's N+1 problem: a query inside a function called per row is 30,000 hidden
queries. Pass the values in (join once), or write the whole thing as one set-based query.

## 6. Procedures and transaction control

A **procedure** (`CREATE PROCEDURE`, run with `CALL`) differs from a function in one important way: it
can `COMMIT` and `ROLLBACK` inside its body. A function always runs inside its caller's transaction.

That makes procedures the right tool for long batch jobs that should commit in pieces, so that locks
are released, `VACUUM` can clean up behind them, and a crash loses only the current batch. Exercise 2.6
archived 748 cancelled orders in batches of 500, committing after each.

The restrictions, each producing `ERROR: invalid transaction termination`:

- `CALL` inside an explicit `BEGIN ... COMMIT` block, or inside a multi-statement string (the lab
  editor's **Run** sends the whole editor as one string).
- A procedure with a `SET` clause (for example `SET search_path`) or `SECURITY DEFINER`. Schema-qualify
  every name instead.
- `COMMIT` inside a function: functions can never control transactions.

## 7. Triggers: reactions to changes

A **trigger** runs a function automatically when rows change.

| Choice | Options | Use |
| --- | --- | --- |
| When | `BEFORE`, `AFTER`, `INSTEAD OF` (views) | `BEFORE` to modify or reject the row; `AFTER` to react to a change that has happened |
| Granularity | `FOR EACH ROW`, `FOR EACH STATEMENT` | Row: per-row logic. Statement: once per statement, with `REFERENCING ... TABLE` transition tables for all changed rows |
| Condition | `WHEN (OLD.* IS DISTINCT FROM NEW.*)`, `UPDATE OF column` | Skip the function call entirely when nothing relevant changed |

Good uses: an **audit trail** that no code path can bypass (Exercise 2.3); keeping `updated_at`
correct (a `BEFORE` trigger sets `NEW.updated_at`, no second write, Exercise 2.4); enforcing an
invariant that constraints cannot express.

Bad uses: business workflows ("when an order is inserted, reserve stock, send an email, update the
loyalty points"). The logic becomes invisible to anyone reading the application, runs in surprising
orders (triggers fire alphabetically by name), multiplies the cost of bulk operations, and cannot call
external services safely (the transaction may still roll back: the outbox of Week 07 is the answer).

**The cost** (Exercise 2.5, `UPDATE` of all 30,000 orders, rolled back):

| Setup | Time |
| --- | --- |
| No trigger | 81 to 89 ms |
| Row trigger, function runs but skips (nothing changed) | about 270 ms |
| Row audit trigger, 30,000 JSON audit rows written | 468 to 518 ms |
| Statement trigger with transition tables, the same audit rows | 501 to 748 ms |

Auditing made the bulk update about 6 times slower. The statement-level version was not faster here,
because the work (30,000 audit rows) is the same; it wins when per-row work can be collapsed into a
single action, such as updating one summary row or validating a batch.

## 8. Logic in the database or in the application?

An honest comparison, for interviews and design reviews:

| In the database | In the application |
| --- | --- |
| Applies to every client: services, scripts, the admin console, a future rewrite | Applies only to code paths that call it |
| Runs next to the data: one round trip instead of many | Easy to test, debug, version, deploy and scale horizontally |
| Atomic with the data change | Rich ecosystem: libraries, observability, feature flags |
| Harder to test, review and deploy; skills are rarer | Can be bypassed by any other client |
| Scales only as far as the database does; CPU on the primary is the most expensive CPU you own | Scales out cheaply |

A rule of thumb that holds up well:

- **In the database:** data integrity (constraints, keys, `CHECK`), security boundaries (privileges,
  row-level security), audit trails, and small set-based operations that must be atomic with the data
  (the capstone's `place_order`).
- **In the application:** workflows, calls to other systems, anything that changes often, anything
  CPU-heavy.

---

# Part 2 - Security

## 9. In plain English: least privilege

Every connection to the database acts as a **role**. The safest role is one that can do exactly what its
job requires and nothing else: the web application can place orders but cannot drop tables, read bank
details or delete history; the reporting team can read reports but not customers' phone numbers. If the
application is compromised, the damage is limited to what its role could do. This is the **principle of
least privilege**, and in a database it is enforced by `GRANT` and `REVOKE`.

## 10. Roles, ownership and grants

In PostgreSQL, users and groups are both **roles**. A role with `LOGIN` can connect; any role can be a
**member** of another and inherit its privileges (`GRANT shop_app TO learner`), or switch to it with
`SET ROLE`.

- The **owner** of an object (its creator) can do anything with it, including `DROP` and granting
  privileges, and is not subject to row-level security by default. The application role should never
  own its tables: a migration role owns them.
- **Privileges** are granted per object type: `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`,
  `REFERENCES` and `TRIGGER` on tables; `USAGE` and `CREATE` on schemas; `EXECUTE` on functions;
  `USAGE` on sequences; `CONNECT` on databases.
- **Column privileges** narrow table privileges: `GRANT SELECT (seller_id, name, commission_rate) ON
  mkt.sellers TO shop_app` lets the application read sellers but not `payout_iban` (`SELECT *` fails),
  and `GRANT UPDATE (status) ON mkt.orders` lets it change an order's status but not its amount
  (Exercise 3.3).
- **Schemas** are a privilege boundary: without `USAGE` on a schema, nothing in it is reachable, whatever
  the table privileges (`permission denied for schema mkt`, Exercise 3.4).
- **`PUBLIC`** means every role. By default, `PUBLIC` may connect to databases, use the `public` schema
  (and create objects in it, before PostgreSQL 15) and **execute every new function**.

A typical layout:

```mermaid
flowchart LR
    MIG["migration role<br/>owns all objects"] --> SCHEMA[("mkt tables")]
    APP["shop_app<br/>LOGIN via app servers"] -->|"SELECT, INSERT,<br/>UPDATE (status)"| SCHEMA
    ANA["shop_analyst"] -->|"SELECT on views only"| REP[("mkt_reporting views")]
    REP -->|"read with the view<br/>owner's privileges"| SCHEMA
    DBA["DBA / break-glass role<br/>audited"] -.-> SCHEMA
```

## 11. Default privileges: secure for objects created later

A `GRANT` applies to objects that exist now. **Default privileges** apply to objects created later by a
given role:

```sql
ALTER DEFAULT PRIVILEGES IN SCHEMA mkt_reporting GRANT SELECT ON TABLES TO shop_analyst;
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
```

The first makes every new reporting view readable by analysts without a grant per view. The second
removes the built-in "everyone may execute new functions" rule. A subtle point measured in Exercise
3.5: a per-schema default (`IN SCHEMA ...`) can only **add** privileges to the built-in defaults, so
`ALTER DEFAULT PRIVILEGES IN SCHEMA x REVOKE EXECUTE ... FROM PUBLIC` does nothing. The revoke must be
global (for the creating role, in every schema).

## 12. SECURITY DEFINER, done safely

A function normally runs with the privileges of its **caller** (`SECURITY INVOKER`). A `SECURITY
DEFINER` function runs with the privileges of its **owner**, like a setuid program. That lets a role do
one precise thing it has no privilege for: the audit trigger writes to `audit_log`, which the
application cannot read or change (Exercise 2.3).

It is also the most common privilege-escalation hole in PostgreSQL. Three rules:

1. **Pin `search_path`**: `SET search_path = pg_catalog, pg_temp` on the function. Otherwise a caller
   can create an object (say, a function named `lower`) in a schema earlier in their path and have the
   definer function run it with the owner's privileges.
2. **Revoke `EXECUTE` from `PUBLIC`** and grant it only to the roles that need it.
3. **Never build SQL from arguments** inside it (section 13): an injectable definer function hands the
   caller the owner's privileges.

Audit them regularly (cheatsheet): definer functions that anyone may call, or that do not pin
`search_path`.

## 13. SQL injection, inside the database

Week 01's rule still holds: values are passed as **parameters**, never concatenated into SQL text. It
applies inside the database too, wherever SQL is built as a string (`EXECUTE` in PL/pgSQL, dynamic SQL
in procedures).

Exercise 3.6 attacked a `SECURITY DEFINER` search function built by concatenation:

```sql
'... WHERE is_active AND title ILIKE ''%' || p_term || '%'' ORDER BY ' || p_sort
```

- **Reading data.** The search term `zzz' UNION ALL SELECT seller_id, name || ': ' || payout_iban,
  commission_rate FROM mkt.sellers --` returned every seller's bank account to an analyst who had no
  access to `mkt` at all.
- **Changing data.** A function using plain `EXECUTE` (which runs several statements) let a "title"
  stack a second statement: `x' WHERE false; UPDATE mkt.sellers SET payout_iban = 'ATTACKER-IBAN' ...`
  redirected a seller's payouts. (`RETURN QUERY EXECUTE` refused a stacked statement, but still allowed
  the `UNION`.)

The fix, which returned 0 rows for the same attack:

```sql
IF p_sort NOT IN ('price', 'title', 'listing_id') THEN          -- identifiers: an allowlist
    RAISE EXCEPTION 'unsupported sort column: %', p_sort;
END IF;
RETURN QUERY EXECUTE format(
    'SELECT l.listing_id, l.title, l.price FROM mkt.listings l
     WHERE l.is_active AND l.title ILIKE $1 ORDER BY l.%I', p_sort)  -- %I quotes an identifier
USING '%' || replace(replace(replace(p_term, '\', '\\'), '%', '\%'), '_', '\_') || '%';  -- values: parameters
```

- **Values** go through `USING` (parameters `$1`, `$2`): never part of the SQL text.
- **Identifiers** that must vary (a sort column, a table name) are checked against an **allowlist** and
  quoted with `format('%I', ...)` or `quote_ident`. `%L` / `quote_literal` exist for literals, but
  parameters are better.
- **`LIKE` wildcards** in user input are escaped, or `%` becomes "match everything".
- **Static SQL** when nothing needs to vary: `RETURN QUERY SELECT ... WHERE title ILIKE p_term` has no
  string building at all.

Restricting `EXECUTE` reduces who can attack a vulnerable function; it does not fix it.

## 14. Secrets, sensitive data and auditing

- **Credentials** never live in code or in the repository: use a secrets manager (Vault, AWS Secrets
  Manager, Azure Key Vault) or environment variables injected at deploy time, rotate them, and prefer
  short-lived credentials (IAM database authentication, Vault dynamic secrets). Each service gets its
  own role, so a leaked password can be revoked without taking everything down.
- **Connections** use TLS (`sslmode=verify-full` checks the server's certificate), and `pg_hba.conf`
  allows only the networks and authentication methods (`scram-sha-256`, certificates) you expect.
- **Sensitive columns** (bank details, national ids, health data) are protected by column privileges
  and views; for stronger protection, encrypt them in the application with keys the database never
  sees (envelope encryption), accepting that you cannot then search or index them.
- **Logs and statistics leak data**: query text in logs, `pg_stat_statements` and error messages can
  contain personal data. Avoid logging statement parameters, restrict who reads logs, and never put a
  secret in a SQL comment.
- **Auditing** answers "who changed this, when, from what?". Triggers (Exercise 2.3) capture row changes
  within the database; the `pgaudit` extension logs statements and object access for compliance
  (PCI DSS, SOC 2, HIPAA). The application's end user is unknown to the database unless the application
  passes it, for example with `SET LOCAL app.user_id`.

---

# Part 3 - Multi-tenancy and row-level security

## 15. Three ways to host many customers

A **multi-tenant** system serves many customers (tenants) from one deployment: sellers on a
marketplace, companies in a SaaS product.

| Design | Isolation | Operations | Fits |
| --- | --- | --- | --- |
| Database per tenant | Strongest; per-tenant backup, restore, deletion and location | Expensive; thousands of databases are hard to migrate and monitor | Few, large, regulated tenants |
| Schema per tenant | Good; per-tenant restore possible | Migrations run N times; the catalog bloats beyond a few thousand schemas | Hundreds of mid-sized tenants |
| Shared tables with `tenant_id` | Weakest by default: one missing `WHERE` leaks data | Cheapest; one schema, one migration, millions of tenants | Many small tenants; most SaaS products |

Many products combine them: shared tables for the long tail, a dedicated database for the largest or
most regulated customers.

## 16. Row-level security

**Row-level security (RLS)** makes the shared-table design safe by putting the tenant filter in the
database. A **policy** is a predicate added to every query on the table by the roles it applies to:

```sql
ALTER TABLE mkt.orders ENABLE ROW LEVEL SECURITY;
CREATE POLICY seller_isolation ON mkt.orders
    TO shop_app
    USING      (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer)
    WITH CHECK (seller_id = NULLIF(current_setting('app.seller_id', true), '')::integer);
```

The application authenticates the seller, then sets the tenant for the transaction
(`SELECT set_config('app.seller_id', $1, true)`), and every query sees only that seller's rows, whether
or not the developer remembered the `WHERE` (Exercise 4.2: seller 2 saw its 10,000 orders and nothing
else; updating seller 1's order reported `UPDATE 0`).

- **`USING`** filters which existing rows a command can see, update or delete.
- **`WITH CHECK`** validates new and updated rows: seller 2 inserting a listing for seller 1 fails with
  `new row violates row-level security policy` (Exercise 4.3). Without it, `USING` is applied to new
  rows too.
- Policies can be per command (`FOR SELECT`, `FOR INSERT`...) and per role. Several **permissive**
  policies are combined with `OR`; `AS RESTRICTIVE` policies are combined with `AND`.
- **Fail closed.** `current_setting(name, true)` returns NULL when the setting does not exist, and
  `seller_id = NULL` matches nothing. `NULLIF(..., '')` matters because once a setting has been used in
  a session, `RESET` and the end of a `SET LOCAL` transaction leave it as an empty string, and
  `''::integer` is an error.

## 17. The three classic holes

1. **The owner bypasses RLS.** So do superusers and roles with `BYPASSRLS`. The learner, as owner, saw
   all 30,000 orders; with `FORCE ROW LEVEL SECURITY` and no policy for it, 0 (Exercise 4.4). The
   application role must never own the tables. Test RLS as the application role, never as the owner.
2. **Views leak.** A view reads its tables with its **owner's** privileges, and the owner bypasses RLS,
   so a convenient `daily_sales` view showed every seller's revenue to seller 2 (Exercise 4.5). Since
   PostgreSQL 15, `ALTER VIEW ... SET (security_invoker = true)` makes the view apply the caller's
   privileges and policies. `SECURITY DEFINER` functions and materialised views (which have no RLS at
   all) need the same care. In a partitioned table, policies on the parent do not apply to queries on a
   partition directly: grant nothing on partitions.
3. **Connection pools carry session state.** `SET app.seller_id = '2'` lasts for the session; with a
   pool, the next request on that connection, perhaps another seller's, inherits it. Always set the
   tenant per transaction: `SET LOCAL`, or `set_config(name, value, true)` (Exercise 4.6). This also
   works with PgBouncer in transaction mode.

RLS defends against **bugs**, not against an attacker who can run arbitrary SQL as the application role
(who could call `set_config` with another tenant's id). Parameterised queries stay the first line of
defence; stronger designs sign the tenant claim (a JWT verified in the policy, as Supabase and PostgREST
do).

## 18. RLS and performance

A policy is a predicate like any other, so Week 06 applies. Seller 2's "latest orders" query read 284
pages with a sequential scan; an index on `(seller_id, created_at)` turned it into a 4-page index scan
with the policy predicate in the index condition (Exercise 4.7).

- Lead tenant-scoped indexes with the tenant column.
- Keep policy expressions simple and `STABLE`: `current_setting` is evaluated once per statement and can
  be used as an index condition.
- A function called in a policy that is not `LEAKPROOF` forces the planner to apply the policy before
  user predicates, which can prevent index use. Built-in comparison operators are leakproof; mark your
  own functions `LEAKPROOF` only if they cannot reveal their arguments, even through error messages.
- Very large tenants can later move to their own partitions (`PARTITION BY LIST (tenant_id)`) or their
  own databases.

---

# Part 4 - Partitioning

## 19. In plain English: one big table as many small ones

A table holding five years of orders is mostly history that nobody reads, but every index, every
`VACUUM` and every retention `DELETE` deals with all of it. **Partitioning** splits one logical table
into many physical tables (**partitions**), each holding a range of rows, for example one month. Queries
still use the parent table; PostgreSQL routes inserted rows to the right partition and skips partitions
that cannot match a query.

## 20. Declarative partitioning

```sql
CREATE TABLE perf.orders_part (
    order_id bigint NOT NULL, customer_id bigint NOT NULL, order_date timestamp NOT NULL,
    status varchar(20) NOT NULL, channel varchar(10) NOT NULL,
    PRIMARY KEY (order_id, order_date)
) PARTITION BY RANGE (order_date);

CREATE TABLE perf.orders_2024_03 PARTITION OF perf.orders_part
    FOR VALUES FROM ('2024-03-01') TO ('2024-04-01');      -- FROM included, TO excluded
CREATE TABLE perf.orders_default PARTITION OF perf.orders_part DEFAULT;
```

| Method | Use when | Example |
| --- | --- | --- |
| `RANGE` | Time-series data with time-based retention; by far the most common | orders, events, logs by month |
| `LIST` | A small set of known values that need different handling | region, or one huge tenant in its own partition |
| `HASH` | Spreading writes or vacuum work evenly when there is no natural range | `PARTITION BY HASH (customer_id)`, modulus 16 |

**The primary key must include the partition key.** PostgreSQL has no global indexes: each partition
has its own, which enforces uniqueness only within itself. `PRIMARY KEY (order_id)` alone fails with
`unique constraint on partitioned table must include all partitioning columns` (Exercise 5.2). So
`order_id` uniqueness comes from its sequence rather than from an index, foreign keys to the table must
carry the partition key too, and anything that must be globally unique (the capstone's idempotency keys)
needs its own unpartitioned table.

Indexes created on the parent are created on every partition, now and later. Loading 1,000,000 rows
into 49 partitions took about 1.7 s.

## 21. Partition pruning, and where partitioning hurts

**Pruning** skips partitions whose bounds cannot match the `WHERE` clause, at planning time for
constants and at execution time for parameters and joins (shown as `Subplans Removed`). Measured on
1,000,000 orders (Exercise 5.3):

| Query | Partitioned | Unpartitioned |
| --- | --- | --- |
| One month, `order_date >= ... AND < ...` | 1 partition, 178 pages, 1.8 ms | about 8,300 pages, 16 ms |
| One month, `date_trunc('month', order_date) = ...` | all 49 partitions | full scan |
| One customer, `customer_id = ...` (indexed) | 49 index probes, 129 pages | 1 index probe, 33 pages |
| One order, `order_id = ...` | 48 index probes plus the default, 97 pages | 4 pages |

Three lessons:

- Pruning needs a predicate on the bare partition key, exactly like an index (Week 06). Rewrite
  functions of the key as ranges.
- The month query was faster mainly because the unpartitioned table had no index on `order_date`.
  **Partitioning is a data-management tool first, not a query accelerator.**
- Every query that does not filter on the partition key gets slower: one probe per partition, more
  planning work (2.5 to 15 ms on the first query of a session with dozens of partitions). Keep the
  number of partitions in the tens or low hundreds, and make common queries time-bounded.

## 22. Retention: where partitioning pays for itself

Removing 2021 from 1,000,000 orders (250,269 rows, Exercise 5.4):

| Method | Time | WAL written | Afterwards |
| --- | --- | --- | --- |
| `DELETE ... WHERE order_date < '2022-01-01'` | about 156 ms | 26 MB | 250,269 dead rows to vacuum; the file does not shrink |
| `DETACH PARTITION` and `DROP TABLE` for 12 partitions | about 42 ms | about 4.4 MB | disk space returned at once |

The gap grows with size: dropping a partition removes files, whatever they hold, while `DELETE` writes
every row to the WAL (which every replica and backup must also process) and leaves a vacuum behind.
`DETACH PARTITION ... CONCURRENTLY` (PostgreSQL 14+) avoids blocking queries on the parent, but cannot
run inside a transaction and is refused while the table has a default partition.

## 23. Operating partitions

- **Create partitions ahead of time**: a scheduled, idempotent job that keeps the next few months in
  place (the capstone's `market.ensure_partitions`), or the `pg_partman` extension.
- **Be careful with default partitions.** A row in the default partition that belongs to a range you
  then create blocks the creation: `updated partition constraint for default partition would be
  violated by some row` (Exercise 5.5). The repair is detach, create, move, re-attach. Many teams use no
  default partition and let a missing month fail loudly, with an alert long before it happens.
- **When not to partition**: tables that fit comfortably in memory and on one disk, tables queried
  mostly without the candidate key, or as a hoped-for fix for slow queries. The guideline is to consider
  it from tens or hundreds of GB, or when retention needs whole-period removal.
- **Partitioning is not sharding.** Partitions live on one server and share its CPU, memory and disk.
  Sharding (Part 7) spreads data across servers.

---

# Part 5 - Backup, recovery and high availability

## 24. In plain English: what you are protecting against

Data is lost in four ways: hardware fails, a data centre goes away, software corrupts data, and people
make mistakes (`DELETE` without the right `WHERE`, a bad migration, a compromised account). Replication
protects against the first two. Only **backups** protect against the last two, because a replica copies a
mistaken `DELETE` within milliseconds.

Two numbers define the requirement:

- **RPO** (recovery point objective): how much data you can afford to lose, measured in time. "At most 5
  minutes of orders."
- **RTO** (recovery time objective): how long you can be down. "Back within an hour."

## 25. Logical and physical backups

| | Logical: `pg_dump` | Physical: `pg_basebackup` plus WAL archiving |
| --- | --- | --- |
| Contains | SQL definitions and data, as of one snapshot | A copy of the data files, plus every change since |
| Scope | A database, schema or table | The whole cluster |
| Restore to | The same or a later major version | The same major version |
| Point-in-time recovery | No: only the moment of the dump | Yes: any moment covered by the archived WAL |
| Restore speed at scale | Slow: data is reloaded and indexes rebuilt | Fast: files copied, then WAL replayed |
| Typical use | Small databases, migrations, copying a table, a second independent copy | Production disaster recovery |

`pg_dump` runs in one `REPEATABLE READ` snapshot, so the dump is consistent while writes continue. Its
custom format (`-Fc`) is compressed and lets `pg_restore` list, select and parallelise. Exercise 6.2
dumped schema `mkt` in about 0.4 s. Roles are global objects and are **not** in a database dump:
`pg_dumpall --roles-only`.

**Point-in-time recovery (PITR).** A physical base backup plus a continuous archive of WAL segments can
restore the cluster to any moment: `recovery_target_time = '2026-12-07 14:03:00'`, just before the bad
statement. This is what turns an RPO of "last night" into an RPO of seconds. Tools such as pgBackRest,
Barman and WAL-G (and every managed database service) handle base backups, WAL archiving, retention,
encryption and verification.

## 26. An untested backup is not a backup

Exercise 6.3 restored the dump **next to** the live schema and proved it identical: the same count, the
same fingerprint (`md5(string_agg(row::text, '|' ORDER BY pk))`), and `EXCEPT` in both directions
returning nothing. A restore drill also measures the real RTO (0.45 s for 30,000 rows; for a terabyte,
hours), and checks roles, extensions and grants. Automate it: restore into a scratch environment on a
schedule, run the checks, alert on failure.

**Recovering one table** (Exercise 6.4) is the most common restore: a bad `DELETE`, not a disaster.
Restore just that table's data into a side schema (`pg_restore --data-only -t orders`), then copy back
only the missing rows, in a transaction, with `NOT EXISTS` so it is safe to repeat. The changes made
between the backup and the accident are lost: that is the RPO, and only PITR closes it.

## 27. Replication

**Streaming replication** sends the WAL from the **primary** to one or more **standbys**, which replay it
and stay an almost exact copy. Standbys can serve read-only queries (**read replicas**).

| Mode | The primary's commit waits for | Data loss if the primary dies | Cost |
| --- | --- | --- | --- |
| Asynchronous (default) | Its own WAL flush only | The last few transactions not yet sent | None on commit latency |
| Synchronous (`synchronous_commit = on` plus `synchronous_standby_names`) | A standby to confirm it has flushed the WAL | None for committed transactions | A network round trip on every commit; a stalled standby stalls writes unless several are listed |

`synchronous_commit = remote_apply` additionally waits until the standby has applied the change, so a
read on that standby right after the commit sees it.

**Replication lag** is how far a standby is behind. With asynchronous replicas, a user who writes on the
primary and immediately reads from a replica may not see their own write. Fixes: read your own writes
from the primary for a few seconds after a write, route by session, or wait for the replica to reach the
write's LSN.

**Logical replication** sends row changes (not WAL blocks) for chosen tables, through publications and
subscriptions. It works across major versions and to different schemas, which makes it the tool for
near-zero-downtime upgrades and migrations, and the basis of **change data capture** (Part 7).

## 28. Failover and high availability

When the primary fails, a standby is **promoted** to become the new primary, and clients must be
redirected to it. Doing this automatically and safely is the job of tools such as Patroni (with etcd or
Consul for consensus) or of a managed service (Amazon RDS Multi-AZ, Aurora, Cloud SQL, Azure Database
for PostgreSQL).

The dangerous case is **split brain**: the old primary is not dead, only unreachable, and both accept
writes. Consensus-based leader election and **fencing** (making sure the old primary can no longer
accept writes) prevent it. A senior answer to "the primary dies at 3 a.m." covers: how failure is
detected, who decides to promote, how clients find the new primary, what data may be lost (the
asynchronous replication gap), and how the old primary rejoins (`pg_rewind`).

---

# Part 6 - Operating a database

## 29. Finding what to fix: pg_stat_statements

`pg_stat_statements` records, per normalised query (constants replaced by `$1`, `$2`), the number of
calls, total and mean time, rows, and pages read. It must be loaded at server start
(`shared_preload_libraries`), which the lab does.

Ranking by **total time** finds what costs the server most overall: a 2 ms query run a million times
matters more than a 10-second report run once a day. Exercise 6.5:

| | Before | After two indexes |
| --- | --- | --- |
| Throughput (4 clients, 10 s) | about 1,100 per second | about 8,000 per second |
| Seller dashboard query | 1.9 ms mean, 281 pages per call | 0.087 ms, 7 pages (index-only scan) |
| Customer history query | 1.3 ms mean, 281 pages per call | 0.023 ms, 5 pages (no sort) |

The diagnosis took one query: 281 pages per call was the whole table. The loop to keep: measure, rank,
`EXPLAIN` the top entries, fix, measure again. Pair it with `log_min_duration_statement` (log slow
queries) and `auto_explain` (log their plans).

## 30. Reading a database's health

| Signal | Where | Worry when |
| --- | --- | --- |
| Cache hit ratio | `pg_stat_database` | Below about 99% on OLTP, or falling |
| Deadlocks, rollbacks | `pg_stat_database` | Rising: each deadlock is an application bug (Week 07) |
| Temporary files | `pg_stat_database.temp_bytes` | Sorts and hashes spilling to disk |
| Dead tuples | `pg_stat_user_tables` | Growing steadily: autovacuum is behind, or a long transaction blocks it |
| Unused indexes | `pg_stat_user_indexes.idx_scan = 0` | Over weeks, on every replica |
| Connections | `pg_stat_activity` | Near `max_connections`, or long `idle in transaction` sessions |
| Replication lag | `pg_stat_replication` | Growing: replicas serve stale reads, failover loses more |
| Transaction id age | `age(datfrozenxid)` | Approaching hundreds of millions: wraparound protection will force aggressive vacuums |

The statistics are counters since the last reset, so graph their rate of change in a monitoring system
(Prometheus with `postgres_exporter`, Datadog, a cloud console) and alert on trends.

## 31. Connection pooling

Each PostgreSQL connection is a separate server process with its own memory (several MB at least, more
with large `work_mem` sorts), and performance degrades well before `max_connections` when hundreds of
connections are active at once. A fleet of 50 application servers with 20 connections each is 1,000
connections, mostly idle.

A **connection pooler** such as PgBouncer sits between the application and the database and shares a
small number of server connections among many clients:

| PgBouncer mode | A server connection is held for | Breaks |
| --- | --- | --- |
| Session | The whole client session | Nothing, but saves little |
| Transaction (most common) | One transaction | Session state: `SET`, advisory session locks, `LISTEN`, and (historically) prepared statements |
| Statement | One statement | Multi-statement transactions |

Transaction mode is why the tenant setting must be per transaction (section 17), and why Week 07's
advisory locks should be transaction-level (`pg_advisory_xact_lock`) behind a pooler.

## 32. Schema changes and upgrades

- **Migrations as code**: versioned, reviewed scripts (Flyway, Liquibase, Alembic, Rails, Django)
  applied by CI/CD, never by hand in production.
- **Zero-downtime changes** follow expand and contract (Week 06): add new structures alongside the old,
  backfill in batches, switch the application, then remove the old. Add constraints `NOT VALID` then
  `VALIDATE`, create indexes `CONCURRENTLY`, and set `lock_timeout` before any DDL (Week 07).
- **Major-version upgrades**: `pg_upgrade --link` (minutes of downtime, mostly independent of size), or
  logical replication to a new cluster on the new version followed by a quick switchover (seconds of
  downtime, more moving parts). Test on a restored copy first; re-run `ANALYZE` afterwards.

---

# Part 7 - Scaling and data architecture

## 33. In plain English: one machine is enough for longer than you think

A single well-tuned PostgreSQL server with enough memory handles tens of thousands of simple queries
per second and terabytes of data. Most systems never outgrow one primary. When they do, the order of
remedies matters, because each step adds complexity that never goes away:

```mermaid
flowchart TD
    A["Slow or overloaded"] --> B["Fix queries and indexes<br/>pg_stat_statements, EXPLAIN"]
    B --> C["Pool connections<br/>PgBouncer"]
    C --> D["Scale up<br/>more CPU, memory, faster disks"]
    D --> E{"Read-heavy?"}
    E -->|yes| F["Read replicas<br/>and caching"]
    E -->|no, write-heavy| G["Partition, archive,<br/>move analytics out"]
    F --> H["Shard<br/>only when one primary<br/>cannot take the writes"]
    G --> H
```

## 34. Read replicas and caching

**Read replicas** add read capacity: send reports, search and dashboards to replicas, writes and
read-your-own-write paths to the primary. Costs: replication lag (section 27), more servers to run, and
application routing logic.

**Caching** (Redis, Memcached, an in-process cache, a CDN) keeps hot results close to the application.

| Pattern | How | Watch out for |
| --- | --- | --- |
| Cache-aside (read-through by the app) | Read the cache; on a miss, read the database and fill the cache with a TTL | Stale data until expiry; a stampede of misses when a hot key expires |
| Write-through | Write the database, then update the cache | A failure between the two leaves the cache wrong |
| Invalidate on write | Write the database, then delete the cache key | Races between a concurrent read filling an old value and the delete |
| Change-data-capture invalidation | Consume the database's change stream and invalidate from it | More infrastructure; the most reliable |

"There are only two hard things in computer science: cache invalidation and naming things." A cache is
a copy, and every copy needs a freshness story.

## 35. Sharding

**Sharding** splits data across several independent databases (shards) by a **shard key**: all of one
tenant's data on one shard, for example. It is the only way to scale writes beyond one primary, and the
most expensive architectural decision on this list.

- **Choosing the key**: queries should almost always include it (tenant id, customer id), and it should
  spread load evenly. A key that creates a hot shard (one celebrity tenant) defeats the purpose.
- **What gets hard**: queries and transactions across shards, unique constraints across shards,
  joins between tenants, global reporting, rebalancing when a shard fills up (resharding), and running N
  databases instead of one.
- **Options**: application-level sharding (the application picks the database); Citus (a PostgreSQL
  extension that distributes tables across nodes and keeps SQL); distributed SQL databases
  (CockroachDB, YugabyteDB, Google Spanner) that shard and replicate automatically, at the cost of
  higher latency per write (consensus) and different performance characteristics.

| Technique | Solves | Does not solve |
| --- | --- | --- |
| Partitioning | Huge tables: retention, vacuum, index size | Load beyond one server |
| Read replicas | Read throughput, read availability | Write throughput; replicas lag |
| Caching | Hot reads, latency | Writes; consistency |
| Sharding | Write throughput and data size beyond one server | Simplicity: cross-shard work becomes hard |

## 36. OLTP, OLAP and the star schema

**OLTP** (online transaction processing) is the application's workload: many small reads and writes of a
few rows, by key, with strict consistency. **OLAP** (online analytical processing) is reporting: few,
large queries scanning and aggregating millions of rows. Running heavy OLAP on the OLTP primary steals
its memory and I/O, and long analytical transactions hold back `VACUUM` (Week 07).

Analytics is usually modelled as a **star schema**:

- A **fact table** of measurable events at a chosen grain (the capstone's `fact_daily_sales`: one row per
  day, seller and listing, with orders, units and revenue).
- **Dimension tables** that describe them (`dim_date` with year, quarter, month, weekday; `dim_seller`).
  Analysts filter and group by dimension attributes and aggregate facts.

Where it runs, from simplest to most scalable: materialised views on the OLTP database (the capstone);
a read replica dedicated to analytics; a separate PostgreSQL with columnar storage; a cloud data
warehouse (Snowflake, BigQuery, Redshift) with columnar storage built for scans. Data gets there by
batch ELT (extract, load, then transform in the warehouse, with tools such as dbt) or continuously by
change data capture.

## 37. Change data capture

**Change data capture (CDC)** turns the database's write-ahead log into a stream of row changes that
other systems consume: PostgreSQL's logical decoding, read by Debezium into Kafka, or by managed
services. Uses: feeding the warehouse in near real time, updating search indexes and caches, and
publishing events to other services. Combined with Week 07's **outbox table**, CDC publishes exactly the
events that were committed, in order, without the application talking to the message broker inside its
transaction.

Operational warning: a **replication slot** keeps WAL until its consumer has read it. A consumer that
stops reading makes WAL pile up until the primary's disk is full. Monitor slot lag
(`pg_replication_slots`) and set `max_slot_wal_keep_size`.

## 38. The capstone: putting it together

Exercise 7 combines the whole course into one schema, `market`, and records its decisions in an
architecture decision record (ADR). How the requirements map to mechanisms:

| Requirement | Mechanism | Week |
| --- | --- | --- |
| Sellers isolated from each other | Row-level security on the parents, no grants on partitions, application role owns nothing | 8 |
| No double order on retry | Idempotency keys in an unpartitioned table with a primary key | 7, 8 |
| No oversell | Conditional `UPDATE ... WHERE stock >= qty`, `CHECK (stock >= 0)` | 5, 7 |
| Cheap retention | Monthly partitions created ahead by a scheduled function; detach and drop | 8 |
| Fast seller dashboard | Tenant-leading covering index, pruning, index-only scans | 6, 8 |
| Analysts kept off live tables | Materialised star schema, refreshed concurrently, separate role | 8 |
| Sensitive data hidden | Column privileges, no access to customers for analysts | 8 |
| Traceable price changes | `SECURITY DEFINER` audit trigger with a pinned `search_path` | 8 |

It is verified the way production schemas should be: a checks script of assertions run as the real
roles (and proven to fail when a policy is broken on purpose), and a concurrent load test that ended with
exactly 500 orders for 500 units of stock out of 4,000 attempts, 1,779 of them retries.

---

## Key takeaways

1. Put integrity, security boundaries and audit in the database; keep workflows and external calls in
   the application.
2. A view is an interface with dependencies; a materialised view is a cache with a refresh schedule.
3. Function language and volatility change plans; a query inside a per-row function is N+1 in disguise.
4. Triggers cannot be bypassed, which makes them right for audit and wrong for workflows; they multiply
   the cost of bulk writes.
5. Least privilege: the application never owns its tables; column privileges hide what it does not need;
   `SECURITY DEFINER` functions pin `search_path` and are not executable by `PUBLIC`.
6. Values go through parameters, identifiers through an allowlist and `format('%I')`, everywhere SQL is
   built from strings.
7. Row-level security fails closed only if you make it: `current_setting(..., true)`, `NULLIF`, per-transaction
   settings, `security_invoker` views, and tests as the application role.
8. Partition for data management (retention, vacuum), not for speed; the primary key must include the
   partition key, and queries without it get slower.
9. Replication protects against hardware failure; only backups protect against mistakes; only a restore
   proves a backup.
10. Scale in order: fix queries, pool, scale up, replicate and cache, and shard last.

Next: [02-resources.md](02-resources.md) for lectures and reading, then the
[exercises](exercises/README.md).

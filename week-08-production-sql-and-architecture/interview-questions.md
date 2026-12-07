# Week 08 Interview Questions

Answer out loud before opening each answer. Level 1 questions come up in most backend and database
interviews; Level 3 questions are what senior and staff candidates are expected to reason through,
usually as an open discussion rather than a single correct answer. The week ends with a live code review
and a system-design round.

---

## Level 1 - Fundamentals

**1. What is the difference between a view and a materialised view?**

<details><summary>Answer</summary>

A view is a stored query: reading it runs the query, so it is always current and stores nothing. A
materialised view stores the query's result: reads are fast, but the data is as old as the last
`REFRESH`. Views are for simplification, stable interfaces and security (expose a subset of columns);
materialised views are for expensive aggregates that can be slightly stale, such as dashboards. A strong
answer mentions that a plain refresh blocks readers and `REFRESH ... CONCURRENTLY` needs a unique
index.
</details>

**2. What is the difference between a function and a stored procedure in PostgreSQL?**

<details><summary>Answer</summary>

A function returns a value (or a set of rows), is called inside queries (`SELECT f(x)`), and always runs
inside the caller's transaction. A procedure is called with `CALL`, returns nothing (or `OUT`
parameters), and can `COMMIT` and `ROLLBACK` inside its body, which makes it suitable for batch jobs
that commit in pieces. (In SQL Server and MySQL the vocabulary differs: stored procedures there are the
general-purpose tool.)
</details>

**3. What is a trigger? Give a good and a bad use.**

<details><summary>Answer</summary>

Code that runs automatically before or after rows are inserted, updated or deleted, per row or per
statement. Good: an audit trail that no code path can skip, or maintaining `updated_at`. Bad: business
workflows such as sending emails or calling other services, because they are invisible to application
developers, slow down bulk operations and cannot be undone if the transaction rolls back.
</details>

**4. What does "least privilege" mean for a database?**

<details><summary>Answer</summary>

Each role gets exactly the privileges its job needs and nothing more: the application can read and write
its tables but not drop them or read data it does not use; reporting can read views but not personal
data; only a migration role owns objects and changes schema. If a component is compromised, the damage
is limited to what its role allows. In practice: separate roles per service, no superuser or owner
accounts in applications, column privileges for sensitive columns, and `EXECUTE` on functions only where
needed.
</details>

**5. How do you prevent SQL injection?**

<details><summary>Answer</summary>

Pass values as parameters (prepared statements, `$1` placeholders), never by concatenating them into SQL
text, in application code and in dynamic SQL inside the database (`EXECUTE ... USING`). Identifiers that
must vary (a sort column) come from an allowlist and are quoted (`format('%I')`). Escaping is a last
resort. Defence in depth: the application role has least privilege, so a successful injection can do
little, and errors are not shown to users.
</details>

**6. What is row-level security?**

<details><summary>Answer</summary>

A database feature that filters which rows a role can see or change, by attaching policies (predicates)
to a table. Typical use: multi-tenant applications, where every query automatically gets
`tenant_id = <current tenant>`, so a forgotten `WHERE` cannot leak another customer's data. The
application sets the tenant per transaction; owners, superusers and `BYPASSRLS` roles bypass it.
</details>

**7. What is table partitioning, and why would you use it?**

<details><summary>Answer</summary>

Splitting one logical table into several physical tables (partitions), by a range (dates), a list
(regions) or a hash. Queries still use the parent; the planner skips partitions that cannot match
(pruning). The main benefits are operational: dropping an old partition instead of deleting millions of
rows, smaller indexes, vacuum per partition. Queries that filter on the partition key can get faster;
queries that do not, get slower.
</details>

**8. What is the difference between a logical and a physical backup?**

<details><summary>Answer</summary>

A logical backup (`pg_dump`) exports definitions and data as SQL or an archive, for a database, schema or
table, restorable into newer versions, but slow to restore at scale and only to the moment of the dump.
A physical backup (`pg_basebackup`, pgBackRest) copies the data files; combined with archived WAL it can
restore the whole cluster to any point in time, and restores much faster. Production systems use
physical backups with WAL archiving, often plus periodic logical dumps.
</details>

---

## Level 2 - Intermediate

**9. How does row-level security fail in practice? Name three ways.**

<details><summary>Answer</summary>

1. The application connects as the table owner (or a superuser), which bypasses policies. Fix: a
   separate application role, or `FORCE ROW LEVEL SECURITY`.
2. A view or `SECURITY DEFINER` function reads the table with its owner's privileges, so it shows every
   tenant. Fix: `security_invoker = true` views (PostgreSQL 15+), careful definer functions.
3. The tenant is set at session level behind a connection pool, and the next request inherits it. Fix:
   `SET LOCAL` or `set_config(..., true)` per transaction.

Also worth naming: materialised views have no RLS, `TRUNCATE` ignores it, partitions queried directly
skip the parent's policies, and a missing `NULLIF` turns an unset tenant into an error.
</details>

**10. Why is `SECURITY DEFINER` dangerous, and how do you write one safely?**

<details><summary>Answer</summary>

The function runs with its owner's privileges, so any way for the caller to influence what it runs is
privilege escalation. Two classic holes: an unpinned `search_path`, which lets the caller create an
object (a function or operator) that the definer function resolves and executes as the owner; and
dynamic SQL built from arguments. Write it with `SET search_path = pg_catalog, pg_temp`, schema-qualified
names, parameters instead of concatenation, `EXECUTE` revoked from `PUBLIC`, and review it like a setuid
binary.
</details>

**11. Your materialised view takes 2 minutes to refresh and dashboards freeze during it. What do you
do?**

<details><summary>Answer</summary>

Switch to `REFRESH MATERIALIZED VIEW CONCURRENTLY` (after adding a unique index on its key), which lets
readers continue during the refresh at the cost of a slower, heavier refresh. If 2 minutes of
recomputation is itself the problem, refresh less of it: an incremental summary table updated per day or
per partition, or a materialised view per period. Schedule refreshes outside peaks, show the data's age
on the dashboard, and make sure two refreshes never overlap.
</details>

**12. When does partitioning make things worse?**

<details><summary>Answer</summary>

When queries do not filter on the partition key: each one probes every partition (in Exercise 5, a
customer lookup read about 4 times as many pages, and a lookup by id 97 pages instead of 4). When there
are too many partitions: planning time and lock overhead grow with their number. When the table is
small: you pay the complexity for nothing. And it complicates the schema: the primary key and every
unique constraint must include the partition key, and foreign keys to the table must carry it.
</details>

**13. How would you delete five years of old data from a 2-billion-row table that is not
partitioned?**

<details><summary>Answer</summary>

Not with one `DELETE`: it would run for hours, hold locks, generate enormous WAL for replicas and
backups, and leave a huge vacuum. Options: delete in small batches (by primary-key ranges, a few
thousand rows per transaction, with pauses and monitoring of replication lag), from a scheduled job or a
procedure that commits per batch; or, if most of the table goes, copy the rows to keep into a new
(partitioned) table, switch over, and drop the old one. Then partition the new table by time so that
next year's retention is `DROP TABLE` on a partition.
</details>

**14. How do you know your backups work?**

<details><summary>Answer</summary>

By restoring them, regularly and automatically: restore into a scratch environment, check that the
database starts, compare row counts and fingerprints of key tables against the source (or against
expected values), run a smoke test, and record how long it took (the real RTO). Also verify that WAL
archiving is continuous (no gaps), that backups are encrypted and stored in another location or account,
and that roles and configuration are included. Alert when a drill fails or a backup is missing.
</details>

**15. What is replication lag, and what problem does it cause for applications?**

<details><summary>Answer</summary>

The delay between a change committing on the primary and being applied on a replica. With asynchronous
replicas, a user who updates their profile and is immediately served from a replica sees the old value
(a read-your-writes violation); two reads from different replicas can even go backwards in time. Fixes:
route a user's reads to the primary for a short time after their writes, pin a session to one replica,
wait for the replica to replay up to the write's LSN, or use synchronous `remote_apply` for the few
cases that need it. Monitor lag and take lagging replicas out of rotation.
</details>

**16. Why do PostgreSQL deployments use a connection pooler such as PgBouncer?**

<details><summary>Answer</summary>

Each connection is a server process with its own memory, and throughput degrades when hundreds of
connections are active at once, while application fleets easily open thousands of mostly idle
connections. A pooler multiplexes many client connections onto a small number of server connections.
In transaction mode, a server connection is held only for one transaction, so session state (`SET`,
session advisory locks, `LISTEN`) cannot be relied on: set per-transaction settings with `SET LOCAL`.
</details>

---

## Level 3 - Senior and staff

**17. Partitioning, read replicas or sharding: which problem does each solve, and how do you decide?**

<details><summary>Answer</summary>

- **Partitioning** solves the management of very large tables on one server: retention by dropping
  partitions, smaller indexes, vacuum per partition, pruning for time-bounded queries. It does not add
  CPU, memory or disk.
- **Read replicas** add read capacity and availability; they do not help writes, and they introduce
  lag.
- **Sharding** spreads data and writes across servers; it is the only option when one primary cannot
  take the write load or hold the data, and it makes cross-shard queries, transactions, constraints and
  operations hard.

Decide from measurements: what is saturated (CPU, I/O, connections, storage), whether the load is reads
or writes, and the growth curve. Exhaust cheaper options first: query and index fixes, pooling, a bigger
machine, caching, moving analytics out. Choose the shard key from the access patterns (almost every
query must include it) and plan for the hot tenant.
</details>

**18. The primary database fails at 3 a.m. Walk through what happens and what data could be lost.**

<details><summary>Answer</summary>

- **Detection**: health checks (Patroni, the managed service) notice the primary is unreachable; the
  timeout trades false failovers against downtime.
- **Decision**: a consensus system (etcd, Consul) or the cloud control plane chooses a standby, usually
  the most up to date, and **fences** the old primary so it cannot keep accepting writes (split brain).
- **Promotion**: the standby replays the WAL it has and becomes the primary.
- **Redirection**: clients reach the new primary through a virtual IP, DNS, a proxy or the driver's
  multi-host connection string, and reconnect; in-flight transactions fail and must be retried
  (idempotency matters here).
- **Data loss**: with asynchronous replication, transactions committed on the old primary but not yet
  received by the standby are lost (typically milliseconds to seconds); with synchronous replication,
  none that were acknowledged.
- **Afterwards**: rebuild or `pg_rewind` the old primary as a standby, check replication, review why it
  failed, and confirm backups and WAL archiving continued on the new primary.
</details>

**19. Design multi-tenant isolation for a B2B SaaS product with 20,000 tenants.**

<details><summary>Answer</summary>

Shared tables with a `tenant_id` column on every tenant-owned table (including in composite primary and
foreign keys, so a row can never reference another tenant's row), and row-level security on all of them:
`USING` and `WITH CHECK` on `NULLIF(current_setting('app.tenant_id', true), '')`. The application
authenticates the user, resolves the tenant, and sets it per transaction with `set_config(..., true)`,
which works with transaction pooling. The application role owns nothing; views over tenant tables are
`security_invoker`; no `TRUNCATE` grants; tenant-leading indexes everywhere. Tests run as the application
role and assert isolation (including negative tests) in CI. Large or regulated tenants can move to
dedicated databases or partitions behind a routing layer. Mention the limit: RLS stops bugs, not an
attacker who can run arbitrary SQL as the application role, so injection defences and least privilege
still matter.
</details>

**20. Should business logic live in stored procedures?**

<details><summary>Answer</summary>

Some of it. In the database: integrity (constraints), security boundaries (privileges, RLS), audit, and
small set-based operations that must be atomic with the data and benefit from running next to it (an
idempotent order placement, a batch archive). In the application: workflows, integrations with other
systems, frequently changing rules, CPU-heavy logic, anything that needs rich testing and observability
tools. The arguments for the database: one enforcement point for every client, fewer round trips,
atomicity. Against: harder testing, deployment and debugging, scarcer skills, and the most expensive,
least scalable CPU in the system. Whatever the split, database code is versioned, reviewed and tested in
CI like any other code, and the boundary is written down.
</details>

**21. Design the backup and recovery strategy for an order database with an RPO of 5 minutes and an RTO of
1 hour.**

<details><summary>Answer</summary>

- **Physical backups** with a tool such as pgBackRest: a weekly full and daily incremental or
  differential backup, compressed and encrypted, to object storage in another region or account.
- **Continuous WAL archiving** (with `archive_timeout` or streaming archiving so a quiet period cannot
  exceed the RPO), giving point-in-time recovery; alert if archiving lags.
- **A standby** (or two) for hardware failures, so most incidents are a failover in seconds rather than a
  restore; backups cover logical errors.
- **Restore time**: measure it. If restoring the full backup plus a day of WAL takes longer than an hour,
  back up more often, restore in parallel, or keep a delayed replica for fast recovery from mistakes.
- **Drills**: an automated monthly restore with verification, plus a documented runbook for "recover one
  table to 14:03" (restore to a side instance, extract, merge back).
- **Retention** sized for compliance and for discovering mistakes late (a bug noticed after two weeks).
</details>

**22. A query that used to take 20 ms now takes 2 seconds, and nothing was deployed. How do you
investigate?**

<details><summary>Answer</summary>

Start from evidence: `pg_stat_statements` for when its mean time changed and whether calls or rows grew;
`EXPLAIN (ANALYZE, BUFFERS)` now, compared with the plan you expect. Common causes: a plan change after
statistics changed (data grew past a threshold, a new skew, `ANALYZE` not run after a bulk load), bloat
from a vacuum that cannot keep up (often a long-running transaction or an abandoned replication slot), a
parameter that hits a skewed value (generic plans for prepared statements), lock waits rather than
execution (`pg_stat_activity` wait events), cache eviction by a new heavy workload, or I/O saturation on
the host. Fix the cause (statistics, an index, vacuum, the blocking session), then add the check that
would have caught it earlier.
</details>

**23. When would you move analytics out of the OLTP database, and how?**

<details><summary>Answer</summary>

When analytical queries compete with transactions for CPU, I/O and memory, hold back vacuum with long
snapshots, or need data from several systems. Steps, from cheapest: materialised views or summary tables
refreshed on a schedule; a dedicated read replica for reporting; a warehouse (Snowflake, BigQuery,
Redshift, or PostgreSQL with columnar storage) modelled as star schemas, fed by batch ELT or change data
capture from the WAL (Debezium, managed CDC). Discuss freshness (minutes versus hours), the cost of the
pipeline, schema evolution, and that personal data copied to the warehouse needs the same protection.
</details>

**24. How do you upgrade a 5 TB PostgreSQL database to a new major version with minimal downtime?**

<details><summary>Answer</summary>

Two approaches. `pg_upgrade --link` on the same storage: minutes of downtime mostly independent of size,
but the old cluster cannot be started once the new one runs (take a backup or keep a standby on the old
version as a fallback), and replicas must be rebuilt or upgraded with care. Logical replication: build a
new cluster on the new version, replicate tables from the old one, verify, then switch the application
over with seconds of downtime; caveats are sequences (copy them at cutover), DDL during replication, large
objects, and making sure every table has a primary key or replica identity. Either way: test on a
restored copy, check extensions, run `ANALYZE` after the upgrade, and have a rollback plan.
</details>

---

## Live round: review this function

A pull request adds a search endpoint for the support team. Review it.

```sql
CREATE FUNCTION support.find_orders(p_customer_email text, p_status text, p_sort text)
RETURNS SETOF orders
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    RETURN QUERY EXECUTE
        'SELECT o.* FROM orders o JOIN customers c ON c.customer_id = o.customer_id
         WHERE c.email = ''' || p_customer_email || '''
           AND o.status = ''' || p_status || '''
         ORDER BY ' || p_sort;
END;
$$;
GRANT EXECUTE ON FUNCTION support.find_orders(text, text, text) TO support_role;
```

<details><summary>Answer</summary>

Problems, roughly by severity:

1. **SQL injection with the owner's privileges**: the email, status and sort column are concatenated
   into the query of a `SECURITY DEFINER` function. `x' UNION ALL SELECT ... --` reads any table the
   owner can read. Pass the values with `EXECUTE ... USING $1, $2`, check `p_sort` against an allowlist
   and quote it with `format('%I')`. Better still, write it as static SQL with a `CASE` in `ORDER BY` or
   a fixed sort.
2. **Unpinned `search_path`**: `orders` and `customers` are unqualified, and the function has no
   `SET search_path`. A caller who can create objects in a schema on their path can substitute their
   own `orders`. Add `SET search_path = pg_catalog, pg_temp` and schema-qualify every name.
3. **`EXECUTE` is still granted to `PUBLIC`** (the default for new functions): the `GRANT` to
   `support_role` adds a grantee, it does not remove `PUBLIC`. `REVOKE EXECUTE ... FROM PUBLIC`.
4. **Does it need to be `SECURITY DEFINER` at all?** If support should see orders, grant `support_role`
   `SELECT` on a view with the columns it needs, and let the function be `SECURITY INVOKER`. If definer
   rights are needed, limit what is returned.
5. **It returns `SETOF orders`, every column**, including anything sensitive added to `orders` later.
   Return an explicit column list (`RETURNS TABLE (...)`) or a view type.
6. **No row-level restrictions or limits**: no `LIMIT`, so a broad search returns everything; consider
   pagination and a maximum. If the system is multi-tenant, it bypasses tenant isolation as the owner.
7. **Email comparison**: `c.email = ...` is case-sensitive; normalise (`lower()` with a matching index,
   or `citext`), and make sure `customers.email` is indexed.
8. **Auditing**: support access to customer orders is usually something you must be able to report on;
   log who searched for whom.

A strong candidate rewrites it as a `SECURITY INVOKER` function (or a definer function with a pinned
`search_path`) using static SQL or `format('%I')` plus `USING`, an allowlisted sort, an explicit column
list, a `LIMIT`, `EXECUTE` revoked from `PUBLIC`, and a test that the injection string returns nothing.
</details>

---

## System design round

**"Design the data layer for a global e-commerce marketplace: 50,000 sellers, 20 million customers,
2 million orders a day at peak, sellers see only their own data, finance needs daily reports, and the
business wants no lost orders."**

Spend about 40 minutes. Interviewers look for the order of your reasoning as much as the answer.

<details><summary>A strong answer covers</summary>

1. **Requirements and numbers first.** 2 million orders a day is about 25 per second on average and
   perhaps 10 times that at peak: comfortably within one well-sized PostgreSQL primary. Reads (browsing,
   search) dwarf writes. Ask about regions, data residency, retention and the reporting freshness
   needed.
2. **Core model.** Sellers, listings, customers, orders and order lines, payments, with constraints
   (`CHECK (stock >= 0)`, foreign keys, unique idempotency keys). Money in `numeric`, times in
   `timestamptz`.
3. **Order placement.** One short transaction: idempotency key insert, conditional stock decrement,
   order insert, outbox event; payment and emails happen after commit through the outbox (Week 07). Retry
   serialization failures and deadlocks; lock rows in a consistent order.
4. **Tenant isolation.** Shared tables with `seller_id` and row-level security, application role without
   ownership, per-transaction tenant setting (compatible with PgBouncer transaction pooling),
   tenant-leading indexes.
5. **Growth.** Orders partitioned by month, created ahead by a job, old partitions detached and archived
   after the retention period. Search moves to a search engine fed by CDC; browsing pages are cached.
6. **Reads.** Read replicas for seller dashboards and browsing where seconds of lag are acceptable;
   read-your-writes from the primary after a write.
7. **Reporting.** A warehouse fed by CDC (or nightly ELT) with a star schema for finance; no heavy
   analytics on the primary.
8. **Availability and recovery.** A synchronous standby in another zone for "no lost orders" (RPO zero
   for acknowledged commits), automatic failover with fencing, physical backups with WAL archiving and
   monthly restore drills, a delayed replica or PITR for logical mistakes.
9. **Security.** Least-privilege roles per service, secrets in a vault, TLS, column privileges for
   payout details and personal data, `pgaudit` for compliance, no `SECURITY DEFINER` without review.
10. **Operations.** `pg_stat_statements` dashboards, alerts on replication lag, partition headroom,
    vacuum and transaction id age, connection counts, and slot retention; migrations through CI with
    expand and contract.
11. **When to shard.** Not on day one. State the signal that would trigger it (write CPU or WAL volume
    beyond one primary, or regional residency), the likely shard key (`seller_id`), and the costs
    (cross-shard reporting moves entirely to the warehouse, global uniqueness from ids such as
    UUIDv7).

Weaker answers jump straight to sharding or microservices without numbers, put analytics on the primary,
call the payment provider inside the order transaction, or forget backups and restore testing.
</details>

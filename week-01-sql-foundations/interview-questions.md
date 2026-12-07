# Week 01 Interview Questions - SQL Foundations

Three levels. **Level 1** is what a junior or mid-level candidate is expected to answer. **Level 2** is
where senior candidates separate themselves: edge cases, failure modes and reasoning about behaviour.
**Level 3** is staff and architect territory: trade-offs, process, risk and organisational impact.

Read the question, answer it out loud, *then* read the answer. Interviews test recall, not recognition.

---

## Level 1 - Junior and mid-level

### Q1. What is a relational database, and what is SQL?

**Short answer**: A relational database stores data in tables of rows and columns, with relationships
between tables expressed through keys, and enforces rules (constraints) on that data. SQL is the
declarative language used to define, query and modify it.

**Deeper explanation**: "Relational" comes from the mathematical *relation* (a set of tuples), not from
"tables relate to each other," although they do. The practical value is threefold: data integrity through
constraints, safe concurrent access through transactions, and a declarative query language that lets the
database optimise *how* a question is answered.

**What the interviewer is testing**: Whether you understand that the database does more than store data.

**Follow-ups**: "What does declarative mean?" "When would you not use a relational database?" (Very high
write volume with simple access patterns, schema-less documents, graph traversal, full-text search, time
series at extreme scale. Even then, PostgreSQL often goes surprisingly far.)

---

### Q2. What is the difference between DDL, DML, DCL and TCL?

**Short answer**: DDL defines structure (`CREATE`, `ALTER`, `DROP`, `TRUNCATE`). DML changes data
(`INSERT`, `UPDATE`, `DELETE`, `MERGE`). DCL controls permissions (`GRANT`, `REVOKE`). TCL controls
transactions (`BEGIN`, `COMMIT`, `ROLLBACK`, `SAVEPOINT`). `SELECT` is sometimes classed separately as DQL.

**Follow-up that catches people**: "Is `TRUNCATE` DDL or DML?" It is classed as DDL in most databases,
which is why MySQL and Oracle implicitly commit around it. In PostgreSQL it is transactional and can be
rolled back.

---

### Q3. What is the difference between a primary key and a unique constraint?

**Short answer**: Both enforce uniqueness and both are usually backed by an index. A table has at most
**one** primary key, and its columns are implicitly `NOT NULL`. A table can have **many** unique
constraints, and their columns can be nullable.

**Deeper explanation**: How unique constraints treat NULL differs by database. In PostgreSQL, Oracle and
MySQL, multiple NULLs are allowed in a unique column, because NULL is not equal to NULL. SQL Server allows
only one NULL in a unique constraint. PostgreSQL 15+ lets you choose with `UNIQUE NULLS NOT DISTINCT`.

**Red flags**: "A primary key is just a unique key." It misses the `NOT NULL` property and its role as the
row's identity and the target of foreign keys.

---

### Q4. How do you check for NULL, and why does `= NULL` not work?

**Short answer**: Use `IS NULL` / `IS NOT NULL`. NULL means unknown, so any comparison with it, including
`NULL = NULL`, evaluates to UNKNOWN rather than TRUE, and `WHERE` keeps only TRUE rows.

**Deeper explanation**: Mention three-valued logic by name, and the practical consequence that
`WHERE col <> 'x'` silently excludes NULL rows. Strong candidates also mention `COALESCE` for defaults,
`NULLIF` for safe division, and `IS DISTINCT FROM` for null-safe comparison.

**Follow-up**: "What does `COUNT(col)` do with NULLs?" (Ignores them; `COUNT(*)` does not.)

---

### Q5. What is the difference between `DELETE`, `TRUNCATE` and `DROP`?

**Short answer**: `DELETE` removes selected rows, supports `WHERE`, fires triggers, and is fully
transactional. `TRUNCATE` removes all rows quickly by deallocating storage, with no `WHERE` and no row
triggers. `DROP` removes the table entirely, including its structure.

**Deeper explanation**: Mention that on a very large table `DELETE` without `WHERE` is slow, generates a
lot of transaction log (WAL in PostgreSQL), and in PostgreSQL leaves dead tuples for `VACUUM`. `TRUNCATE`
needs an exclusive lock and cannot be used on a table referenced by a foreign key unless you also truncate
the referencing tables (or use `CASCADE`).

---

### Q6. `CHAR`, `VARCHAR` and `TEXT`: what is the difference?

**Short answer**: `CHAR(n)` is fixed-length and pads with spaces. `VARCHAR(n)` is variable-length with a
maximum. `TEXT` is variable-length with no declared maximum.

**Deeper explanation**: In PostgreSQL, `VARCHAR` and `TEXT` have identical storage and performance;
`VARCHAR(n)` only adds a length check. `CHAR(n)` is almost never the right choice: the padding causes
surprising comparison behaviour, and it saves no space. In SQL Server and MySQL, length limits can affect
index key size limits and memory grants, so the answer is genuinely database-dependent. Saying so earns
points.

---

## Level 2 - Senior

### Q7. Explain the logical order of evaluation of a SELECT statement, and give two practical consequences.

**Short answer**: `FROM` → `WHERE` → `GROUP BY` → `HAVING` → `SELECT` → `DISTINCT` → `ORDER BY` →
`LIMIT`. Consequence one: `SELECT` aliases cannot be used in `WHERE`. Consequence two: `LIMIT` is applied
last, so without a deterministic `ORDER BY` it returns an arbitrary subset.

**Deeper explanation**: Other consequences: aggregate functions cannot appear in `WHERE` (aggregation has
not happened yet), which is why `HAVING` exists; window functions (Week 04) are evaluated during `SELECT`,
so you cannot filter on them in `WHERE` either. Then separate *logical* from *physical*: the optimizer may
push predicates into scans, reorder joins, or stop early for `LIMIT`, as long as the result is identical.
Logical order is for reasoning about correctness; `EXPLAIN` is for reasoning about performance.

**What the interviewer is testing**: Whether you have a mental model, or a collection of memorised rules.

---

### Q8. A report of "customers not in London" is missing customers. What would you check?

**Short answer**: NULL cities. `WHERE city <> 'London'` evaluates to UNKNOWN for rows where `city` is NULL,
so they are excluded.

**Deeper explanation**: Fix with `OR city IS NULL` or `IS DISTINCT FROM`, but first ask the business
whether customers with an unknown city *should* be included. That is a requirements question, not a
syntax question. Then think about the root cause: why is `city` nullable, and does NULL have a documented
meaning? Other things to check in the same investigation: case and whitespace differences (`'london '`),
and whether the report uses an inner join that drops customers with no orders (Week 02).

**Red flags**: Fixing the symptom without asking which behaviour is correct.

---

### Q9. Why is `WHERE created_at BETWEEN '2024-01-01' AND '2024-01-31'` a bug, and what is the right pattern?

**Short answer**: If `created_at` is a timestamp, `'2024-01-31'` means midnight at the start of 31 January,
so almost the whole last day is excluded. Use a half-open range:
`created_at >= '2024-01-01' AND created_at < '2024-02-01'`.

**Deeper explanation**: The half-open range is correct at any precision, composes cleanly (consecutive
months never overlap or leave gaps), and is **SARGable**: it can use a B-tree index on `created_at`.
Alternatives such as `DATE(created_at) = ...` or `EXTRACT(MONTH FROM created_at) = 1` are correct but
usually force a full scan unless you add an expression index. A senior answer also mentions time zones: with
`TIMESTAMPTZ`, "January" depends on whose midnight you mean, so the boundary literals should carry an
explicit zone (`'2024-02-01 00:00:00+05:30'`) or be computed in the application in the business's time
zone.

---

### Q10. How would you paginate an API endpoint over a table with 50 million rows?

**Short answer**: Not with `OFFSET`. Use keyset (cursor) pagination:
`WHERE (created_at, id) < (:last_created_at, :last_id) ORDER BY created_at DESC, id DESC LIMIT 20`,
backed by an index on `(created_at, id)`.

**Deeper explanation**: `OFFSET n` makes the database produce and discard `n` rows, so page 10,000 is
thousands of times slower than page 1. Offset pagination also shows duplicates or skips rows when data
changes between requests. Keyset pagination is constant-time per page and stable under inserts. The
trade-off is that you cannot jump to an arbitrary page number, which most infinite-scroll and API
consumers do not need anyway. The unique tie-breaker (`id`) is essential in both approaches.

---

### Q11. What is SQL injection, and how do you prevent it?

**Short answer**: SQL injection happens when user input is concatenated into a SQL string, so crafted input
changes the query's structure, for example `' OR '1'='1`. Prevent it with **parameterised queries**
(prepared statements), where the query text and the values are sent separately and the values can never be
interpreted as SQL.

**Deeper explanation**: Escaping input by hand is fragile and not a defence. ORMs parameterise by default
but usually offer a raw-SQL escape hatch that reintroduces the risk. Identifiers (table and column names)
cannot be parameterised; if they must be dynamic, validate them against an allow-list. Defence in depth:
the application's database user should have only the privileges it needs (no `DROP`, no superuser), so a
successful injection does less damage.

**Red flags**: "We sanitise the input." "We use stored procedures, so we are safe." (Stored procedures that
build dynamic SQL from their arguments are just as vulnerable.)

---

## Level 3 - Staff and architect

### Q12. Should data validation live in the database (constraints) or in the application?

**Short answer**: Both, for different reasons. The database is the only layer that sees *every* write, so
invariants that must never be violated (uniqueness, referential integrity, non-negative balances, valid
states) belong in constraints. The application validates for user experience: early, friendly,
context-aware error messages.

**Deeper explanation**: Systems outlive their first application. Within a few years a database is written
to by several services, batch jobs, migrations, admin tools and engineers running manual fixes. Rules that
live only in one service's code are not rules; they are suggestions. The cost of a `CHECK` constraint is
microseconds per write; the cost of discovering that 3% of your orders reference deleted customers is an
expensive data-cleansing project, and sometimes a regulatory problem.

The counter-arguments are worth naming. Complex cross-row or cross-service rules can be impractical as
constraints. Some distributed or sharded databases cannot enforce foreign keys across nodes. Some teams
avoid foreign keys on very high-throughput tables because of lock contention. These are deliberate,
documented trade-offs, not defaults.

**What the interviewer is testing**: Whether you think about the system over years and across teams, not
just your own service this quarter.

---

### Q13. You need to fix a data bug by updating 30 million rows in a production table. Walk me through it.

**Short answer**: Never in a single statement. Measure the scope, back up or snapshot the affected data,
run in batches with small transactions, make the change idempotent and restartable, monitor replication lag
and locks, and get the change reviewed like code.

**Deeper explanation**:

1. **Scope and verify**: `SELECT COUNT(*)` with the exact `WHERE` clause; spot-check sample rows; agree
   the expected count with whoever reported the bug.
2. **Make it reversible**: copy the affected keys and old values into a backup table first, or confirm that
   point-in-time recovery covers the window.
3. **Batch it**: update in chunks of, say, 5,000 to 50,000 rows by primary key range. A single huge
   transaction holds row locks for its whole duration, bloats the transaction log, can stall replicas, and
   on rollback takes as long again to undo.
4. **Make it idempotent**: the `WHERE` clause should exclude already-fixed rows, so the job can be stopped
   and restarted safely.
5. **Watch the system**: replica lag, lock waits, I/O, and in PostgreSQL table bloat (every `UPDATE` writes
   a new row version, so 30 million updates create 30 million dead tuples for `VACUUM`).
6. **Run it at a sensible time**, with a rollback plan and a person watching.
7. **Fix the cause**: add the constraint or code fix that stops the bad data recurring.

**Red flags**: A single `UPDATE` with no batching; no plan for verification or rollback; not considering
locks or replicas.

---

### Q14. A team asks you to pick PostgreSQL or MySQL for a new service. How do you decide?

**Short answer**: For most new general-purpose services, either works. Decide on the organisation's
operational expertise and existing tooling first, then on specific feature needs.

**Deeper explanation**: Arguments for PostgreSQL: richer SQL (window functions, CTEs, `FILTER`, partial
and expression indexes, `RETURNING`), strong standards compliance, extensibility (PostGIS, `pgvector`,
`citext`, many index types), transactional DDL, and strict type handling. Arguments for MySQL: very mature
replication tooling, large operational experience at web scale, simple read-replica setups, and teams that
already run it well. The managed-service landscape (Aurora, Cloud SQL, Azure Database) supports both.

The senior point is that the **operational** cost dominates: backups, upgrades, monitoring, on-call
knowledge and failure drills. A database the team already operates well beats a theoretically better one
nobody knows how to restore at 3 a.m. Make the decision explicit, write it down (an architecture decision
record), and revisit it only for concrete reasons.

---

## How to practise these

1. Answer each question out loud in under two minutes, then compare.
2. For each Level 2 question, write a query against ShopSphere that demonstrates the problem and the fix.
3. For Level 3, practise structuring the answer: requirements and risks first, then options, then a
   recommendation with explicit trade-offs.

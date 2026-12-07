# Exercise 2 - Functions, procedures and triggers: explanation

## 2.1: functions for business rules

`seller_payout` puts one rule ("a seller is paid for delivered orders, less their commission") in one
place, callable from SQL, reports and the application alike. Three declarations matter:

- **Language**: `LANGUAGE sql` for a single query. The planner can **inline** simple SQL functions
  into the calling query, so they cost nothing extra and can use indexes on the underlying columns.
  `LANGUAGE plpgsql` for logic with variables, branches, loops and error handling.
- **Volatility**: `IMMUTABLE` (same inputs, same result, forever; no table access), `STABLE` (reads
  tables, does not change them, same result within one statement), `VOLATILE` (the default; anything
  else, including `random()` and writes). The planner trusts the label. An `IMMUTABLE` function that
  actually reads a table can be pre-evaluated or used in an index and return stale answers forever. When
  unsure, leave it `VOLATILE` and accept the slower plans.
- **Edge cases**: an unknown seller returns `0`, not `NULL`, thanks to `COALESCE`. Decide such things
  deliberately, because every caller inherits them.

## 2.2: functions in queries cost per row

A function called in the select list or `WHERE` clause runs once per row. The inlined SQL function
was as fast as the bare expression; the PL/pgSQL one added call overhead (8 to 14 ms); the function that
ran a query per row was **ten times slower** (88 ms), because it hid 30,000 lookups behind an innocent
call, the N+1 problem of Week 06 moved inside the database. Pass data in (join once, hand the rate to
the function) rather than letting a scalar function fetch it per row.

Inlining has conditions: a single `SELECT`, `LANGUAGE sql`, not `SECURITY DEFINER`, no `SET` clause,
and a volatility no stricter than what the body really is. `EXPLAIN VERBOSE` shows whether it
happened: the function name disappears from the plan.

## 2.3: an audit trigger

The trigger records every insert, update and delete on `listings` with the old and new row as JSON, so
it works for any table without per-table code, and survives new columns. Design decisions:

- **`AFTER ... FOR EACH ROW`**: the row has passed every constraint, so failed changes are never
  audited; and the audit row is written in the **same transaction**, so a rolled-back change leaves no
  audit row either. The audit is exactly as atomic as the change.
- **Skip no-op updates**: `UPDATE ... SET price = price` changes nothing, so it writes nothing.
- **`SECURITY DEFINER` with a pinned `search_path`**: the application role can insert into
  `listings` but has no privilege on `audit_log`, so it cannot tamper with the trail (Exercise 3 grants
  accordingly). Any `SECURITY DEFINER` function must set `search_path`, or a caller who can create
  objects in a schema on their search path could make the function's unqualified names resolve to
  their own objects, running code with the owner's privileges.
- **Who changed it**: the database knows the database role, not the person. Applications usually
  connect as one role for everyone, so they pass the end user per transaction
  (`SET LOCAL app.user_id = '42'`) and the trigger records `current_setting('app.user_id', true)`.

Alternatives: the `pgaudit` extension for statement-level audit logging (who ran what) to the server
log; logical decoding and change data capture to stream every change to an external store; or
application-level event logging. Triggers are the simplest way to get row history that is guaranteed
consistent with the data.

## 2.4: BEFORE triggers

A `BEFORE` row trigger can change `NEW` before the row is written, at no extra write cost. Setting
`updated_at` is the classic use; normalising input (trimming, lower-casing an email) is another. The
`WHEN (OLD.* IS DISTINCT FROM NEW.*)` clause skips the function entirely for no-op updates.

## 2.5: triggers and bulk writes

Every row trigger runs once per row: the audit trigger made a 30,000-row update about **six times
slower** (85 ms to about 500 ms), and even a trigger that decided to do nothing tripled it. Statement
triggers with transition tables (`REFERENCING OLD TABLE ... NEW TABLE`) make one call per statement
and let the trigger work set-based. Here they were no faster, because writing 30,000 JSON audit rows is
the real cost; they shine when the trigger can do less work in bulk, such as updating one summary row
per seller instead of one per order.

Why triggers surprise people:

- **Invisible**: someone reading `UPDATE orders SET ...` in application code does not see the audit
  rows, the cascading updates, or the extra seconds. Document them, and list them in code review
  (`\dS+ table` shows them).
- **Cascades**: a trigger that updates another table can fire that table's triggers, and so on.
- **Bulk operations**: data fixes and migrations that touch millions of rows pay the per-row cost, and
  `COPY` fires row triggers too. `ALTER TABLE ... DISABLE TRIGGER` for a maintenance window disables it
  for **everyone**, and an audit gap is exactly what auditors look for.
- **Ordering**: several triggers on the same event fire in alphabetical order of their names.

Good uses: audit trails, `updated_at`, enforcing invariants that constraints cannot express (with care
about concurrency, Week 07), and keeping a denormalised summary in sync. Poor uses: business workflows
(sending emails, calling services), and anything a reader of the application code would need to know
about to understand what a statement does.

## 2.6: procedures and transaction control

A **function** always runs inside its caller's transaction: it cannot `COMMIT`. A **procedure**
(`CREATE PROCEDURE`, invoked with `CALL`) can commit and start new transactions, when it is called at
the top level. That is what long maintenance jobs need: archive 500 rows, commit, repeat. Each batch
holds its locks briefly, `VACUUM` can clean up between batches, and a failure loses only the current
batch, so the job can simply be re-run.

The restrictions all produce `invalid transaction termination`: a `CALL` inside an explicit
transaction block (or in a multi-statement string, which runs as one implicit transaction, as the
lab's Run button sends it), and procedures with `SECURITY DEFINER` or a `SET` clause. That last one
is why `archive_orders` has no `SET search_path` and qualifies every name instead.

## Business logic in the database: the trade-off

| In the database (functions, triggers, procedures) | In the application |
| --- | --- |
| Enforced for every client: apps, scripts, admin tools, data fixes | Enforced only where the code runs; a script can bypass it |
| Next to the data: no round trips for set-based work | Familiar languages, libraries, debuggers and test tools |
| Atomic with the data change (audit, invariants) | Easy to scale horizontally; the database is the hardest tier to scale |
| Harder to version, test, review and deploy (needs migrations) | Ordinary deployment and code review |
| Vendor-specific (PL/pgSQL, T-SQL, PL/SQL) | Portable |

A pragmatic rule: **invariants and data integrity in the database** (constraints first, then
triggers or functions where constraints cannot express the rule), **workflows and integrations in the
application**. Whatever lives in the database lives in version-controlled migrations with tests
(Week 05's pgTAP-style checks), never only in someone's psql history.

## Common mistakes

- Labelling a function `IMMUTABLE` because "it always returns the same thing", when it reads a table.
- A scalar function that runs a query, called once per row of a large result.
- `SECURITY DEFINER` without `SET search_path`, or with `EXECUTE` left granted to `PUBLIC`
  (the default for new functions; Exercise 3 revokes it).
- Triggers that call external services, or that nobody on the team knows exist.
- One giant `DELETE` of millions of rows instead of committed batches.

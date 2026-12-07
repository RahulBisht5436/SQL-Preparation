# Exercise 3 - Roles, least privilege and SQL injection: explanation

## 3.1 and 3.2: know who can do what

In PostgreSQL, users and groups are both **roles**. A role with `LOGIN` can connect; a role without it
is a group that others are granted membership of. Privileges are granted to roles, and members inherit
them (`INHERIT`, the default) or can switch to them with `SET ROLE`. A security review starts with two
catalog questions: who can log in and who is a superuser (3.1), and who can touch each table (3.2).

`has_table_privilege` is the reliable way to ask, because it accounts for grants to `PUBLIC` and
through role membership. In production, run such an audit regularly and diff it: a new `GRANT ALL`
in a migration should be noticed.

## 3.3: least privilege for the application

The application role gets **exactly** what the code needs, at the narrowest level PostgreSQL offers:

- **Schema `USAGE`** is needed to reach anything in the schema; `CREATE` on it is not granted, so the
  app cannot create tables (or functions that might shadow others).
- **Table privileges** per operation: `SELECT` and `INSERT` on orders, no `DELETE` anywhere.
- **Column privileges**: `UPDATE (status)` on orders means a bug or an attacker cannot rewrite an
  order's amount; `SELECT` on three columns of `sellers` keeps bank details out of reach. Note
  that `SELECT *` then fails, so the code must name its columns, which is a good habit anyway.

The app does **not** own the tables. The owner can drop, alter and grant; migrations run as an owner
or a dedicated migration role, and the running application uses a role that cannot change the schema.
If the app is compromised (SQL injection, a stolen connection string), the damage is limited to what
its role can do.

## 3.4: the analyst sees reporting views, not tables

Analysts need aggregates, not phone numbers. Putting reporting views in their own schema
(`mkt_reporting`) and granting only `USAGE` on that schema plus `SELECT` on the views gives a clear
boundary: the analyst could not even name a table in `mkt` (`permission denied for schema mkt`).
The view works because a view accesses its base tables with the **view owner's** privileges.

That same rule is a trap with row-level security (Exercise 4): a view owned by a role that bypasses
RLS shows every row. `security_invoker = true` (PostgreSQL 15+) makes a view use the caller's
privileges and policies instead.

Column-level grants (`GRANT SELECT (city, ...) ON customers`) are an alternative to views for hiding
columns. Views are more flexible (masking, aggregation, renaming) and easier to review.

## 3.5: default privileges

`GRANT ... ON ALL TABLES IN SCHEMA` affects only tables that exist now. Objects created later get their
creator's **default privileges**, set with `ALTER DEFAULT PRIVILEGES`. Two lessons:

- Default privileges apply to objects created **by a given role** (the one running the command, or the
  one named with `FOR ROLE`). If migrations run as a different role from the one that set the defaults,
  nothing happens. Set them for the role that runs migrations.
- PostgreSQL grants `EXECUTE` on new functions (and `USAGE` on new types) to `PUBLIC`. A per-schema
  `ALTER DEFAULT PRIVILEGES IN SCHEMA ... REVOKE ... FROM PUBLIC` silently does nothing, because
  per-schema defaults can only add to the global ones. The global form works. Since PostgreSQL 15,
  `CREATE` on the `public` schema is no longer granted to everyone; older databases should revoke it.

## 3.6: SQL injection

The unsafe function concatenated input into the SQL text, so the input became code. Two classic
attacks worked:

- **UNION exfiltration**: close the string literal, append `UNION ALL SELECT ...` with matching
  columns, and comment out the rest. Every seller's bank account came back as search results.
- **Stacked statements**: in a plain `EXECUTE`, a `;` starts a second statement. The demo redirected a
  seller's payouts to an attacker's account, which is fraud, not just a leak.

`SECURITY DEFINER` made it worse: the function runs with its owner's privileges, so the attacker reads
and writes what the owner can, not what the analyst can. The same applies in application code: the
injected SQL runs with the application role's privileges, which is why 3.3 matters.

The defences, in order of importance:

1. **Parameters, not concatenation.** In application code, use the driver's placeholders (`$1`, `?`,
   `%s` passed separately); in PL/pgSQL, `EXECUTE ... USING`. The value travels separately from the
   SQL and can never change its structure. ORMs do this for you, until someone uses a raw-SQL escape
   hatch with string formatting.
2. **Identifiers from an allowlist.** Table names, column names and sort directions cannot be
   parameters. Check them against a fixed list, then quote them with `format('%I')` (or
   `quote_ident`). `%L` / `quote_literal` exist for literals, but `USING` is better.
3. **Least privilege**, so a successful injection can do little.
4. **Escaping LIKE wildcards** is a correctness issue rather than injection: without it, a search for
   `%` matches every row.
5. **Static SQL when possible.** Dynamic SQL was only needed for the sort column; a `CASE` in
   `ORDER BY` or one static query per sort order avoids it entirely.

Stored procedures do not prevent injection by themselves: this one was a stored procedure. What
prevents it is never letting data become code.

## 3.7: function privileges and SECURITY DEFINER hygiene

A `SECURITY DEFINER` function is a deliberate privilege escalation, like `sudo`. Treat each one as
security-critical code:

- `SET search_path = pg_catalog, pg_temp` (or a fixed list of trusted schemas), so unqualified names
  cannot resolve to objects a caller created.
- `REVOKE EXECUTE ... FROM PUBLIC`, then grant to the roles that need it.
- Owned by a role with no more privileges than the function needs, not a superuser.
- Small, reviewed, tested; no dynamic SQL built from input.

The final query of the solution lists every `SECURITY DEFINER` function that `PUBLIC` can run or that
does not pin its `search_path`; it belongs in a periodic security check.

## Secrets and connections

The database is only as safe as the credentials that reach it:

- **No passwords in code or repositories.** Read them from the environment or a secrets manager (AWS
  Secrets Manager, HashiCorp Vault, Azure Key Vault), and rotate them. Managed databases support
  short-lived IAM tokens instead of passwords.
- **`scram-sha-256`** password authentication (the default since PostgreSQL 14), and `pg_hba.conf`
  rules that allow only the application network and require TLS (`hostssl`).
- **Encrypt in transit** (TLS, `sslmode=verify-full` on clients) and at rest (disk or managed-service
  encryption). For a few highly sensitive columns, application-side encryption keeps the key out of
  the database entirely; `pgcrypto` encrypts in SQL, but the key then passes through the server and
  may appear in logs.
- **Log carefully**: `log_statement = 'all'` writes every literal, including personal data, to the log.
  Parameterised queries keep values out of statement text in most logs.

## Common mistakes

- The application connecting as the table owner, or as `postgres`.
- `GRANT ALL ON ALL TABLES` to make a permission error go away.
- Forgetting that `PUBLIC` can execute every new function.
- Per-schema default privileges that revoke from `PUBLIC` (they do nothing).
- Concatenating input into SQL "because it is an internal tool".
- Views for reporting, owned by a role that bypasses row-level security.

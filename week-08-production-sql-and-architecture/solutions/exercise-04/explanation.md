# Exercise 4 - Row-level security: explanation

## 4.1: the predicate behind a hierarchical rule

"A manager sees their team's orders" is a recursive question: the team is the manager plus everyone
whose manager is in the team. The recursive CTE (Week 04) computes it; Karan's team is four people
across two levels, and they handled 21 orders. As an RLS policy, the same idea becomes
`USING (employee_id IN (SELECT ... recursive team of current user ...))`, usually backed by a
precomputed closure table or `ltree` path so the policy does not run a recursive query per row.

## 4.2: multi-tenancy with row-level security

Three common designs for a marketplace, a SaaS product or any multi-tenant system:

| Design | Isolation | Cost |
| --- | --- | --- |
| A database (or cluster) per tenant | Strongest; easy per-tenant backup and deletion | Expensive, hard to run thousands of; cross-tenant reporting is painful |
| A schema per tenant | Good; per-tenant restore possible | Migrations run N times; catalog bloat beyond a few thousand schemas |
| Shared tables with a `tenant_id` column | Weakest by default: one missing `WHERE` leaks data | Cheapest and simplest to operate; scales to millions of tenants |

Row-level security makes the shared-table design safe by putting the tenant filter **in the database**:
every query on `mkt.orders` by `shop_app` gets `AND seller_id = <current tenant>` added, whether or not
the developer remembered it. The application authenticates the seller, then sets the tenant for the
transaction, and the policy does the rest.

Fail-closed details:

- `current_setting('app.seller_id', true)`: the `true` means "return NULL if unset" rather than raise
  an error. `seller_id = NULL` is never true, so no tenant means no rows.
- `NULLIF(..., '')`: once a custom setting has been set in a session, `RESET` (and the end of a
  `SET LOCAL` transaction) leave it as an **empty string**, not NULL. Without `NULLIF`, the next
  query fails with `invalid input syntax for type integer: ""`. Still closed, but a confusing outage.
- A row the policy hides is simply not there: `UPDATE` of seller 1's order reported `UPDATE 0`, not an
  error, so the application cannot even probe for other tenants' ids.

## 4.3: USING and WITH CHECK

`USING` filters the rows a command can see (and therefore update or delete); `WITH CHECK` validates new
and updated rows. Without `WITH CHECK`, PostgreSQL applies the `USING` expression to new rows too,
which is why both bad writes already failed in 4.2; writing it out documents the intent. They can
differ: a support role might read all tenants (`USING (true)`) but write none (no `INSERT`/`UPDATE`
policy for that role). Policies can be per command (`FOR SELECT`, `FOR INSERT`...) and per role, and
several permissive policies are combined with `OR`; `AS RESTRICTIVE` policies are combined with `AND`.

## 4.4: who bypasses RLS

Superusers, roles with `BYPASSRLS`, and the **table owner** are not subject to policies, unless the
table has `FORCE ROW LEVEL SECURITY` (which subjects the owner too; superusers and `BYPASSRLS` still
bypass). With `FORCE` and no policy for the owner, the owner saw 0 rows. In production:

- The application role is never the owner (Exercise 3), so policies always apply to it.
- Use `FORCE` if the owner role is ever used by application code or ad-hoc scripts.
- Maintenance and reporting jobs that need every row use a dedicated `BYPASSRLS` role, whose use is
  audited.

## 4.5: the leaky view

A view reads its base tables with its owner's privileges, and the owner here bypasses RLS, so
`daily_sales` showed every seller's revenue to seller 2. This is the most common RLS hole in real
systems: someone adds a convenient view, grants it to the app, and isolation is gone.
`ALTER VIEW ... SET (security_invoker = true)` (PostgreSQL 15+) makes the view use the **caller's**
privileges and policies. Before PostgreSQL 15, the workaround was owning the view by a role subject to
RLS. `SECURITY DEFINER` functions have the same property and need the same care.

## 4.6: the tenant setting and connection pools

A session-level `SET app.seller_id` survives on the connection after the request ends. With any
connection pool, the next request, perhaps another seller's, inherits it. Always set the tenant with
`SET LOCAL` or `set_config(name, value, true)` inside the request's transaction. `set_config` also
takes the value as a parameter, so the application never concatenates it into SQL.

RLS defends against **bugs** (a forgotten `WHERE`), not against an attacker who can run arbitrary SQL
as the application role: such an attacker could call `set_config` with another tenant's id. Stronger
schemes sign the tenant claim (for example, the policy verifies a JWT claim set by a trusted
connection layer, as Supabase and PostgREST do) or use a role per tenant. Parameterised queries
remain the first line of defence.

## 4.7: performance

The policy is a predicate like any other, so the rules of Week 06 apply: an index that starts with the
tenant column turned a 284-buffer scan into a 4-buffer index scan. For RLS on large tables:

- Lead indexes with the tenant column for tenant-scoped queries.
- Keep policy expressions simple and non-volatile. `current_setting` is `STABLE`, evaluated once per
  query, so it can be used as an index condition, as the plan shows.
- Functions called in policies should be marked `LEAKPROOF` only if they truly cannot reveal their
  arguments (through errors, for example); otherwise the planner must evaluate the policy before user
  predicates, which can prevent index use. Built-in comparison operators are leakproof.
- Very large tenants can be moved to their own partitions (`PARTITION BY LIST (seller_id)`) or their
  own databases later; the shared-table design does not prevent that.

## Common mistakes

- Enabling RLS and testing it as the table owner, who bypasses it.
- `SET app.tenant_id` at session level behind a connection pool.
- `current_setting('app.tenant_id')` without the `true` argument and `NULLIF`.
- Views over RLS tables without `security_invoker`.
- No index on the tenant column.
- Treating RLS as authentication. It is authorisation of rows, applied to whoever the session claims to
  be.

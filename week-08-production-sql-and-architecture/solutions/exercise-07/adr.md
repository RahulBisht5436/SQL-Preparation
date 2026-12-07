# ADR 001: Data architecture for the marketplace order database

- **Status:** Accepted (capstone reference answer)
- **Scope:** schema `market`, built by [capstone.sql](capstone.sql), verified by [checks.sql](checks.sql)

## Context

A marketplace where many sellers sell to many customers. Requirements, in the business's words:

1. A seller must never see or change another seller's orders, listings or requests.
2. A customer must never be charged twice when the mobile app retries a request.
3. Stock must never go negative, under any concurrency.
4. Orders are kept for 24 months online, then archived; deleting old orders must not disturb
   live traffic.
5. Sellers get a fast dashboard; internal analysts get cross-seller reporting without touching the
   live tables.
6. Payout bank details and customer contact data are visible only to the services that need them.
7. Every price change can be traced to who made it, for disputes.

Expected scale for the design: tens of thousands of sellers, about 1 million orders a day at peak,
one PostgreSQL primary with read replicas.

## Decision 1: partition orders by month on `created_at`

**Options:** no partitioning, with an index on `created_at` / range by month / hash by seller.

**Decision:** range partitions per month, created three months ahead by
`market.ensure_partitions()`, which a scheduler runs daily. No default partition.

**Why:** retention (requirement 4) becomes `DETACH PARTITION CONCURRENTLY` plus `DROP`, which removes
files instead of deleting rows (Exercise 5: about 6 times less WAL and no vacuum debt, with the gap
growing with size). Most queries are recent and time-bounded, and prune to one or two partitions.
Hash by seller would spread load but makes retention a `DELETE` again.

**Consequences:**

- The primary key is `(order_id, created_at)`; `order_id` is unique because it comes from one identity
  sequence, not because an index enforces it. Foreign keys to orders must carry `created_at` too.
- Queries without a time condition visit every partition (customer history in 7.4: 39 index probes).
  Application queries must be time-bounded; this is part of code review.
- No default partition: if the job stops, inserts fail loudly in the fourth month rather than filling
  a default partition that later blocks `CREATE PARTITION` (Exercise 5.5) and `DETACH CONCURRENTLY`.
  An alert fires when fewer than two future partitions exist.
- Not chosen yet: `pg_partman`. The function is 20 lines; adopt the extension if partition management
  grows (sub-partitions, retention automation).

## Decision 2: shared tables with row-level security for tenant isolation

**Options:** database per seller / schema per seller / shared tables with `seller_id`.

**Decision:** shared tables, `ENABLE ROW LEVEL SECURITY` with a `seller_isolation` policy (`USING` and
`WITH CHECK`) on `listings`, `orders` and `order_requests`. The application sets the tenant per
transaction with `set_config('app.seller_id', $1, true)`.

**Why:** tens of thousands of tenants rule out a database or schema each (migrations run N times,
catalog bloat). RLS puts the tenant filter in the database, so a forgotten `WHERE` cannot leak data
(requirement 1).

**Consequences and safeguards:**

- The policy fails closed: no tenant set (or an empty one, `NULLIF`) means no rows.
- The application role `shop_app` owns nothing (owners bypass RLS) and has no grants on partitions:
  reading a partition directly would bypass the parent's policies.
- Column grants enforce requirement 6: `shop_app` cannot read `payout_iban` or customer emails;
  `shop_analyst` cannot read live orders or customers at all.
- RLS guards against bugs, not against an attacker running arbitrary SQL as `shop_app` (who could call
  `set_config`). SQL injection is prevented separately: parameterised queries only (Exercise 3).
- Every tenant-scoped index leads with `seller_id`, so the policy predicate is an index condition
  (7.4: 14 buffers for a seller's month).
- Very large sellers can later move to their own partitions or databases.

## Decision 3: idempotency keys in a dedicated, unpartitioned table

**Options:** unique constraint on orders / dedicated requests table / application-level cache (Redis).

**Decision:** `market.order_requests`, primary key `(seller_id, idempotency_key)`, written first in
the same transaction as the order by `market.place_order`.

**Why:** a unique constraint on the partitioned `orders` table would have to include `created_at`,
and a retry has a different timestamp, so it could not detect duplicates. The primary key on the
requests table serialises concurrent retries: the second insert waits for the first transaction, then
reads its outcome. A cache outside the database cannot be updated in the same transaction as the
order.

**Consequences:**

- A retry returns the original outcome, including `out_of_stock`; a reused key with different
  parameters is rejected, like Stripe's API does.
- Stock is decremented with one conditional `UPDATE ... WHERE stock >= qty`, plus a `CHECK (stock >= 0)`
  as the last line of defence (requirement 3). Load test: 4,000 concurrent attempts, 500 in stock,
  exactly 500 orders, 0 failures.
- The requests table grows with traffic; a daily job deletes keys older than 7 days.

## Decision 4: reporting from a materialized star schema

**Options:** analysts query live tables / a read replica / materialized views / a separate warehouse.

**Decision:** for now, `market.fact_daily_sales` (materialized view, unique index, refreshed
`CONCURRENTLY` every 15 minutes) with `dim_date` and `dim_seller`, granted to `shop_analyst` only.

**Why:** dashboards read a small pre-aggregated table instead of scanning orders, and analysts cannot
reach live tables (requirement 5). `CONCURRENTLY` keeps the fact readable during refreshes.

**Consequences:**

- Data is up to 15 minutes old; the freshness is shown on dashboards.
- The materialized view contains every seller and is not subject to RLS, so it must never be granted
  to `shop_app`.
- Each refresh recomputes everything. When that becomes too slow, move to incremental aggregation
  (a summary table updated per day partition) or a columnar warehouse fed by logical replication or
  change data capture.

## Decision 5: audit price changes with a trigger

**Decision:** an `AFTER UPDATE OF price` row trigger with a `WHEN (OLD.price IS DISTINCT FROM NEW.price)`
condition writes to `market.price_history`. The trigger function is `SECURITY DEFINER` with a pinned
`search_path`, so the application writes audit rows without being able to read or alter them.

**Why:** triggers cannot be bypassed by any code path that updates the table (requirement 7). Stock
changes are not audited: they happen on every order and can be reconstructed from orders.

**Consequences:** each audited update costs one extra insert (Exercise 2 measured row triggers at
several times the cost of a plain update, so audit only what matters). `changed_by` is the database
session user; the end user's identity must also be passed in a setting if the application uses a
shared role.

## Operations

| Job | Frequency | Failure means |
| --- | --- | --- |
| `market.ensure_partitions(...)` | Daily | Inserts fail in about three months: alert at fewer than two future partitions |
| `REFRESH MATERIALIZED VIEW CONCURRENTLY market.fact_daily_sales` | Every 15 minutes | Stale dashboards: alert on age |
| Delete `order_requests` older than 7 days | Daily | Table growth only |
| Detach, archive and drop partitions older than 24 months | Monthly | Disk growth only |
| Physical backup with WAL archiving, plus a restore drill | Continuous, drill monthly | Unrecoverable data: page someone |

## Rejected for now, revisit when

- **Citus or another sharding layer:** when one primary can no longer take the write load.
- **A global unique index on `order_id`:** PostgreSQL has none; not needed while ids come from one sequence.
- **Event sourcing for orders:** when the business needs the full history of every order state change.

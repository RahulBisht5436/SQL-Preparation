# Exercise 7 - Capstone: explanation

The capstone combines the whole course into one schema. The point is not any single feature but how
they interact: partitioning changes what a primary key can enforce, which moves idempotency into its own
table; row-level security changes which indexes are useful; reporting has to be kept away from the
tables that RLS protects. The decisions are written up in [adr.md](adr.md).

## 7.1: the executive summary query

Three traps, all of which give a plausible-looking but wrong total:

- **The category tree.** Products sit in subcategories; the report wants top-level categories. A
  recursive CTE (Week 04) maps every category to its root, whatever the depth.
- **The product without a category.** An inner join drops Smart Watch Fit's 388.05 silently. The
  `LEFT JOIN` plus `'Uncategorised'` keeps it, and the grand total then matches the sum of all
  delivered and shipped lines. Reconcile a report's total with an independent query before anyone
  uses it.
- **Subtotal NULLs.** `ROLLUP` marks subtotal rows with NULL; `GROUPING(category) = 1` labels the grand
  total without confusing it with a real NULL category (Week 05).

## How the pieces fit

| Requirement | Mechanism | Proven by |
| --- | --- | --- |
| Seller isolation | RLS policies on the parent tables; no grants on partitions; app role owns nothing | `checks.sql`: own rows only, no rows without tenant, foreign inserts rejected, partitions unreadable |
| No double charge on retry | `order_requests` primary key, written first in the order transaction | `checks.sql` replay test; load test: 1,779 replays, 0 duplicates |
| No oversell | Conditional `UPDATE ... WHERE stock >= qty` and `CHECK (stock >= 0)` | Load test: 500 in stock, exactly 500 orders, stock 0 |
| Cheap retention | Monthly partitions, detach and drop | Exercise 5 measurements |
| Sensitive data | Column grants; analyst sees only the star schema | `checks.sql`: payout IBAN, customers, audit table all denied |
| Traceable prices | `SECURITY DEFINER` trigger with pinned `search_path` | `checks.sql`: audit row with session user and tenant |
| Fast dashboards | Tenant-leading covering index; pruning | 7.4: one partition, index-only scan, 14 buffers |

## Why `place_order` is shaped the way it is

```text
1. validate input                          -> errors for bad input (the client must fix the request)
2. INSERT request ... ON CONFLICT DO NOTHING
   2a. conflict: return the stored outcome  -> a retry, or a concurrent duplicate that waited for us
3. UPDATE listing SET stock = stock - qty WHERE stock >= qty
   3a. no row: outcome out_of_stock         -> a business result, stored and replayed, not an error
4. INSERT order
5. store the outcome on the request row
```

- **Order of locks.** Every call takes the request row first, then the listing row. With one order of
  acquisition there is no cycle, so no deadlocks between calls (Week 07).
- **Concurrent duplicates.** Two calls with the same key: the second `INSERT ... ON CONFLICT` waits for
  the first transaction. If it commits, the second sees the conflict and returns the stored result. If
  the first rolls back, the second proceeds as the original. Either way there is exactly one outcome
  per key.
- **Outcomes versus errors.** "Out of stock" is a normal result that a retry must reproduce, so it is
  returned and stored. Invalid input and a reused key with different parameters are errors: nothing is
  stored, and a corrected request can use a new key.
- **`SECURITY INVOKER`.** The function runs with the caller's rights, so RLS still applies inside it:
  selling another seller's listing finds no row. The explicit `seller_id = v_seller` repeats the rule
  so the function is also correct when called by the owner, who bypasses RLS.
- **Transactions.** The function does not commit; the caller's transaction wraps the request row, the
  stock change and the order, so they succeed or fail together.

## The trade-offs the evidence exposed

The `EXPLAIN` output in 7.4 is the honest part of the capstone:

- The seller dashboard is ideal: pruned to one partition, the RLS predicate used as an index condition,
  index-only, 14 buffers.
- Customer order history scans every partition and applies the tenant check only as a filter. Two
  fixes: time-bound the query, and an index that leads with `seller_id`. In this lab, 27 of the 39
  partitions are empty future months (the synthetic data ends in 2024), which inflates planning time.
  A real system has only three empty partitions.
- The analyst query scans the whole fact table because its filter is on the dimension. Adding the
  date range on the fact's own key, or partitioning the fact, fixes it when it matters.

None of these is a reason to abandon the design; they are the costs written in the ADR, now measured.

## Testing a database design

`checks.sql` is the template for testing database behaviour, not just queries:

- **Assertions, not eyeballing.** Each `ASSERT` states an invariant; the script stops at the first
  failure and names it. A deliberately broken policy (`USING (true)`) made the isolation check fail,
  which proves the check can fail.
- **Test as the real roles.** Isolation tested as the owner proves nothing, because the owner bypasses
  RLS. The checks switch to `shop_app` and `shop_analyst`.
- **Negative tests.** Half the checks assert that something is impossible: foreign writes, direct
  partition reads, reading payout data, reusing a key.
- **Rolled back.** The whole script runs in one transaction that is rolled back, so it is safe to run
  in CI against a fresh build, or against staging.
- **Concurrency needs load.** Idempotency and oversell bugs only appear under concurrent traffic: the
  pgbench test is part of the verification, not an optional extra.

In a real project these run in CI on every migration: build the schema from scratch, run the checks,
run a short load test, and fail the pipeline on any assertion.

## What a reviewer would ask next

- **Migrations:** how is `market` changed without downtime? Expand and contract (Week 06):
  add nullable columns, backfill in batches, add constraints `NOT VALID` then `VALIDATE`, create indexes
  `CONCURRENTLY`.
- **Connection pooling:** with PgBouncer in transaction mode, session state is lost between
  transactions; the per-transaction `set_config(..., true)` design already works with it.
- **Replicas:** dashboards could read from a replica; the reporting role and RLS behave the same there.
- **Disaster recovery:** RPO and RTO targets, physical backups with WAL archiving, and a monthly
  restore drill using the Exercise 6 fingerprints.
- **Observability:** `pg_stat_statements` top queries per release, partition count ahead, refresh
  age, idempotency table size, replication lag.

# Exercise 6 - Explanation

The planner does not know your data. It knows the **statistics** that `ANALYZE` collected from a sample
of it, and from them it estimates how many rows each step will produce. Every choice it makes (index
or scan, nested loop or hash join, how much memory, whether to go parallel) follows from those
estimates. When a plan is bad, the first question is: **where does the estimate first diverge from
the actual?**

## What ANALYZE collects

Per column, stored in `pg_statistic` and shown in `pg_stats`:

- `null_frac` and `n_distinct` (negative means a fraction of the rows, such as `-1` for unique).
- `most_common_vals` and `most_common_freqs`: the MCV list, up to `default_statistics_target` (100)
  entries.
- `histogram_bounds`: equal-population buckets of the remaining values, for range estimates.
- `correlation`: how closely physical order follows logical order (Exercise 3's BRIN).

`ANALYZE` reads a sample of `300 x statistics_target` rows (30,000 by default), whatever the table size.
Autovacuum runs it after 10% of a table's rows change (plus 50).

## 6.1: correlated columns

To estimate `city = 'London' AND country = 'UK'`, the planner multiplies the two selectivities, which
assumes the columns are **independent**: 4.7% of customers are in London, 9.1% in the UK, so 0.43%, or
about 412 rows. But every London customer is in the UK; the truth is 4,687, more than 10x more.
`GROUP BY city, country` is estimated at 12 x 4 = 48 groups; there are 12.

**Extended statistics** describe several columns together:

```sql
CREATE STATISTICS perf.customers_city_country (dependencies, ndistinct) ON city, country FROM perf.customers;
ANALYZE perf.customers;
```

- `dependencies`: "city determines country" with degree 1.0 (`"5 => 6": 1.000000`, where 5 and 6 are
  column numbers). The reverse is 0.04: knowing the country says little about the city.
- `ndistinct`: 12 distinct `(city, country)` pairs.
- `mcv` (not used here): the most common combinations, for correlations that are not strict
  dependencies.

| | Before | After | Actual |
| --- | --- | --- | --- |
| London and UK | 412 | 4,847 | 4,687 |
| Groups of (city, country) | 48 | 12 | 12 |
| Join London customers to their orders | 2,424 rows | 28,512 rows | ~46,000 rows |

The join keeps the same plan here (a nested loop into Exercise 3's covering index, which is the right
plan for a few thousand customers either way), so its time barely changes once the cache is warm; the
first run is usually slower only because it reads pages from disk. The value is in the estimate that
feeds everything above the join: on bigger data, or with more joins stacked on top, a 10x
underestimate is how you get a nested loop over 100,000 rows that should have been a hash join, or a
hash table sized for 400 rows that spills to disk.

Extended statistics are only collected by `ANALYZE`, and only help with equality conditions and
`GROUP BY` on the listed columns. Create them where you find a misestimate, not on every column pair.

## 6.2: skew and the MCV list

`customer_id = 1` is estimated at about 21,000 rows (actual 21,581) because customer 1 is in the MCV
list with frequency 0.021. `customer_id = 50000` is not in the list, so it gets the leftover frequency
spread evenly over the other values: about 20 rows (actual 6).

`n_distinct` is estimated from the sample: about 43,000, against about 99,000 real customers. Estimating
the number of distinct values from a sample is hard, and with skewed data the estimate is usually
low. Raising the statistics target for the column (`ALTER TABLE ... ALTER COLUMN customer_id SET
STATISTICS 1000`) samples 300,000 rows and keeps 1,000 MCV entries: `n_distinct` rose to about 86,000.
The cost is a slower `ANALYZE` and slightly slower planning. When you know the true value, you can set
it: `ALTER TABLE ... ALTER COLUMN ... SET (n_distinct = 100000)`.

**Why skew matters for prepared statements**: a generic plan (used after 5 executions of a prepared
statement, if it is not much worse) is made without knowing the parameter. A plan chosen for "about 20
rows" runs for customer 1 too. `plan_cache_mode = force_custom_plan` is the escape hatch for queries
whose best plan depends on the value.

## 6.3: stale statistics

Inserting 200,000 pending orders changes the data instantly; the statistics still say 0.5% of orders
are pending. Note that the planner does scale estimates to the table's **current size** (it checks the
number of pages on disk), but uses the **old fractions**: about 4,700 rows estimated for the join, 210,000
actual.

Sized for a few thousand rows, the planner chooses a **nested loop**: one index probe into
`order_items` per pending order, 205,041 probes. After `ANALYZE` it estimates about 155,000 and chooses a
**parallel hash join** over a sequential scan of `order_items`.

Then the surprise: on the lab, the stale plan is usually a little **faster** (about 105-115 ms against
135-150 ms). Everything is cached, and 205,041 probes into cached pages are cheap. This is worth
understanding rather than hiding:

- The planner's costs assume pages may come from disk (`random_page_cost = 4` against
  `seq_page_cost = 1`). On a laptop with everything in memory, random access is nearly free.
- In production, with tables larger than memory or a cold cache after a restart, those probes are
  random reads, and the nested loop's cost grows with every row the estimate missed. The hash join's
  cost is bounded: two sequential scans.
- **Accurate estimates make plans predictable, not every query faster.** A plan that is fast by luck
  becomes the 3 a.m. incident when the data grows.

If your storage is SSD and the working set mostly fits in memory, lowering `random_page_cost` (to
1.1-2) makes the cost model match reality. That is a server-level decision, made with measurements.

**The fix for stale statistics is operational**: run `ANALYZE` after every bulk load, restore or large
migration, instead of waiting for autovacuum. For tables that change quickly, lower the threshold per
table: `ALTER TABLE ... SET (autovacuum_analyze_scale_factor = 0.02)`.

## The ROLLBACK trap

`ANALYZE` inside a transaction writes statistics to `pg_statistic`, which `ROLLBACK` undoes, but it
also writes the table's page and row counts (`relpages`, `reltuples`) to `pg_class` **in place**,
which `ROLLBACK` does not undo. After 6.3 the planner works with a row count that includes rows that
no longer exist, until the next `ANALYZE`. Hence the `ANALYZE` after the rollback in the solution. The rolled-back rows also leave
dead index entries behind (Exercise 7.5).

## Diagnosing a misestimate

- Read the plan bottom-up and find the **lowest node** where estimated and actual rows differ by 10x or
  more. Everything above it inherits the error.
- Check `pg_stats` for the columns involved: is the value in the MCV list? Is `n_distinct` sensible?
- Check `pg_stat_user_tables.last_analyze`, `last_autoanalyze` and `n_mod_since_analyze`: are the
  statistics stale?
- Correlated predicates: extended statistics. Skew: a higher statistics target. Functions in `WHERE`:
  an expression index, which gets its own statistics.

## Common mistakes

- Reaching for query hints (PostgreSQL has none built in) or disabling plan types
  (`SET enable_nestloop = off`) in production instead of fixing the statistics.
- Not running `ANALYZE` after a bulk load.
- Judging a plan only by its time on a warm laptop.
- Adding extended statistics without running `ANALYZE` afterwards.

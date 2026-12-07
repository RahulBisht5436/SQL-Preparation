# Exercise 1 - Explanation

Before adding an index, find out what you already have. Every index speeds up some reads and slows
down every write, so an index review starts from the catalog, not from intuition.

## 1.1 Every index in `public`

`pg_indexes` is a convenience view: one row per index with its full `CREATE INDEX` statement. On a
fresh database ShopSphere has 21:

- **One per primary key** and **one per unique constraint**. PostgreSQL enforces both with a unique
  B-tree index; you cannot have the constraint without the index.
- **Seven `idx_*` indexes** that the schema script creates on foreign-key columns.

`indexdef` tells you the method (`btree` almost everywhere) and the column list, which is all you need
to judge whether a query can use it.

## 1.2 Foreign keys without an index

A foreign key needs an index on the **referenced** side (the parent's primary key or unique key), and
PostgreSQL requires it. It does **not** create one on the **referencing** side. Without it:

- **Deleting or re-keying a parent row** must check that no child refers to it: a sequential scan of
  the child table, once per deleted parent row, while holding a lock. Deleting 1,000 products from a
  table referenced by 2 million order lines is 1,000 full scans.
- **Joins from parent to child** ("this customer's orders") cannot use an index.
- `ON DELETE CASCADE` has the same cost, multiplied by the levels of the cascade.

The query joins `pg_constraint` (`contype = 'f'`, `conkey` = the constrained columns) to `pg_index` and
keeps foreign keys for which **no** index has that column first (`indkey[0]`). An index on `(a, b)`
serves lookups on `a`, so it counts; an index on `(b, a)` does not.

The two hits are both **self-references**: `categories.parent_category_id` and
`customers.referred_by_customer_id`. They are tiny tables in ShopSphere, but a recursive query over a
category tree probes the child column at every level, so on a real catalogue they need an index too.

Limitation: the query handles single-column foreign keys (all that ShopSphere has). For a composite
key, compare the leading `array_length(conkey, 1)` entries of `indkey` with `conkey`.

## 1.3 Indexes that exist only for speed

An index that backs a primary-key, unique or exclusion constraint enforces a rule; you keep it even if
nothing ever reads through it. Every other index exists for performance, and each one must justify its
cost on every `INSERT`, on every `UPDATE` of its columns, in vacuum work, in memory and in backups. On a
fresh database these are the seven `idx_*` foreign-key indexes. Exercise 7 builds the same review for
`perf`, with usage counts.

`pg_constraint.conindid` is the index that implements a constraint, which is the reliable link; index
names are only a convention.

## 1.4 The perf dataset

- **Size**: `orders` is about 8,300 pages of 8 kB (65 MB), `order_items` about 16,000 (125 MB). A
  sequential scan reads all of them, which is why "6 rows took 15 ms" in Exercise 2.
- **Indexes**: only the primary keys and the unique email. `order_items.order_id` is served by the
  primary key `(order_id, line_no)` because it is the first column. `orders.customer_id` and
  `order_items.product_id` have no index: the gaps Exercise 3 fills.
- **Skew**: 89% of orders are `delivered` and 0.5% `pending`; customer 1 has about 21,600 orders while
  customer 50000 has 6. A real workload is never uniform, and the planner's statistics (Exercise 6)
  exist to capture exactly this.
- `reltuples` is an **estimate** maintained by `VACUUM` and `ANALYZE`, not a count. It is what the
  planner believes, which is why it is worth looking at.

## Common mistakes

- Assuming a foreign key creates an index (it does in MySQL's InnoDB, not in PostgreSQL).
- Matching indexes by name (`LIKE 'idx_%'`) instead of by catalog relationships.
- Treating an index on `(b, a)` as covering a foreign key on `a`.

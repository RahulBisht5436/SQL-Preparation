# Week 05 Interview Questions

Answer out loud before opening each answer. Level 1 questions come up in almost every SQL interview;
Level 3 questions are what senior and staff candidates are expected to reason through, usually as an
open discussion rather than a single correct answer.

---

## Level 1 - Fundamentals

**1. Explain 1NF, 2NF and 3NF with an example.**

<details><summary>Answer</summary>

Start from one wide `orders_flat` table: `(order_id, product_id, order_date, customer_name,
customer_city, product_name, quantity)`, key `(order_id, product_id)`.

- **1NF**: atomic values, no repeating groups. A `phones = 'a; b'` column, or `item1`, `item2`
  columns, violate it.
- **2NF**: no partial dependencies. `order_date` depends on `order_id` alone, `product_name` on
  `product_id` alone, so split out `orders` and `products`.
- **3NF**: no transitive dependencies. In `orders (order_id, customer_id, customer_city)`,
  `customer_city` depends on the customer, not the order, so move it to `customers`.

The result: each fact is stored once, so it can only be updated in one place.
</details>

**2. What are the update, insert and delete anomalies?**

<details><summary>Answer</summary>

Update: a fact stored in many rows becomes inconsistent when some copies change. Insert: you cannot
record one fact without another (no product without an order). Delete: deleting one fact loses another
(a customer's only order). All three come from storing facts about several entities in one table.
</details>

**3. What is the difference between a primary key and a unique constraint?**

<details><summary>Answer</summary>

Both enforce uniqueness with an index. A table has at most one primary key, its columns are implicitly
`NOT NULL`, and it is the default target of foreign keys. A table can have many unique constraints,
and their columns may be nullable (NULLs do not collide by default). Use the primary key for the main
identifier and `UNIQUE` for every other candidate key.
</details>

**4. Natural key or surrogate key?**

<details><summary>Answer</summary>

Natural keys have business meaning (email, SKU) but can change, be reformatted or reused, and may be
personal data. Surrogate keys (identity, UUID) never change and keep foreign keys small. Common
practice: a surrogate primary key plus a `UNIQUE` constraint on the natural key. Stable, externally
governed codes (ISO currency or country codes) make fine natural primary keys.
</details>

**5. How do you model a many-to-many relationship?**

<details><summary>Answer</summary>

With a junction table holding two foreign keys, whose primary key is the pair:
`student_courses (student_id, course_id)`. Add an index on the second column for lookups from that
side. Attributes of the relationship (enrolment date, grade) belong in the junction table.
</details>

**6. What does `ON DELETE CASCADE` do, and when should you avoid it?**

<details><summary>Answer</summary>

Deleting the parent deletes the referencing children, recursively. Use it for children that are part
of the parent (order lines, an entity's tags). Avoid it for records with independent value (orders,
payments, medical records): one mistaken delete can silently remove thousands of rows several levels
down.
</details>

**7. What is denormalisation, and when would you do it?**

<details><summary>Answer</summary>

Deliberately storing redundant or derived data to make reads faster: a stored order total, a review
count, a materialised summary. Do it after measuring a real read bottleneck, for a specific query, with
a plan for keeping the copy consistent (trigger, same-transaction update, scheduled refresh). Note that
a price snapshot on an order line is not denormalisation: it is a different fact.
</details>

---

## Level 2 - Practitioner

**8. What is a functional dependency, and how do you use it in design?**

<details><summary>Answer</summary>

`X -> Y`: rows that agree on `X` agree on `Y`. Collect the dependencies from the business rules, then
create one table per determinant with the determinant as key. You can test candidate dependencies
against existing data with `GROUP BY x HAVING COUNT(DISTINCT y) > 1`, which shows violations; the
data can never prove a dependency holds.
</details>

**9. What is BCNF, and when is a table in 3NF but not BCNF?**

<details><summary>Answer</summary>

BCNF: every determinant is a super key. 3NF allows a dependency `X -> A` where `A` is part of a
candidate key. Example: `(student, subject, tutor)` where each tutor teaches one subject. Keys are
`(student, subject)` and `(student, tutor)`; `tutor -> subject` violates BCNF. Decomposing fixes it
but loses the ability to enforce "one tutor per subject per student" with a single key, which is why
3NF is often the practical target.
</details>

**10. How do you enforce "a user can have at most one active subscription"?**

<details><summary>Answer</summary>

A partial unique index: `CREATE UNIQUE INDEX ON subscriptions (user_id) WHERE status = 'active';`.
It is enforced by the database, safe under concurrency, and allows any number of inactive
subscriptions. MySQL lacks partial indexes; the workaround is a generated column that is NULL unless
active, with a unique index on it.
</details>

**11. How do you prevent double-booking a meeting room?**

<details><summary>Answer</summary>

An exclusion constraint:
`EXCLUDE USING gist (room_id WITH =, tstzrange(starts_at, ends_at) WITH &&) WHERE (status <> 'cancelled')`
(needs `btree_gist`). It is enforced atomically by an index, so concurrent bookings cannot both
succeed. Without exclusion constraints (MySQL, SQL Server), you lock the room row (`SELECT ... FOR
UPDATE`) before checking for overlaps and inserting, or use time-slot rows with a unique key.
</details>

**12. `TIMESTAMP` or `TIMESTAMPTZ`?**

<details><summary>Answer</summary>

`TIMESTAMPTZ` for anything that happened at an instant (orders, logins, events). It stores UTC and
converts using the session time zone, so comparisons across zones are correct. `TIMESTAMP` stores
wall-clock digits with no zone and silently drops any offset you give it. Use it only for "local" times
that are not instants (a store's opening hours). Use `DATE` for calendar dates such as birthdays.
</details>

**13. When is `JSONB` the right choice, and when is it a smell?**

<details><summary>Answer</summary>

Right: genuinely variable attributes (product specs by category), external payloads stored as
received, user preferences, sparse optional data. Each document is read and written as a unit. Smell:
keys that every query filters, joins or aggregates on, or values that need constraints or foreign keys.
Those should be columns. `JSONB` can be indexed (GIN for containment, expression B-trees for one key),
but it has no per-key types or referential integrity.
</details>

**14. How do you store money?**

<details><summary>Answer</summary>

`NUMERIC` (exact decimal) with a scale suited to the currency, plus a currency code column. Never
`FLOAT`/`REAL` (binary floating point cannot represent `0.10` exactly). Many payment systems store
integer minor units (`BIGINT` cents) instead. Avoid PostgreSQL's `MONEY` type: its formatting depends
on the server's locale. Keep currency conversion rates as dated data, not as pre-converted copies.
</details>

**15. How would you model the history of a product's price?**

<details><summary>Answer</summary>

A `product_prices` table with a validity period: `(product_id, price, valid_during DATERANGE)` and an
exclusion constraint so periods never overlap. "The price on date D" is `WHERE valid_during @> D` and
returns at most one row. A price change closes the open range and inserts a new one in a single
transaction. Orders still snapshot the price they charged on the order line.
</details>

---

## Level 3 - Senior and staff

**16. How do you add a `NOT NULL` column to a billion-row table without downtime?**

<details><summary>Answer</summary>

1. `SET lock_timeout` so no step can block the application while waiting for a lock.
2. `ADD COLUMN` as nullable, or with a constant default (catalog-only since PostgreSQL 11).
3. Make the application write the new column (or a trigger for old code paths).
4. Backfill existing rows in small, committed batches keyed on the primary key, throttled, watching
   replication lag.
5. `ADD CONSTRAINT ... CHECK (col IS NOT NULL) NOT VALID`, then `VALIDATE CONSTRAINT` (writes continue),
   then `SET NOT NULL` (PostgreSQL 12+ skips the scan thanks to the valid check), then drop the check.
6. `CREATE INDEX CONCURRENTLY` if needed, and verify it is valid.

If the value is a constant, step 2 with `DEFAULT ... NOT NULL` is already enough on PostgreSQL 11+.
</details>

**17. Explain expand-and-contract migrations. Why not just rename the column?**

<details><summary>Answer</summary>

A rename is instant in the database but breaks every running application instance that still uses the
old name, and rolling back the deploy does not un-rename the column. Expand and contract keeps every
step backward compatible: add the new column, dual-write, backfill, switch reads, then drop the old
column in a later release. Each application deploy can be rolled back independently of the schema.
The cost is more releases and temporary duplication.
</details>

**18. Identity, UUIDv4 or UUIDv7?**

<details><summary>Answer</summary>

Identity: smallest, ordered, best index locality; database-generated and enumerable. UUIDv4: globally
unique and unguessable, but random inserts cause B-tree page splits, cache misses and WAL growth at
scale. UUIDv7: globally unique and time-ordered, keeping most of identity's locality at 16 bytes, but it
reveals creation time. Choose based on who generates IDs (database or clients), whether IDs are exposed,
data volume, and whether systems must merge data. A hybrid (identity internally, opaque public ID
externally) is common.
</details>

**19. Compare multi-tenancy strategies.**

<details><summary>Answer</summary>

- **Shared schema, `tenant_id` column**: cheapest and simplest to operate, one migration for everyone;
  isolation depends on every query filtering correctly (row-level security as a backstop); noisy
  neighbours; `tenant_id` leads every key and index.
- **Schema per tenant**: better isolation, per-tenant restore is easier; migrations run per tenant;
  catalog bloat and connection pooling issues at thousands of tenants.
- **Database per tenant**: strongest isolation, per-tenant placement, backup and encryption keys;
  highest cost and fleet-management overhead.

Many products use a hybrid: shared schema for the long tail, dedicated databases for the largest or most
regulated tenants. Decide based on isolation requirements (contracts, compliance), tenant count and size
distribution, and operational capacity.
</details>

**20. Design the schema for a hotel booking system. What do you discuss?**

<details><summary>Answer</summary>

Entities: hotels, room types, rooms, guests, bookings, booking lines (rooms per booking), rates
(effective-dated per room type), payments. Points that distinguish a strong answer:

- Availability: an exclusion constraint on `(room_id, daterange(check_in, check_out))` for assigned
  rooms; or inventory counts per room type per night, decremented under row locks, when rooms are
  assigned at check-in.
- Dates as half-open `DATERANGE` (check-out day is free for the next guest).
- Price snapshot on the booking; rates as history.
- Booking state machine (held, confirmed, cancelled), with holds that expire.
- Concurrency for the last available room (row locks or serializable transactions, retries).
- Read scaling: availability search is read-heavy and can be cached or precomputed; bookings must stay
  strongly consistent.
- Time zones: hotel-local dates for stays, `TIMESTAMPTZ` for events.
</details>

**21. When would you choose a non-relational database?**

<details><summary>Answer</summary>

When a specific, measured requirement outweighs the relational model's flexibility: extreme key-based
throughput or latency (key-value), very high write volumes with known access patterns (wide-column),
deep relationship traversal (graph), relevance-ranked text search (search engines), or aggregates
always read and written whole (document). The costs are weaker ad-hoc querying, application-enforced
integrity, and data duplication per access pattern. PostgreSQL covers many of these needs with
`JSONB`, full-text search and extensions, so the bar for adding another database (and operating it) is
higher than it first seems.
</details>

**22. OLTP vs OLAP design: how would you give analysts fast reports without hurting the application?**

<details><summary>Answer</summary>

Do not run heavy analytics on the primary OLTP database. Options in increasing order of effort: a read
replica (same schema, isolates load but not schema complexity), materialised views for a few hot
reports, and a dimensional model (star schema) loaded by ETL/ELT or change data capture into a columnar
warehouse. Discuss grain, surrogate keys, slowly changing dimensions, data freshness requirements
(nightly or near real time), and who owns data quality.
</details>

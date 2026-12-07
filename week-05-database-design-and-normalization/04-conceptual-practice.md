# Week 05 Conceptual Practice

Answer each question before revealing the answer. Part B questions run against the lab database:
predict the result, then run the query to check. They change nothing permanently: statements that
write are wrapped in `BEGIN ... ROLLBACK` or use temporary tables, which vanish when the session ends.
Part C is design judgement, the kind of question design interviews are made of.

---

## Part A - Concept checks

**A1.** Name the three anomalies of an unnormalised table, with one example each.

<details><summary>Answer</summary>

- **Update**: a fact stored in many rows can be changed in some and not others (Priya's city is
  Mumbai on one legacy order and Pune on another).
- **Insert**: a fact cannot be stored without an unrelated one (a product cannot exist in
  `legacy_orders` until it is ordered).
- **Delete**: removing one fact destroys another (deleting Cher's only order forgets Cher).
</details>

**A2.** What is a functional dependency, and why can querying the data never prove one?

<details><summary>Answer</summary>

`X -> Y` means any two rows with the same `X` must have the same `Y`. It is a statement about every
row that could ever exist, a business rule. Data can contain a counter-example (proving the rule is
not being followed) but the absence of counter-examples today says nothing about tomorrow. Ask the
business, then enforce the rule with a key.
</details>

**A3.** State 1NF, 2NF and 3NF in one sentence each.

<details><summary>Answer</summary>

- **1NF**: every column holds one atomic value, with no repeating groups, and rows are identified by a
  key.
- **2NF**: 1NF, and every non-key column depends on the whole of every candidate key (no partial
  dependencies).
- **3NF**: 2NF, and no non-key column depends on another non-key column (no transitive dependencies).
</details>

**A4.** A table has a single-column primary key. Which normal form is it automatically in, if it is
in 1NF?

<details><summary>Answer</summary>

2NF. A partial dependency needs a composite key (a proper subset of the key to depend on). With a
single-column key, and no other composite candidate keys, there is no proper subset. It can still
violate 3NF.
</details>

**A5.** Why is `order_items.unit_price` not redundant with `products.unit_price`?

<details><summary>Answer</summary>

They are different facts. `products.unit_price` is the current list price (depends on the product).
`order_items.unit_price` is the price charged on that sale (depends on the order and the product).
Products 1, 2, 8 and 10 were sold at two different prices. Removing the line price would make it
impossible to know what customers actually paid. This is a **snapshot**, not denormalisation.
</details>

**A6.** What is the difference between a candidate key, a primary key and an alternate key? Why
should every candidate key be enforced?

<details><summary>Answer</summary>

A candidate key is any minimal set of columns that uniquely identifies a row. The primary key is the
one chosen as the main identifier; the others are alternate keys. If only the primary key is
enforced (typically a surrogate), nothing stops two rows with the same email or SKU: the duplicates
the natural key was supposed to prevent. Enforce alternate keys with `UNIQUE`.
</details>

**A7.** When would you use a partial unique index? An expression unique index? Give one example of
each.

<details><summary>Answer</summary>

- **Partial**: when uniqueness applies to a subset of rows. "At most one default address per
  customer": `UNIQUE (customer_id) WHERE is_default`. Or uniqueness among non-deleted rows in a
  soft-delete table.
- **Expression**: when uniqueness applies to a computed value. "Emails unique regardless of case":
  `UNIQUE (LOWER(email))`.
</details>

**A8.** What can an exclusion constraint express that `UNIQUE` cannot? Why is it safer than checking
in application code?

<details><summary>Answer</summary>

`UNIQUE` only rejects equal values. An exclusion constraint rejects any two rows for which all the
listed operators are true, such as "same room **and** overlapping time range" (`=` and `&&`). It is
enforced by an index inside the database, so two concurrent transactions cannot both insert
overlapping rows. Application code that checks with a `SELECT` and then `INSERT`s has a race window
between the two statements.
</details>

**A9.** Compare `ON DELETE CASCADE`, `RESTRICT` and `SET NULL`, with a good use for each.

<details><summary>Answer</summary>

- `CASCADE` deletes the children: order lines when an order is deleted, phones with their patient.
- `RESTRICT` refuses the delete: a patient with medical appointments, an order with payments.
- `SET NULL` keeps the child and clears the link: an employee whose manager leaves.

`NO ACTION`, the default, also refuses, but checks at the end of the statement and can be deferred.
</details>

**A10.** Identity, UUIDv4 or UUIDv7 as the primary key of a high-volume `orders` table? Explain the
trade-off.

<details><summary>Answer</summary>

- **`BIGINT` identity**: 8 bytes, ordered inserts (always at the right edge of the B-tree), the
  smallest indexes. But it must be generated by the database, and it is guessable in URLs.
- **UUIDv4**: generated anywhere and unguessable, but random: each insert lands on a random index
  page, causing page splits, cache misses and more WAL as the table grows.
- **UUIDv7**: generated anywhere, and time-ordered, so inserts behave almost like a sequence. Costs
  16 bytes and reveals creation time.

A common answer: identity internally, plus a separate random public identifier if IDs appear in URLs;
or UUIDv7 if IDs must be created outside the database.
</details>

**A11.** What does `NOT VALID` do on `ADD CONSTRAINT`, and why does it matter on a large table?

<details><summary>Answer</summary>

It adds the constraint without checking existing rows: instant, with only a brief lock. New and updated
rows are checked from then on. `VALIDATE CONSTRAINT` later checks the existing rows under a weaker lock
(`SHARE UPDATE EXCLUSIVE`) that allows reads and writes to continue. Adding a `CHECK` or foreign key
directly would scan the whole table while blocking writes.
</details>

**A12.** What is the grain of a fact table, and why must it be declared first?

<details><summary>Answer</summary>

The grain is what one fact row represents, for example "one product on one order". Every measure and
dimension key must be true at that grain. Without a declared grain, order-level values (a shipping
fee) end up repeated on line-level rows and get summed several times.
</details>

---

## Part B - Predict the result

**B1.** How many rows, distinct emails, and distinct case-insensitive emails?

```sql
SELECT COUNT(*), COUNT(DISTINCT customer_email), COUNT(DISTINCT LOWER(customer_email))
FROM   legacy_orders;
```

<details><summary>Answer</summary>

`17`, `8`, `7`. Ravi appears as `ravi.k@example.com` and `Ravi.K@example.com`: two emails, one
customer. Counting entities by a raw, unnormalised key overcounts.
</details>

**B2.** Customer 2's email is stored as `Neha.Gupta@Gmail.com`, and `customers.email` is `UNIQUE`.
Does this insert succeed?

```sql
BEGIN;
INSERT INTO customers (customer_id, first_name, last_name, email, country, signup_date)
VALUES (21, 'A', 'B', 'neha.gupta@gmail.com', 'India', '2025-01-01');
ROLLBACK;
```

<details><summary>Answer</summary>

It succeeds (`INSERT 0 1`). `UNIQUE` compares values exactly, and the two strings differ in case. The
same person can now register twice. A unique index on `LOWER(email)` (or storing emails lower-cased
with a `CHECK`) closes the gap. That is Exercise 6.2's pre-flight check.
</details>

**B3.** How many rows break 1NF in this way?

```sql
SELECT COUNT(*) FROM legacy_orders WHERE customer_phones LIKE '%;%';
```

<details><summary>Answer</summary>

`4`: both lines of L-1001 (Ravi) and both lines of L-1006 (Priya). The packed list is also repeated
on every line of the order, so it violates 1NF and 3NF at the same time.
</details>

**B4.** Do the half-open ranges overlap? Do the closed ones?

```sql
SELECT tstzrange('2026-03-02 09:00+00', '2026-03-02 09:30+00')
    && tstzrange('2026-03-02 09:30+00', '2026-03-02 10:00+00')          AS half_open,
       tstzrange('2026-03-02 09:00+00', '2026-03-02 09:30+00', '[]')
    && tstzrange('2026-03-02 09:30+00', '2026-03-02 10:00+00', '[]')    AS closed;
```

<details><summary>Answer</summary>

`half_open` is `false`, `closed` is `true`. The default bounds are `[)`: the end instant is excluded, so
09:00-09:30 and 09:30-10:00 merely touch. With `[]` both contain 09:30 exactly and overlap, so an
exclusion constraint would reject back-to-back bookings.
</details>

**B5.** Does the range contain New Year's Eve?

```sql
SELECT DATERANGE('2024-01-01', '2024-12-31') @> DATE '2024-12-31';
```

<details><summary>Answer</summary>

`false`. The upper bound is exclusive, so the range ends on 30 December. To cover the whole year write
`DATERANGE('2024-01-01', '2025-01-01')`, the same half-open convention as `>= '2024-01-01' AND <
'2025-01-01'` for timestamps.
</details>

**B6.** Does the insert succeed?

```sql
CREATE TEMP TABLE t (x INT CHECK (x > 0));
INSERT INTO t VALUES (NULL);
```

<details><summary>Answer</summary>

Yes. A `CHECK` rejects rows where the expression is **false**; `NULL > 0` is NULL (unknown), which
passes. Add `NOT NULL` if the value is required.
</details>

**B7.** How many rows end up in `u`?

```sql
CREATE TEMP TABLE u (x INT UNIQUE);
INSERT INTO u VALUES (NULL), (NULL);
SELECT COUNT(*) FROM u;
```

<details><summary>Answer</summary>

`2`. Unique constraints treat NULLs as distinct from each other by default (NULL is not equal to
NULL). PostgreSQL 15+ supports `UNIQUE NULLS NOT DISTINCT` to allow only one NULL.
</details>

**B8.** True or false? And what is the length?

```sql
SELECT TO_CHAR(DATE '2024-05-01', 'Month') = 'May', LENGTH(TO_CHAR(DATE '2024-05-01', 'Month'));
```

<details><summary>Answer</summary>

`false` and `9`. `'Month'` pads to the length of the longest month name (`'September'`), so the
result is `'May      '`. Use `'FMMonth'` (fill mode) to remove the padding. That is why Exercise
7.1 specifies it.
</details>

**B9.** With the session time zone set to India, what is displayed?

```sql
SET TIME ZONE 'Asia/Kolkata';
SELECT TIMESTAMPTZ '2026-03-02 09:00+00' AS tz, TIMESTAMP '2026-03-02 09:00+00' AS no_tz;
```

<details><summary>Answer</summary>

`tz` is `2026-03-02 14:30:00+05:30`: the same instant, shown in the session's zone. `no_tz` is
`2026-03-02 09:00:00`: `TIMESTAMP` silently **discards** the `+00` offset and keeps the wall-clock
digits. Any application comparing those values across time zones is now wrong by five and a half
hours.
</details>

**B10.** Does `tmp_x` exist afterwards?

```sql
BEGIN;
CREATE TABLE tmp_x (id INT);
ROLLBACK;
SELECT to_regclass('tmp_x');
```

<details><summary>Answer</summary>

No, `to_regclass` returns NULL. PostgreSQL DDL is **transactional**: a migration that fails halfway can
be rolled back completely. MySQL commits implicitly on most DDL, so a failed multi-step migration
there leaves a half-changed schema. (Some PostgreSQL commands, such as `CREATE INDEX CONCURRENTLY`,
cannot run inside a transaction.)
</details>

**B11.** Are these equal?

```sql
SELECT '{"a":1,"b":2}'::jsonb = '{"b":2, "a":1}'::jsonb AS jsonb_equal,
       '{"a":1,"b":2}'::json::text = '{"b":2, "a":1}'::json::text AS json_text_equal;
```

<details><summary>Answer</summary>

`true` and `false`. `JSONB` is stored parsed and normalised (key order and whitespace do not matter),
so it supports equality, unique constraints and indexing. `JSON` keeps the original text. That is why
Exercise 5 can put `UNIQUE (product_id, attributes)` on a `JSONB` column.
</details>

---

## Part C - Design judgement

**C1.** Customers can have several addresses; one is the default for shipping and one (possibly the
same) the default for billing. How do you model it?

<details><summary>Answer</summary>

An `addresses` table (`address_id`, `customer_id`, fields). Two good options for the defaults:

- Flags on `addresses` with two partial unique indexes: `UNIQUE (customer_id) WHERE
  is_default_shipping` and `UNIQUE (customer_id) WHERE is_default_billing`.
- Columns on `customers`: `default_shipping_address_id` and `default_billing_address_id`, referencing
  `addresses`. This guarantees **exactly** one (if `NOT NULL`) rather than at most one, but creates a
  circular reference (customer to address to customer), which needs a deferrable constraint or a
  nullable column during inserts. Also make sure the address belongs to that customer (a composite
  foreign key `(customer_id, address_id)`).

Not acceptable: `address1`, `address2` columns on `customers`.
</details>

**C2.** Comments can be attached to products or to orders. A colleague proposes `comments
(commentable_type TEXT, commentable_id BIGINT)`. What is wrong with it, and what are the alternatives?

<details><summary>Answer</summary>

That is a **polymorphic association**: no foreign key can reference "a product or an order", so
comments can point at rows that do not exist, and deletes leave orphans. Alternatives:

- Separate tables: `product_comments` and `order_comments`, each with a real foreign key.
- One table with nullable foreign keys, `product_id` and `order_id`, and `CHECK (num_nonnulls(product_id,
  order_id) = 1)`.
- A common supertype: a `commentable` parent table that products and orders both reference.
</details>

**C3.** Products have tags ("wireless", "gaming"). Junction table or a `TEXT[]` array column?

<details><summary>Answer</summary>

A junction table (`tags`, `product_tags`) when tags are managed entities: renamed, described,
counted, or constrained to an approved list. An array with a GIN index (`WHERE tags @> ARRAY['gaming']`)
is simpler and fast when tags are free-form labels that are only ever read with their product. The
array cannot enforce that a tag exists, and renaming a tag means updating every row.
</details>

**C4.** For GDPR, a colleague wants `ON DELETE CASCADE` from `customers` to `orders`, so that deleting
a customer removes everything. Good idea?

<details><summary>Answer</summary>

No. Orders, payments and invoices are financial records with legal retention requirements, often
years. Deleting them also destroys revenue history for every report. The usual approach is to
**anonymise** the customer (replace name, email, phone and address with placeholders, or move personal
data to a separate table that can be deleted) while keeping the order facts. Keep the foreign key as
`RESTRICT` so nobody deletes order history by accident.
</details>

**C5.** A dashboard shows each product's average rating and review count, and it is slow. Options?

<details><summary>Answer</summary>

First, measure: an index on `product_reviews (product_id)` may be all that is missing. If it is still
too slow at scale: a counter cache (`products.review_count`, `rating_sum`, maintained by a trigger or
in the same transaction as the review insert), or a materialised view refreshed on a schedule. Each
adds a consistency obligation: decide how much drift is acceptable and who repairs it. Store the sum
and the count, not the average, so updates are simple and exact.
</details>

**C6.** Your team stores user preferences (theme, language, notification settings, and new ones every
sprint) and asks: columns or `JSONB`?

<details><summary>Answer</summary>

`JSONB` is a good fit: the keys change often, each user's preferences are read and written as one
unit, and nobody joins on them. Guard it with `CHECK (jsonb_typeof(prefs) = 'object')` and validate
the contents in the application. If one preference starts driving queries (say, "users who opted in to
marketing emails"), promote it to a real `BOOLEAN` column with an index. That is a frequent query, and
a column you can constrain.
</details>

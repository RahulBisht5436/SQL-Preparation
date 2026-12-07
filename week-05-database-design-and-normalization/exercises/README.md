# Week 05 Exercises - Practical

Seven exercises. Exercises 1 and 2 take a messy export from ShopSphere's old system (`legacy_orders`),
find every anomaly in it, and normalise it into clean tables. Exercises 3 and 4 design a clinic database
from written requirements and turn its business rules into constraints. Exercise 5 extends ShopSphere,
Exercise 6 rehearses a zero-downtime migration, and Exercise 7 builds a star schema for analytics.

**Rules of engagement**

- Try every task before opening [../solutions/](../solutions/).
- **Load the data first.** `legacy_orders` was added to the ShopSphere scripts for this week. If your
  lab was started before that, click **Reset database** once (or run `.\lab.ps1 reset` /
  `./lab.sh reset`). `SELECT COUNT(*) FROM legacy_orders;` must return `17`.
- **Two kinds of task.** Tasks with a value in the *Expected* column are **auto-checked** in the
  [SQL Lab](../../lab/README.md): paste the query into the editor and press **Check**, or keep them in
  `my-answers/week-05.sql` (git-ignored) with `-- @task 1.3` above each one and run
  `.\lab.ps1 check my-answers\week-05.sql`. Design tasks (DDL) cannot be graded by comparing results,
  so they have **acceptance criteria** instead: concrete statements that must succeed or fail. Verify
  them using **Run** (or `psql`).
- **Where your DDL goes.** Exercises 2, 3, 4, 6 and 7 create their own schemas (`legacy_clean`,
  `clinic`, `migration_demo`, `mart`); Exercise 5 adds tables to `public`. **Reset database** rebuilds
  `public` only, so it removes Exercise 5's tables but leaves your other schemas alone. Remove one with
  `DROP SCHEMA clinic CASCADE;`.
- **Run DDL as the learner.** The lab's **Run** button does this. From a terminal use
  `docker exec -i sql-practice-db psql -U learner -d sql_practice`, not the `postgres` superuser,
  otherwise the lab cannot use the objects you create.
- Catalog counts below ("10 rows") assume a freshly reset database. If you have added tables to
  `public`, your numbers grow, and the checker still grades you correctly (it compares your query with
  the reference on the same data).

---

## Exercise 1 - Spot the anomalies

**Goal**: Prove, with queries, that `legacy_orders` lets the same fact be recorded in contradictory ways.

`legacy_orders` has one row per order line: order header, customer, sales rep, product and line
details all in one wide row. Look at it first: `SELECT * FROM legacy_orders ORDER BY order_ref;`. Each
task tests one **functional dependency** ("one X has exactly one Y") and returns the X values that
break it.

| # | Task | Expected |
| --- | --- | --- |
| 1.1 | Customers (identified by **case-insensitive** email) recorded with more than one name or more than one city. Show `customer_email` (lower case), `name_versions` and `city_versions` (counts of distinct values). | 2 rows; `anita.d@example.com` has 2 names, `priya.n@example.com` 2 cities |
| 1.2 | Customers whose email was recorded with different capitalisation. Show `customer_email` (lower case) and `spellings`. | 1 row: `ravi.k@example.com`, `2` |
| 1.3 | SKUs recorded with more than one product name or category: `product_sku`, `name_versions`, `category_versions`. | 2 rows; `SKU-103` has 2 categories, `SKU-104` 2 names |
| 1.4 | Sales reps recorded in more than one office: `sales_rep`, `office_versions`. | 1 row: `Kiran`, `2` |
| 1.5 | Orders whose lines disagree about the order header: `order_ref`, `date_versions` and `customer_versions` (case-insensitive email). | 1 row: `L-1005`, `2`, `1` |
| 1.6 | The **1NF** violation: customers (lower-case `customer_email`) whose `customer_phones` value contains more than one number (numbers are separated by `;`). | 2 rows: `priya.n@example.com`, `ravi.k@example.com` |
| 1.7 | The **delete anomaly**: customers who appear on exactly one order, so deleting that order would erase them. Show `customer_email` (lower case) and that `order_ref`. | 4 rows; `cher@example.com` is only on `L-1010` |
| 1.8 | Write down, in one sentence each, an **update**, an **insert** and a **delete** anomaly this table allows, with a concrete example from the data. | Not auto-checked; compare with the explanation |

**Think about**: `unit_price` differs between orders for the same SKU (`SKU-101` was sold at `49.00`
and `47.00`). Is that an anomaly too? Which column does `unit_price` really depend on?

---

## Exercise 2 - Normalise to 3NF

**Goal**: Decompose `legacy_orders` into tables where every fact is stored once, and load them.

Use this **survivorship rule** whenever copies disagree: the value from the customer's (or product's,
or rep's) **most recent** order wins: latest `order_date`, then highest `order_ref`. Customers are
identified by lower-cased email. Tasks 2.1 to 2.6 are the `SELECT`s that will later feed
`INSERT ... SELECT`.

| # | Task | Expected |
| --- | --- | --- |
| 2.1 | **customers**: one row per customer with `email` (lower case), `full_name` and `city`, taken by the survivorship rule. | 7 rows; Anita is `Anita Desai-Rao`, Priya lives in `Pune` |
| 2.2 | **customer_phones**: one row per distinct (`email`, `phone`) pair, with the surrounding spaces trimmed. Customers without a phone have no rows. | 7 rows; Ravi and Priya have 2 numbers each |
| 2.3 | **products**: one row per SKU with `product_sku`, `product_name` and `category` by the survivorship rule. | 6 rows; `SKU-103` is `Accessories`, `SKU-104` is `USB-C Cable 1m` |
| 2.4 | **orders**: one row per order with `order_ref`, `order_date` (the earliest, where lines disagree), `customer_email` (lower case) and `sales_rep` (NULL for online orders). | 11 rows; `L-1005` is dated `2022-05-05` |
| 2.5 | **sales_reps**: one row per rep with `sales_rep` and `office` by the survivorship rule. | 2 rows: `Kiran` in `Delhi`, `Meena` in `Mumbai` |
| 2.6 | **order_lines**: `order_ref`, `product_sku`, `quantity` and `unit_price` for every line. | 17 rows |
| 2.7 | Create a schema `legacy_clean` with the six tables (primary keys, foreign keys, `NOT NULL`, sensible `CHECK`s and a rule that stored emails are lower case), then load them with `INSERT ... SELECT`. | Not auto-checked; see the acceptance criteria |

**Acceptance criteria for 2.7**

- The row counts are 7 customers, 7 phones, 2 reps, 6 products, 11 orders and 17 order lines.
- Joining the tables back together reproduces every legacy line exactly: `(order_ref, product_sku,
  lower(email), quantity, unit_price)` with `EXCEPT` in both directions returns 0 rows.
- `INSERT INTO legacy_clean.customers (email, full_name) VALUES ('Ravi.K@example.com', 'x');` fails.
- You can name the key of every table and say which functional dependency it captures.

**Think about**: which normal form is your result in? Is any table in 3NF but not BCNF?

---

## Exercise 3 - Design from requirements: a clinic

**Goal**: Turn plain-English requirements into an ER diagram and DDL.

A small clinic wants a database. Their requirements:

- **Patients** have a name, a date of birth and an optional email. A patient can have several phone
  numbers.
- **Doctors** have a name and a medical licence number, which is unique. A doctor can have several
  **specialties** (cardiology, dermatology...), and a specialty is shared by many doctors.
- The clinic has named **rooms**.
- An **appointment** is one patient seeing one doctor, from a start time to an end time, in one room or
  by video (no room). It is `scheduled`, `completed`, `cancelled` or `no_show`, and may have a reason.
  The clinic operates across time zones (video consultations), and no appointment lasts more than 8
  hours.
- An appointment can produce **prescriptions**: medications from the clinic's catalogue, each with a
  dosage and a number of days (1 to 365). A medication appears at most once per appointment.
- An appointment has at most one **invoice**. An invoice can be paid in several **payments** (card,
  UPI, cash or insurance); a negative payment is a refund.

| # | Task | Expected |
| --- | --- | --- |
| 3.1 | Draw the ER diagram (on paper, or in Mermaid: paste it into https://mermaid.live). Mark every relationship's cardinality and name every junction table. | Not auto-checked; compare with the explanation |
| 3.2 | Write the DDL in a schema called `clinic`: keys, foreign keys, `NOT NULL`, `CHECK`s, types and indexes for every foreign key column. Add a few sample rows. | Not auto-checked; see the acceptance criteria |

**Acceptance criteria for 3.2**: each statement below must be **rejected** by your schema (not by your
application), and a valid appointment for a video consultation must be accepted.

- An appointment that ends before it starts.
- An appointment with status `'done'`.
- An appointment for a patient who does not exist.
- A second invoice for the same appointment.
- The same specialty assigned to the same doctor twice.
- Two doctors with the same licence number.

The solution includes two small helper functions, `testing.expect_error(statement, sqlstate, label)`
and `testing.expect_success(statement, label)`, which turn these into a repeatable test script.
Exercises 4 and 5 reuse them, so run the Exercise 3 solution file at least once even if you write
your own DDL.

---

## Exercise 4 - Constraints as business rules

**Goal**: Read what a schema enforces, then make the database enforce rules that a simple `UNIQUE` or
`CHECK` cannot express.

**Part A: what does ShopSphere enforce?** Use the system catalog (`information_schema` or
`pg_catalog`).

| # | Task | Expected |
| --- | --- | --- |
| 4.1 | Every foreign key in the `public` schema: `table_name`, `column_name`, `referenced_table` and `on_delete` (the delete rule, as `information_schema` spells it). | 10 rows, all `NO ACTION` |
| 4.2 | Every `CHECK` constraint in `public`: `table_name`, `constraint_name` and its `definition`. Exclude `NOT NULL`. | 11 rows; `orders_status_check` is one |
| 4.3 | Every nullable column of every table in `public`: `table_name`, `column_name`. | 13 rows; 4 of them in `legacy_orders` |

**Part B: upgrade the clinic** (run your Exercise 3 schema first).

| # | Task | Expected |
| --- | --- | --- |
| 4.4 | Each patient can have **at most one primary phone** (and any number of other phones). | Not auto-checked |
| 4.5 | Patients can be **soft-deleted** (`deleted_at`). Emails are unique **case-insensitively** among patients who are not deleted, so a deleted patient's email can be reused. | Not auto-checked |
| 4.6 | **No double booking**: a doctor, and a room, cannot be in two overlapping appointments, ignoring cancelled ones. Back-to-back appointments (09:00-09:30 then 09:30-10:00) are fine. | Not auto-checked |
| 4.7 | Choose an `ON DELETE` rule for every foreign key and justify each in one sentence. At minimum: phones and specialty links disappear with their parent, and a patient with appointments, or an appointment with an invoice, can never be deleted. | Not auto-checked |
| 4.8 | A payment can only be recorded against the invoice of a **completed** appointment. | Not auto-checked |

**Acceptance criteria for Part B**

- A second primary phone is rejected; a second non-primary phone is accepted.
- `ASHA.RAO@example.com` is rejected while `asha.rao@example.com` belongs to an active patient, and
  accepted once that patient is soft-deleted.
- An overlapping appointment for the same doctor, or in the same room, fails with SQLSTATE `23P01`
  (exclusion violation); back-to-back slots and slots freed by a cancellation are accepted.
- Deleting a patient with no history removes their phones; deleting a patient with appointments fails.
- A payment against an invoice whose appointment is only `scheduled` fails.

**Hints**

- 4.4 and 4.5: a unique index can have a `WHERE` clause, and can index an expression.
- 4.6: look up exclusion constraints (`EXCLUDE USING gist`), range types (`tstzrange`), and the
  `btree_gist` extension. The lab's learner role can install it:
  `CREATE SCHEMA IF NOT EXISTS extensions; CREATE EXTENSION IF NOT EXISTS btree_gist SCHEMA extensions;`
- 4.8: a `CHECK` constraint sees only the row being written. What can see another table?

---

## Exercise 5 - Extend ShopSphere

**Goal**: Evolve a live schema for new product requirements without breaking what exists.

| # | Task | Expected |
| --- | --- | --- |
| 5.1 | Reviews must show "verified purchase". List every distinct `customer_id` and `product_id` pair from **delivered** orders (shipped orders have not arrived yet). | 34 rows |
| 5.2 | Products have been sold at more than one price. List them with `product_id`, `prices_charged` (distinct prices on order lines), `lowest_price` and `highest_price`. | 4 rows; product 1 sold at `1249.00` and `1299.00` |
| 5.3 | **Variants**: a product can come in variants (colour, size) with their own SKU and stock. Every existing product must keep working, as its own default variant. | Not auto-checked |
| 5.4 | **Multi-currency, effective-dated prices**: a variant has a price per currency, valid over a date range. Overlapping prices for the same variant and currency must be impossible, and you must be able to ask "what did this cost in USD on 2024-06-01?". | Not auto-checked |
| 5.5 | **Reviews**: a customer can review a product once, with a rating from 1 to 5 and optional text. Show whether each review is a verified purchase. | Not auto-checked |
| 5.6 | **Wishlists**: customers can save variants (the colour matters) to a wishlist. | Not auto-checked |

**Acceptance criteria for 5.3-5.6**

- After your migration, every product has exactly one default variant and the existing tables are
  unchanged. A second default variant for the same product is rejected.
- Two variants of the same product with identical attributes are rejected.
- A price for the same variant and currency over an overlapping date range is rejected; the same
  dates in a different currency are accepted; an unknown currency code is rejected.
- A price change closes the current range and opens a new one, and "the price on date D" returns
  exactly one row for any date.
- A second review by the same customer of the same product, or a rating of 6, is rejected.

**Think about**: where do variant attributes go: columns, a JSONB object, or an attribute/value
table? Should verified purchase be stored on the review, or computed? What would you have to change in
`order_items` once variants exist?

---

## Exercise 6 - A safe migration

**Goal**: Change a large, live table without downtime, and find the rows that would break a migration
**before** taking any lock.

**Pre-flight checks** (auto-checked):

| # | Task | Expected |
| --- | --- | --- |
| 6.1 | Before `ALTER TABLE customers ALTER COLUMN city SET NOT NULL`: list the `customer_id`s that would make it fail. | 2 rows: `10` and `15` |
| 6.2 | Before adding `CHECK (email = LOWER(email))` to `customers`: which rows must be fixed first? Show `customer_id` and `email`. | 1 row: customer `2` |
| 6.3 | Before splitting `legacy_orders.customer_name` into first and last name: which distinct names do not have exactly two words? Show `full_name` and `words`. | 2 rows: `Cher` (1), `Maria Garcia Lopez` (3) |
| 6.4 | Preview the split rule on every distinct legacy name: `first_name` is the first word, `last_name` is everything after it (NULL if nothing). Show `full_name`, `first_name`, `last_name`. | 8 rows; Maria's last name is `Garcia Lopez` |
| 6.5 | Plan a backfill of `customers` in batches of 5 rows by primary key: `batch_no` (from 1), `first_id`, `last_id`, `rows_in_batch`. | 4 rows; batch 3 is `11` to `15` |

**The migration** (not auto-checked):

| # | Task | Expected |
| --- | --- | --- |
| 6.6 | On a 300,000-row copy (`migration_demo.customers`, with `customer_id`, `full_name`, `email`), split `full_name` into `first_name` (`NOT NULL`) and `last_name`, add an index on `(last_name, first_name)`, and finally drop `full_name`, so that at no point is the table locked for more than an instant. Assume the old application keeps writing `full_name` until the last step. | Not auto-checked; see the acceptance criteria |

**Acceptance criteria for 6.6**

- Your script sets `lock_timeout` before any `ALTER TABLE`.
- No statement rewrites the whole table or scans it while holding an `ACCESS EXCLUSIVE` lock: adding
  columns is catalog-only, the backfill commits in batches, and `NOT NULL` is proven by a validated
  `CHECK ... NOT VALID` constraint first.
- Rows inserted or updated by the old application during the migration get correct name parts.
- The index is built with `CREATE INDEX CONCURRENTLY` and is valid afterwards (`pg_index.indisvalid`).
- At the end: 300,000 rows, 0 NULL first names.

Run this part with `psql` as the learner, not with **Run**: the lab's Run button sends a script as one
transaction, and both batched commits and `CREATE INDEX CONCURRENTLY` must run outside one.

---

## Exercise 7 - Mini-capstone: a star schema for sales analytics

**Goal**: Design an analytics model (facts and dimensions) for ShopSphere and load it with SQL.

| # | Task | Expected |
| --- | --- | --- |
| 7.1 | The date dimension for 2023-2024: one row per day with `date_key` (integer `YYYYMMDD`), `full_date`, `year`, `quarter`, `month`, `month_name` (e.g. `January`, no padding), `iso_day_of_week` (Monday = 1) and `is_weekend`. | 731 rows; `20230101` is a Sunday (`7`, weekend) |
| 7.2 | The fact rows: one per order line of a **completed** order, with `order_id`, `product_id`, `customer_id`, `date_key`, `quantity`, `revenue` and `cost` (quantity times the product's `unit_cost`), money rounded to 2 decimals. | 43 rows; they sum to `18738.25` |
| 7.3 | Create a `mart` schema with `dim_date`, `dim_customer` (surrogate key, ready for history), `dim_product` (with the top-level category flattened in) and `fact_sales`, and load it. | Not auto-checked |
| 7.4 | Query the star: revenue and margin by year and top-level category. | Not auto-checked |
| 7.5 | Customer 1 moves to Hyderabad on 2025-01-01. Record it so that existing sales stay attributed to the old city (a **type 2** slowly changing dimension). | Not auto-checked |

**Acceptance criteria for 7.3-7.5**

- `fact_sales` has 43 rows totalling `18738.25`, the Week 02 revenue.
- Revenue by year and top category matches Week 04 Exercise 6.1: Electronics is `12045.70` in 2023
  and `4817.10` in 2024.
- No dimension attribute is NULL (unknown values are an explicit member such as `Unknown`).
- After 7.5, customer 1 has two dimension rows, exactly one of them current, and all 8 existing facts
  still point at the Mumbai row.

**Think about**: what is the **grain** of your fact table? Why is `order_id` stored in the fact table
with no dimension of its own? Why can you not get the cost of a product *at the time of sale* from
this source data, and what would you change upstream?

---

When you are done, work through [../04-conceptual-practice.md](../04-conceptual-practice.md) and then
[../interview-questions.md](../interview-questions.md).

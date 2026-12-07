# Exercise 4 - Explanation

Every rule the database enforces is a rule no application bug, script, migration or manual fix can
break. Part A reads what ShopSphere already enforces; Part B adds rules that need more than a plain
`UNIQUE` or `CHECK`.

## Part A: reading the catalog

There are two ways to ask PostgreSQL about its own schema:

| | `information_schema` | `pg_catalog` |
| --- | --- | --- |
| Standard | SQL standard, also in MySQL and SQL Server | PostgreSQL only |
| Coverage | Standard features only (no exclusion constraints, partial indexes, ...) | Everything |
| Visibility | Only objects you own or have privileges on | Everything (some columns restricted) |
| Speed | Views over `pg_catalog`; slower on large schemas | Direct |

**4.1** joins three `information_schema` views by constraint name. That join is subtly fragile:
PostgreSQL only requires constraint names to be unique **per table**, not per schema, so two tables
with identically named constraints would cross-match. The `pg_catalog` version has no such problem:

```sql
SELECT c.conrelid::regclass  AS table_name,
       a.attname             AS column_name,
       c.confrelid::regclass AS referenced_table,
       CASE c.confdeltype WHEN 'a' THEN 'NO ACTION' WHEN 'r' THEN 'RESTRICT'
                          WHEN 'c' THEN 'CASCADE'   WHEN 'n' THEN 'SET NULL'
                          WHEN 'd' THEN 'SET DEFAULT' END AS on_delete
FROM   pg_constraint c
JOIN   pg_attribute  a ON a.attrelid = c.conrelid AND a.attnum = ANY (c.conkey)
WHERE  c.contype = 'f' AND c.connamespace = 'public'::regnamespace;
```

All ten ShopSphere foreign keys are `NO ACTION`, the default. `NO ACTION` and `RESTRICT` both refuse to
delete a referenced row; the difference is timing. `RESTRICT` checks immediately and can never be
deferred. `NO ACTION` checks at the end of the statement, or at commit if the constraint is declared
`DEFERRABLE` and deferred, which allows a transaction to delete and re-create a parent row.

**4.2** uses `pg_constraint` with `contype = 'c'`. `information_schema.check_constraints` also lists
every `NOT NULL` column as a pseudo-check (`... IS NOT NULL`), which is why the task asked to exclude
them. `pg_get_constraintdef` shows how PostgreSQL rewrote each expression: `status IN (...)` became
`status = ANY (ARRAY[...])`, and `0` became `(0)::numeric`.

**4.3** lists 13 nullable columns. Each one is a design question: what does NULL **mean** here?
`orders.employee_id` NULL means "online order", `customers.city` NULL means "unknown", and
`commission_pct` NULL means "not on commission". Three different meanings, none visible in the schema
unless someone documents it. Good practice is to make every column `NOT NULL` unless you can state what
NULL means, and to write that meaning in a `COMMENT ON COLUMN`.

## 4.4: partial unique index

```sql
CREATE UNIQUE INDEX patient_phones_one_primary ON clinic.patient_phones (patient_id) WHERE is_primary;
```

Only rows where `is_primary` is true are in the index, so uniqueness applies only among them: at most
one primary phone per patient, any number of others. This "at most one X per Y" pattern is everywhere:
one default address, one current price, one active subscription, one open cart.

## 4.5: expression index, and soft delete

```sql
CREATE UNIQUE INDEX patients_email_active_unique ON clinic.patients (LOWER(email)) WHERE deleted_at IS NULL;
```

- **Expression**: uniqueness is on `LOWER(email)`, so case variants collide while the original
  spelling is stored. (Alternatives: store emails lower-cased with a `CHECK`, or use the `citext`
  extension type.)
- **Partial**: soft-deleted rows drop out of the index, so their email can be reused. This is the
  standard fix for "soft delete breaks unique constraints". A plain `UNIQUE (email)` would keep a
  deleted account's email reserved forever.
- **NULLs**: unique indexes treat NULLs as distinct, so any number of patients can have no email.
  PostgreSQL 15+ offers `UNIQUE NULLS NOT DISTINCT` when you want the opposite.

Soft delete has costs to weigh: every query must remember `WHERE deleted_at IS NULL` (a view helps),
foreign keys still point at "deleted" rows, and privacy law may require real deletion anyway.

## 4.6: exclusion constraints

`UNIQUE` can say "no two rows have equal values". It cannot say "no two rows have **overlapping**
values". An exclusion constraint generalises `UNIQUE` to any operator:

```sql
ALTER TABLE clinic.appointments
    ADD CONSTRAINT appointments_no_doctor_overlap
    EXCLUDE USING gist (doctor_id WITH =, tstzrange(starts_at, ends_at) WITH &&)
    WHERE (status <> 'cancelled');
```

Read it as: "no two rows (that are not cancelled) may have `doctor_id = doctor_id` **and**
`range && range` (overlap)". Details:

- `tstzrange(starts_at, ends_at)` defaults to `[)`: start included, end excluded. So 09:00-09:30
  and 09:30-10:00 do not overlap. This half-open convention is what you want for time slots.
- It needs a **GiST** index, because B-trees cannot index overlap. GiST supports ranges natively, but
  plain `=` on an integer needs the **btree_gist** extension. It is a *trusted* extension, so a
  non-superuser with `CREATE` on the database can install it.
- The `WHERE` clause makes it partial: cancelled appointments do not block the slot.
- Concurrency for free: two transactions inserting overlapping appointments at the same moment are
  serialised by the index. One waits and then fails. An application-side "check, then insert" has a
  race condition between its `SELECT` and its `INSERT`, and needs explicit locking to be correct.
- The constraint is also an index: it speeds up "who is booked between X and Y" queries.

## 4.7: choosing `ON DELETE`

| Relationship | Choice | Reason |
| --- | --- | --- |
| phones of a patient | `CASCADE` | Part of the patient; meaningless alone |
| specialty links of a doctor | `CASCADE` | A junction row describes the link, nothing more |
| appointments of a patient | `RESTRICT` | Medical records have legal retention periods |
| invoice of an appointment | `RESTRICT` | Financial records must never vanish silently |
| appointment's room | `NO ACTION` (kept) | Rooms are retired, not deleted; a soft-delete flag would be better |

`CASCADE` is convenient and dangerous: one `DELETE` on a parent can silently remove thousands of rows
several levels down. Use it only for true composition ("part of"). `SET NULL` suits optional links
where the child survives (an employee's manager leaves). `SET DEFAULT` is rarely the right answer.

## 4.8: rules across tables

A `CHECK` constraint may only look at the row being written. "A payment's invoice must belong to a
completed appointment" spans three tables. Options:

- **Trigger** (the solution). It runs `SELECT ... FOR SHARE OF a` to lock the appointment row while
  checking it, so a concurrent transaction cannot change the status from `completed` back to
  `scheduled` between the check and the commit. Without the lock, the classic race is possible under
  `READ COMMITTED`.
- **Design it away**: for example, create the invoice only when the appointment completes (in the same
  transaction), and never let status move backwards. Structural guarantees beat triggers.
- **Application logic**: acceptable only when every write goes through one service, and it still needs
  the same locking.

Triggers are invisible to anyone reading the table definition, and they add work to every write.
Document them, test them (the acceptance tests do), and prefer declarative constraints when one exists.

## Common mistakes

- Enforcing "no overlap" with `UNIQUE (doctor_id, starts_at)`: it only stops identical start times.
- A check-then-insert in application code without locking.
- Closed ranges (`[]`) for time slots, making back-to-back bookings collide.
- `ON DELETE CASCADE` on a relationship that holds legal or financial records.
- A unique constraint on `email` in a soft-delete table, so deleted users block re-registration.

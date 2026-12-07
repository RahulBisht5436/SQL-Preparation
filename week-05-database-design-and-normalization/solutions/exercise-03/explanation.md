# Exercise 3 - Explanation

Schema design from requirements is a translation exercise: nouns become entities, facts about them
become attributes, verbs between them become relationships, and every "must", "at most" and "unique"
becomes a constraint.

## From requirements to model

| Requirement | Modelling decision |
| --- | --- |
| "A patient can have several phone numbers" | One-to-many: `patient_phones` child table (1NF), not `phone1`, `phone2` |
| "A doctor can have several specialties, and a specialty is shared by many doctors" | Many-to-many: junction table `doctor_specialties (doctor_id, specialty_id)` with that pair as its key |
| "Licence number, which is unique" | Natural key kept as an **alternate key** (`UNIQUE`), with a surrogate primary key |
| "One room, or by video (no room)" | Nullable `room_id` with a documented meaning: `NULL` = video |
| "Across time zones" | `TIMESTAMPTZ`, never `TIMESTAMP`, for instants in time |
| "scheduled, completed, cancelled or no_show" | `CHECK (status IN (...))` |
| "A medication appears at most once per appointment" | Primary key `(appointment_id, medication_id)` |
| "At most one invoice" per appointment | One-to-zero-or-one: `UNIQUE` on `invoices.appointment_id` |
| "Several payments; negative = refund" | One-to-many, `CHECK (amount <> 0)` |

## The ER diagram

```mermaid
erDiagram
    patients ||--o{ patient_phones : has
    patients ||--o{ appointments : books
    doctors ||--o{ appointments : sees
    rooms |o--o{ appointments : "hosts (NULL = video)"
    doctors ||--o{ doctor_specialties : has
    specialties ||--o{ doctor_specialties : "held by"
    appointments ||--o{ prescriptions : produces
    medications ||--o{ prescriptions : "prescribed in"
    appointments ||--o| invoices : "billed by"
    invoices ||--o{ invoice_payments : "paid by"
```

Read the crow's-foot ends as "how many on this side": `||` exactly one, `|o` zero or one, `o{` zero or
many, `|{` one or many. `appointments ||--o| invoices` reads "an appointment has zero or one invoice,
an invoice belongs to exactly one appointment".

## Design decisions worth defending

**Surrogate keys everywhere, natural keys as `UNIQUE`.** Licence numbers and medication names are
real-world identifiers, but they get re-issued, corrected and reformatted. A surrogate `BIGINT`
identity keeps foreign keys small and stable, while `UNIQUE (licence_number)` still enforces the
business rule. Use `GENERATED ALWAYS AS IDENTITY` (SQL standard) rather than `SERIAL`: it prevents
accidental manual inserts into the key and has cleaner ownership and permission semantics.

**`TIMESTAMPTZ` for appointments.** `TIMESTAMPTZ` stores an absolute instant (internally UTC) and
converts to the session time zone on display. `TIMESTAMP` stores wall-clock digits with no zone, so
"09:00" means a different instant for a patient in London than for the doctor in Bengaluru. Date of
birth stays `DATE`: it is a calendar date, not an instant.

**`CHECK` list for status, lookup table for medications.** Status values are defined by the code's
state machine and have no attributes of their own; a `CHECK` is simple and visible. Medications are
data: the clinic adds them, and they will gain attributes (form, strength, controlled substance), so
they get a table. An `ENUM` type is a third option. It is compact, but removing or renaming values is
awkward, so prefer `CHECK` or a lookup table unless the set is truly fixed.

**Two `CHECK`s on duration.** `ends_at > starts_at` rejects impossible rows. `ends_at <= starts_at +
INTERVAL '8 hours'` encodes the business limit, and catches the classic data-entry error of a wrong
date on the end time. Row-level `CHECK`s like these are cheap and always enforced. Constraints across
rows (no overlaps) need Exercise 4's tools.

**An index on every foreign key column**, and `(doctor_id, starts_at)` rather than just `doctor_id`
for appointments, because "a doctor's diary for a day" is the main query. Week 06 explains why the
composite index serves both that query and the foreign key.

**No derived data.** There is no `invoices.paid_amount` or `appointments.has_invoice`; both can be
computed and would otherwise drift. Add such columns only when a measured read-performance problem
justifies the extra write logic.

## Testing the schema

Constraints are code, so they get tests. `testing.expect_error` runs a statement inside a PL/pgSQL
exception block, which PostgreSQL implements as a **subtransaction**: if the statement fails, only it is
rolled back, and the function compares the error's SQLSTATE with the expected one.

| SQLSTATE | Name | Raised by |
| --- | --- | --- |
| `23502` | `not_null_violation` | `NOT NULL` |
| `23503` | `foreign_key_violation` | `REFERENCES` |
| `23505` | `unique_violation` | `PRIMARY KEY`, `UNIQUE`, unique indexes |
| `23514` | `check_violation` | `CHECK` |
| `23P01` | `exclusion_violation` | `EXCLUDE` (Exercise 4) |

Testing for the **specific** SQLSTATE matters: a test that accepts any error would pass when the
insert fails for an unrelated reason (a typo, a missing column), which is not proof that the rule
works. `testing.expect_success` covers the other half: a test suite that only checks rejections would
pass for a schema that rejects everything.

## Common mistakes

- `phone1`, `phone2`, `phone3` columns, or a comma-separated `specialties` column.
- A `doctor_id` column on `specialties` (or the reverse), which can only express one-to-many.
- `TIMESTAMP` for appointment times in a multi-time-zone business.
- A nullable column with no documented meaning for NULL. Here `room_id IS NULL` means video, and the
  comment in the DDL says so.
- Making the licence number the primary key, then having to update every foreign key when a licence
  is re-issued.
- Forgetting indexes on foreign key columns.

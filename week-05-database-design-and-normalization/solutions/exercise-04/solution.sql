-- Week 05 - Exercise 4 - Constraints as business rules
-- Part A (4.1-4.3) reads the catalog of ShopSphere's own tables and is auto-checked.
-- Part B (4.4-4.8) upgrades the clinic schema from Exercise 3: run that file first, then run this
-- whole file as the learner. Part B is idempotent: it drops what it is about to (re)create.

-- -----------------------------------------------------------------------------
-- Part A - What does ShopSphere already enforce?
-- -----------------------------------------------------------------------------

-- 4.1 Every foreign key in public with its ON DELETE rule. Expected on a fresh database: 10 rows, all
--     NO ACTION (the default): deleting a referenced row is simply refused.
--     information_schema is portable; the pg_catalog version is shown in the explanation.
-- @check 4.1 columns=table_name,column_name,referenced_table,on_delete
SELECT kcu.table_name,
       kcu.column_name,
       ccu.table_name    AS referenced_table,
       rc.delete_rule    AS on_delete
FROM   information_schema.referential_constraints  AS rc
JOIN   information_schema.key_column_usage         AS kcu
       ON  kcu.constraint_schema = rc.constraint_schema
       AND kcu.constraint_name   = rc.constraint_name
JOIN   information_schema.constraint_column_usage  AS ccu
       ON  ccu.constraint_schema = rc.constraint_schema
       AND ccu.constraint_name   = rc.constraint_name
WHERE  rc.constraint_schema = 'public'
ORDER  BY kcu.table_name, kcu.column_name;

-- 4.2 Every CHECK constraint in public with its definition. Expected on a fresh database: 11 rows.
--     contype 'c' excludes NOT NULL, which PostgreSQL 17 does not store in pg_constraint
--     (information_schema.check_constraints reports NOT NULL columns as extra "checks").
-- @check 4.2 columns=table_name,constraint_name
SELECT c.conrelid::regclass::text     AS table_name,
       c.conname                      AS constraint_name,
       pg_get_constraintdef(c.oid)    AS definition
FROM   pg_constraint AS c
WHERE  c.contype = 'c'
  AND  c.connamespace = 'public'::regnamespace
ORDER  BY table_name, constraint_name;

-- 4.3 Every nullable column in public. Expected on a fresh database: 13 rows. Each one is a question
--     the schema leaves open; good designs document what NULL means for every one of them.
-- @check 4.3 columns=table_name,column_name
SELECT c.table_name, c.column_name
FROM   information_schema.columns AS c
JOIN   information_schema.tables  AS t
       ON t.table_schema = c.table_schema AND t.table_name = c.table_name
WHERE  c.table_schema = 'public'
  AND  t.table_type = 'BASE TABLE'
  AND  c.is_nullable = 'YES'
ORDER  BY c.table_name, c.ordinal_position;

-- -----------------------------------------------------------------------------
-- Part B - Upgrade the clinic schema (not auto-checked: the tests at the end must print "ok")
-- -----------------------------------------------------------------------------

-- 4.4 At most one primary phone per patient: a partial unique index. Only rows matching the WHERE
--     clause are indexed, so any number of non-primary phones is allowed.
DROP INDEX IF EXISTS clinic.patient_phones_one_primary;
CREATE UNIQUE INDEX patient_phones_one_primary
    ON clinic.patient_phones (patient_id)
    WHERE is_primary;

-- 4.5 Soft delete, and emails unique case-insensitively among patients who are not deleted.
--     An expression index on LOWER(email) makes 'Asha.Rao@x' and 'asha.rao@x' collide; the WHERE
--     clause lets a deleted patient's email be reused. NULL emails never collide.
ALTER TABLE clinic.patients ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
DROP INDEX IF EXISTS clinic.patients_email_active_unique;
CREATE UNIQUE INDEX patients_email_active_unique
    ON clinic.patients (LOWER(email))
    WHERE deleted_at IS NULL;

-- 4.6 No double booking: a doctor, and a room, can only be in one non-cancelled appointment at a time.
--     UNIQUE cannot express "ranges must not overlap"; an exclusion constraint can. btree_gist lets
--     the scalar id use = inside a GiST index. It is a trusted extension, so the learner can install
--     it; a dedicated schema keeps it out of public, which "Reset database" drops.
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS btree_gist SCHEMA extensions;

ALTER TABLE clinic.appointments DROP CONSTRAINT IF EXISTS appointments_no_doctor_overlap;
ALTER TABLE clinic.appointments DROP CONSTRAINT IF EXISTS appointments_no_room_overlap;
ALTER TABLE clinic.appointments
    ADD CONSTRAINT appointments_no_doctor_overlap
    EXCLUDE USING gist (doctor_id WITH =, tstzrange(starts_at, ends_at) WITH &&)
    WHERE (status <> 'cancelled');
ALTER TABLE clinic.appointments
    ADD CONSTRAINT appointments_no_room_overlap
    EXCLUDE USING gist (room_id WITH =, tstzrange(starts_at, ends_at) WITH &&)
    WHERE (status <> 'cancelled' AND room_id IS NOT NULL);

-- 4.7 ON DELETE policy. CASCADE for rows that are *part of* their parent and meaningless without it;
--     RESTRICT for records with their own legal or financial life. Medical and billing history must
--     never disappear because someone deleted a patient: deleting must be refused (use deleted_at).
ALTER TABLE clinic.patient_phones
    DROP CONSTRAINT IF EXISTS patient_phones_patient_id_fkey,
    ADD  CONSTRAINT patient_phones_patient_id_fkey
         FOREIGN KEY (patient_id) REFERENCES clinic.patients ON DELETE CASCADE;
ALTER TABLE clinic.doctor_specialties
    DROP CONSTRAINT IF EXISTS doctor_specialties_doctor_id_fkey,
    ADD  CONSTRAINT doctor_specialties_doctor_id_fkey
         FOREIGN KEY (doctor_id) REFERENCES clinic.doctors ON DELETE CASCADE;
ALTER TABLE clinic.appointments
    DROP CONSTRAINT IF EXISTS appointments_patient_id_fkey,
    ADD  CONSTRAINT appointments_patient_id_fkey
         FOREIGN KEY (patient_id) REFERENCES clinic.patients ON DELETE RESTRICT;
ALTER TABLE clinic.invoices
    DROP CONSTRAINT IF EXISTS invoices_appointment_id_fkey,
    ADD  CONSTRAINT invoices_appointment_id_fkey
         FOREIGN KEY (appointment_id) REFERENCES clinic.appointments ON DELETE RESTRICT;

-- 4.8 A cross-column rule: a payment can only be recorded against an invoice of a completed
--     appointment. A CHECK constraint sees one row of one table, so it cannot express this. Options:
--     a trigger (shown here), or making it impossible by design. The trigger takes a row lock on the
--     appointment (FOR SHARE) so a concurrent status change cannot slip in between check and insert.
CREATE OR REPLACE FUNCTION clinic.payment_requires_completed_appointment()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    appt_status TEXT;
BEGIN
    SELECT a.status INTO appt_status
    FROM   clinic.invoices AS i
    JOIN   clinic.appointments AS a ON a.appointment_id = i.appointment_id
    WHERE  i.invoice_id = NEW.invoice_id
    FOR SHARE OF a;

    IF appt_status IS DISTINCT FROM 'completed' THEN
        RAISE EXCEPTION 'invoice % belongs to an appointment that is %, not completed',
                        NEW.invoice_id, COALESCE(appt_status, 'missing')
              USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS invoice_payments_completed_only ON clinic.invoice_payments;
CREATE TRIGGER invoice_payments_completed_only
    BEFORE INSERT OR UPDATE OF invoice_id ON clinic.invoice_payments
    FOR EACH ROW EXECUTE FUNCTION clinic.payment_requires_completed_appointment();

-- Acceptance tests ---------------------------------------------------------------------------------
-- Setup rows (idempotent): a patient with a phone but no appointments, and an invoice issued in
-- advance for appointment 2, which is still only scheduled.
INSERT INTO clinic.patients (full_name, date_of_birth)
SELECT 'Dev Kapoor', '1995-02-14'
WHERE  NOT EXISTS (SELECT 1 FROM clinic.patients WHERE full_name = 'Dev Kapoor');
INSERT INTO clinic.patient_phones (patient_id, phone, is_primary)
SELECT patient_id, '98450 40001', TRUE FROM clinic.patients WHERE full_name = 'Dev Kapoor'
ON CONFLICT DO NOTHING;
INSERT INTO clinic.invoices (appointment_id, amount) VALUES (2, 500.00)
ON CONFLICT (appointment_id) DO NOTHING;

SELECT testing.expect_error(
    $q$INSERT INTO clinic.patient_phones VALUES (1, '98450 10003', TRUE)$q$,
    '23505', '4.4 a second primary phone is rejected')
UNION ALL
SELECT testing.expect_success(
    $q$INSERT INTO clinic.patient_phones VALUES (1, '98450 10003', FALSE)$q$,
    '4.4 any number of secondary phones is fine')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.patients (full_name, date_of_birth, email) VALUES ('Asha R', '1990-01-01', 'ASHA.RAO@example.com')$q$,
    '23505', '4.5 emails are unique regardless of case')
UNION ALL
SELECT testing.expect_success(
    $q$WITH gone AS (UPDATE clinic.patients SET deleted_at = now() WHERE patient_id = 1 RETURNING 1)
       INSERT INTO clinic.patients (full_name, date_of_birth, email)
       SELECT 'Asha Rao (new)', '1990-01-01', 'asha.rao@example.com' FROM gone$q$,
    '4.5 a soft-deleted patient''s email can be reused')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, room_id, starts_at, ends_at)
       VALUES (3, 1, 2, '2026-03-02 09:15+05:30', '2026-03-02 09:45+05:30')$q$,
    '23P01', '4.6 a doctor cannot be double-booked')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, room_id, starts_at, ends_at)
       VALUES (3, 2, 1, '2026-03-02 09:45+05:30', '2026-03-02 10:15+05:30')$q$,
    '23P01', '4.6 a room cannot be double-booked')
UNION ALL
SELECT testing.expect_success(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, room_id, starts_at, ends_at)
       VALUES (3, 1, 2, '2026-03-02 10:00+05:30', '2026-03-02 10:30+05:30')$q$,
    '4.6 back-to-back slots do not overlap (ranges are half-open)')
UNION ALL
SELECT testing.expect_success(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, room_id, starts_at, ends_at)
       VALUES (1, 2, 2, '2026-03-02 09:00+05:30', '2026-03-02 09:20+05:30')$q$,
    '4.6 a cancelled appointment frees its slot')
UNION ALL
SELECT testing.expect_success(
    $q$DELETE FROM clinic.patients WHERE full_name = 'Dev Kapoor'$q$,
    '4.7 deleting a patient without history cascades to their phones')
UNION ALL
SELECT testing.expect_error(
    $q$DELETE FROM clinic.patients WHERE patient_id = 2$q$,
    '23503', '4.7 a patient with appointments cannot be deleted')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.invoice_payments (invoice_id, amount, method)
       SELECT invoice_id, 500, 'cash' FROM clinic.invoices WHERE appointment_id = 2$q$,
    '23514', '4.8 no payment against an appointment that is not completed')
UNION ALL
SELECT testing.expect_success(
    $q$INSERT INTO clinic.invoice_payments (invoice_id, amount, method)
       SELECT invoice_id, 100, 'cash' FROM clinic.invoices WHERE appointment_id = 1$q$,
    '4.8 payments against a completed appointment are accepted');

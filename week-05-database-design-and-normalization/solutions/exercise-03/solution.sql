-- Week 05 - Exercise 3 - Design from requirements: a clinic
-- Not auto-checked (it is DDL). Run the whole file as the learner (the lab's Run button, or
-- psql -U learner); the acceptance tests at the end must all print "ok". Re-running rebuilds the
-- clinic schema from scratch, so Exercise 4's additions are removed until you run that file again.

DROP SCHEMA IF EXISTS clinic CASCADE;
CREATE SCHEMA clinic;

-- People -----------------------------------------------------------------------------------------
CREATE TABLE clinic.patients (
    patient_id     BIGINT        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name      VARCHAR(100)  NOT NULL,
    date_of_birth  DATE          NOT NULL CHECK (date_of_birth > DATE '1900-01-01'),
    email          VARCHAR(254),                          -- optional; uniqueness added in Exercise 4
    created_at     TIMESTAMPTZ   NOT NULL DEFAULT now()
);

-- A repeating group (phone1, phone2, ...) becomes a child table: 1NF.
CREATE TABLE clinic.patient_phones (
    patient_id  BIGINT       NOT NULL REFERENCES clinic.patients,
    phone       VARCHAR(30)  NOT NULL,
    is_primary  BOOLEAN      NOT NULL DEFAULT FALSE,
    PRIMARY KEY (patient_id, phone)
);

CREATE TABLE clinic.doctors (
    doctor_id       INTEGER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name       VARCHAR(100)  NOT NULL,
    licence_number  VARCHAR(30)   NOT NULL UNIQUE           -- natural key kept as an alternate key
);

CREATE TABLE clinic.specialties (
    specialty_id  SMALLINT     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          VARCHAR(60)  NOT NULL UNIQUE
);

-- Many-to-many: a doctor has several specialties, a specialty has several doctors.
CREATE TABLE clinic.doctor_specialties (
    doctor_id     INTEGER   NOT NULL REFERENCES clinic.doctors,
    specialty_id  SMALLINT  NOT NULL REFERENCES clinic.specialties,
    PRIMARY KEY (doctor_id, specialty_id)
);
CREATE INDEX ON clinic.doctor_specialties (specialty_id);

-- Scheduling -------------------------------------------------------------------------------------
CREATE TABLE clinic.rooms (
    room_id  SMALLINT     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name     VARCHAR(30)  NOT NULL UNIQUE
);

-- Status is a CHECK list rather than a lookup table: the values are fixed by the application's
-- state machine and carry no attributes of their own.
CREATE TABLE clinic.appointments (
    appointment_id  BIGINT        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id      BIGINT        NOT NULL REFERENCES clinic.patients,
    doctor_id       INTEGER       NOT NULL REFERENCES clinic.doctors,
    room_id         SMALLINT      REFERENCES clinic.rooms,          -- NULL = video consultation
    starts_at       TIMESTAMPTZ   NOT NULL,
    ends_at         TIMESTAMPTZ   NOT NULL,
    status          VARCHAR(12)   NOT NULL DEFAULT 'scheduled'
                    CHECK (status IN ('scheduled', 'completed', 'cancelled', 'no_show')),
    reason          TEXT,
    CHECK (ends_at > starts_at),
    CHECK (ends_at <= starts_at + INTERVAL '8 hours')
);
CREATE INDEX ON clinic.appointments (patient_id);
CREATE INDEX ON clinic.appointments (doctor_id, starts_at);
CREATE INDEX ON clinic.appointments (room_id);

-- Clinical and billing ---------------------------------------------------------------------------
CREATE TABLE clinic.medications (
    medication_id  INTEGER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name           VARCHAR(100)  NOT NULL UNIQUE
);

CREATE TABLE clinic.prescriptions (
    appointment_id  BIGINT        NOT NULL REFERENCES clinic.appointments,
    medication_id   INTEGER       NOT NULL REFERENCES clinic.medications,
    dosage          VARCHAR(60)   NOT NULL,
    days            SMALLINT      NOT NULL CHECK (days BETWEEN 1 AND 365),
    PRIMARY KEY (appointment_id, medication_id)
);
CREATE INDEX ON clinic.prescriptions (medication_id);

-- One-to-one (optional): at most one invoice per appointment, enforced by UNIQUE on the FK.
CREATE TABLE clinic.invoices (
    invoice_id      BIGINT         GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    appointment_id  BIGINT         NOT NULL UNIQUE REFERENCES clinic.appointments,
    amount          NUMERIC(10,2)  NOT NULL CHECK (amount >= 0),
    issued_at       TIMESTAMPTZ    NOT NULL DEFAULT now()
);

CREATE TABLE clinic.invoice_payments (
    payment_id  BIGINT         GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    invoice_id  BIGINT         NOT NULL REFERENCES clinic.invoices,
    amount      NUMERIC(10,2)  NOT NULL CHECK (amount <> 0),       -- negative = refund
    method      VARCHAR(20)    NOT NULL CHECK (method IN ('card', 'upi', 'cash', 'insurance')),
    paid_at     TIMESTAMPTZ    NOT NULL DEFAULT now()
);
CREATE INDEX ON clinic.invoice_payments (invoice_id);

-- Sample data ------------------------------------------------------------------------------------
INSERT INTO clinic.patients (full_name, date_of_birth, email) VALUES
    ('Asha Rao',     '1988-04-12', 'asha.rao@example.com'),
    ('Ben Thomas',   '1975-11-02', NULL),
    ('Chitra Menon', '2001-07-30', 'chitra@example.com');
INSERT INTO clinic.patient_phones VALUES (1, '98450 10001', TRUE), (1, '98450 10002', FALSE), (2, '98450 20001', TRUE);
INSERT INTO clinic.doctors (full_name, licence_number) VALUES ('Dr Iyer', 'KMC-1001'), ('Dr Shah', 'KMC-1002');
INSERT INTO clinic.specialties (name) VALUES ('General practice'), ('Cardiology'), ('Dermatology');
INSERT INTO clinic.doctor_specialties VALUES (1, 1), (1, 2), (2, 3);
INSERT INTO clinic.rooms (name) VALUES ('Room A'), ('Room B');
INSERT INTO clinic.appointments (patient_id, doctor_id, room_id, starts_at, ends_at, status) VALUES
    (1, 1, 1, '2026-03-02 09:00+05:30', '2026-03-02 09:30+05:30', 'completed'),
    (2, 1, 1, '2026-03-02 09:30+05:30', '2026-03-02 10:00+05:30', 'scheduled'),
    (3, 2, 2, '2026-03-02 09:00+05:30', '2026-03-02 09:20+05:30', 'cancelled'),
    (3, 2, NULL, '2026-03-03 18:00+05:30', '2026-03-03 18:15+05:30', 'scheduled');
INSERT INTO clinic.medications (name) VALUES ('Amoxicillin 500 mg'), ('Cetirizine 10 mg');
INSERT INTO clinic.prescriptions VALUES (1, 1, '1 capsule three times a day', 5), (1, 2, '1 tablet at night', 10);
INSERT INTO clinic.invoices (appointment_id, amount) VALUES (1, 800.00);
INSERT INTO clinic.invoice_payments (invoice_id, amount, method) VALUES (1, 500.00, 'card'), (1, 300.00, 'upi');

-- Acceptance tests -------------------------------------------------------------------------------
-- Two small helpers in their own schema, reused by Exercises 4 and 5 (they survive both a rebuild of
-- the clinic schema and "Reset database").
-- expect_error runs a statement that MUST fail with the given SQLSTATE. The statement runs inside the
-- function's exception block (a subtransaction), so if it unexpectedly succeeds its effects are rolled
-- back along with the error this function raises.
CREATE SCHEMA IF NOT EXISTS testing;

CREATE OR REPLACE FUNCTION testing.expect_error(stmt TEXT, expected_sqlstate TEXT, label TEXT)
RETURNS TEXT LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE stmt;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE = expected_sqlstate THEN
            RETURN 'ok: ' || label;
        END IF;
        RAISE EXCEPTION 'FAIL: % - expected SQLSTATE %, got % (%)', label, expected_sqlstate, SQLSTATE, SQLERRM;
    END;
    RAISE EXCEPTION 'FAIL: % - the statement succeeded but should have been rejected', label;
END $$;

-- expect_success runs a statement that MUST succeed, then undoes it (by raising a private marker
-- error that only this function catches), so tests never leave data behind.
CREATE OR REPLACE FUNCTION testing.expect_success(stmt TEXT, label TEXT)
RETURNS TEXT LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE stmt;
        RAISE EXCEPTION USING ERRCODE = 'Z0001', MESSAGE = 'undo';
    EXCEPTION
        WHEN SQLSTATE 'Z0001' THEN RETURN 'ok: ' || label;
        WHEN OTHERS THEN RAISE EXCEPTION 'FAIL: % - rejected with % (%)', label, SQLSTATE, SQLERRM;
    END;
END $$;

SELECT testing.expect_error(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, starts_at, ends_at)
       VALUES (1, 1, '2026-03-05 10:00+05:30', '2026-03-05 09:00+05:30')$q$,
    '23514', 'an appointment cannot end before it starts')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, starts_at, ends_at, status)
       VALUES (1, 1, '2026-03-05 10:00+05:30', '2026-03-05 10:30+05:30', 'done')$q$,
    '23514', 'status must be one of the four states')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, starts_at, ends_at)
       VALUES (99, 1, '2026-03-05 10:00+05:30', '2026-03-05 10:30+05:30')$q$,
    '23503', 'an appointment needs an existing patient')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.invoices (appointment_id, amount) VALUES (1, 100)$q$,
    '23505', 'at most one invoice per appointment')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.doctor_specialties VALUES (1, 2)$q$,
    '23505', 'a doctor cannot have the same specialty twice')
UNION ALL
SELECT testing.expect_error(
    $q$INSERT INTO clinic.doctors (full_name, licence_number) VALUES ('Dr Copy', 'KMC-1001')$q$,
    '23505', 'licence numbers are unique')
UNION ALL
SELECT testing.expect_success(
    $q$INSERT INTO clinic.appointments (patient_id, doctor_id, starts_at, ends_at)
       VALUES (2, 2, '2026-03-05 11:00+05:30', '2026-03-05 11:30+05:30')$q$,
    'a valid video appointment is accepted');

-- Week 05 - Exercise 6 - A safe migration
-- 6.1-6.5 are auto-checked pre-flight queries against ShopSphere and legacy_orders.
-- 6.6 is a real expand-and-contract migration on a 300,000-row demo table. It commits per batch and
-- uses CREATE INDEX CONCURRENTLY, which cannot run inside a transaction block, so run this file with
-- psql as the learner, NOT with the lab's Run button (which wraps a script in one transaction):
--   Get-Content <this file> -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
--   docker exec -i sql-practice-db psql -U learner -d sql_practice < <this file>

-- -----------------------------------------------------------------------------
-- Pre-flight checks: find every row that would make the migration fail BEFORE taking any lock
-- -----------------------------------------------------------------------------

-- 6.1 Before "ALTER TABLE customers ALTER COLUMN city SET NOT NULL": who would block it? 2 rows.
-- @check 6.1 columns=customer_id
SELECT customer_id, first_name, last_name, country
FROM   customers
WHERE  city IS NULL
ORDER  BY customer_id;

-- 6.2 Before adding CHECK (email = LOWER(email)): which rows must be normalised first? 1 row.
-- @check 6.2 columns=customer_id,email
SELECT customer_id, email
FROM   customers
WHERE  email <> LOWER(email);

-- 6.3 Before splitting legacy full names into first and last name: which names do not have exactly
--     two words, and need a human decision? 2 names.
-- @check 6.3 columns=full_name,words
SELECT DISTINCT customer_name AS full_name,
       array_length(string_to_array(customer_name, ' '), 1) AS words
FROM   legacy_orders
WHERE  array_length(string_to_array(customer_name, ' '), 1) <> 2
ORDER  BY full_name;

-- 6.4 The split rule, previewed on every distinct legacy name: the first word is the first name, the
--     rest (if any) is the last name. 8 rows; Cher has no last name, Maria's is 'Garcia Lopez'.
-- @check 6.4 columns=full_name,first_name,last_name
SELECT DISTINCT
       customer_name                                                     AS full_name,
       split_part(customer_name, ' ', 1)                                 AS first_name,
       NULLIF(substr(customer_name, strpos(customer_name || ' ', ' ') + 1), '') AS last_name
FROM   legacy_orders
ORDER  BY full_name;

-- 6.5 Batch plan for a backfill of customers in batches of 5, keyed on the primary key:
--     4 batches, 1-5, 6-10, 11-15 and 16-20. On a real table, the batch boundaries come from the key
--     (keyset), never from OFFSET, and each batch is its own short transaction.
-- @check 6.5 columns=batch_no,first_id,last_id,rows_in_batch order=batch_no
SELECT batch_no,
       MIN(customer_id)  AS first_id,
       MAX(customer_id)  AS last_id,
       COUNT(*)          AS rows_in_batch
FROM  (SELECT customer_id,
              (ROW_NUMBER() OVER (ORDER BY customer_id) - 1) / 5 + 1 AS batch_no
       FROM   customers) AS numbered
GROUP  BY batch_no
ORDER  BY batch_no;

-- -----------------------------------------------------------------------------
-- 6.6 Expand and contract: split migration_demo.customers.full_name without downtime
-- -----------------------------------------------------------------------------
-- Never wait in a lock queue: an ALTER TABLE waiting for a lock blocks every query queued behind it.
-- Fail fast instead, and retry later.
SET lock_timeout = '2s';
SET statement_timeout = '5min';

-- Setup: the "production" table (300,000 rows, ids 1..300000).
DROP SCHEMA IF EXISTS migration_demo CASCADE;
CREATE SCHEMA migration_demo;
CREATE TABLE migration_demo.customers (
    customer_id  BIGINT        PRIMARY KEY,
    full_name    VARCHAR(100)  NOT NULL,
    email        VARCHAR(100)  NOT NULL
);
INSERT INTO migration_demo.customers
SELECT i,
       (ARRAY['Aarav','Diya','Kabir','Meera','Rohan','Sara','Cher'])[1 + i % 7]
           || CASE WHEN i % 7 = 6 THEN '' ELSE ' ' || (ARRAY['Sharma','Patel','Iyer','Garcia Lopez'])[1 + i % 4] END,
       'user' || i || '@example.com'
FROM   generate_series(1, 300000) AS i;
ANALYZE migration_demo.customers;

-- Release 1 (expand), step 1: add nullable columns with no default. This only changes the catalog, so
-- it is instant whatever the table size (it still needs a brief ACCESS EXCLUSIVE lock, hence lock_timeout).
ALTER TABLE migration_demo.customers
    ADD COLUMN first_name VARCHAR(50),
    ADD COLUMN last_name  VARCHAR(50);

-- Step 2: keep new writes in sync while the old application version still writes only full_name.
CREATE FUNCTION migration_demo.sync_name_parts() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' OR NEW.full_name IS DISTINCT FROM OLD.full_name THEN
        NEW.first_name := split_part(NEW.full_name, ' ', 1);
        NEW.last_name  := NULLIF(substr(NEW.full_name, strpos(NEW.full_name || ' ', ' ') + 1), '');
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER customers_sync_name_parts
    BEFORE INSERT OR UPDATE OF full_name ON migration_demo.customers
    FOR EACH ROW EXECUTE FUNCTION migration_demo.sync_name_parts();

-- Step 3: backfill existing rows in small batches, committing after each one, so no transaction holds
-- row locks for long and autovacuum can keep up. Keyset on the primary key; re-runnable (it skips
-- rows already done), so a crash halfway is harmless.
CREATE PROCEDURE migration_demo.backfill_name_parts(batch_size INTEGER DEFAULT 20000)
LANGUAGE plpgsql AS $$
DECLARE
    from_id  BIGINT := 0;
    max_id   BIGINT;
    touched  BIGINT;
BEGIN
    SELECT MAX(customer_id) INTO max_id FROM migration_demo.customers;
    WHILE from_id < max_id LOOP
        UPDATE migration_demo.customers
        SET    first_name = split_part(full_name, ' ', 1),
               last_name  = NULLIF(substr(full_name, strpos(full_name || ' ', ' ') + 1), '')
        WHERE  customer_id > from_id
          AND  customer_id <= from_id + batch_size
          AND  first_name IS NULL;
        GET DIAGNOSTICS touched = ROW_COUNT;
        RAISE NOTICE 'ids % to %: % rows', from_id + 1, from_id + batch_size, touched;
        from_id := from_id + batch_size;
        COMMIT;
    END LOOP;
END $$;
CALL migration_demo.backfill_name_parts();

-- Step 4: make first_name NOT NULL without a long exclusive lock.
--   ADD CONSTRAINT ... NOT VALID      instant; new rows are checked from now on
--   VALIDATE CONSTRAINT               scans the table under SHARE UPDATE EXCLUSIVE: reads and writes continue
--   SET NOT NULL                      PostgreSQL 12+ sees the validated CHECK and skips its own full scan
ALTER TABLE migration_demo.customers
    ADD CONSTRAINT customers_first_name_not_null CHECK (first_name IS NOT NULL) NOT VALID;
ALTER TABLE migration_demo.customers VALIDATE CONSTRAINT customers_first_name_not_null;
ALTER TABLE migration_demo.customers ALTER COLUMN first_name SET NOT NULL;
ALTER TABLE migration_demo.customers DROP CONSTRAINT customers_first_name_not_null;

-- Step 5: index the new columns without blocking writes. CONCURRENTLY cannot run in a transaction
-- block, and if it fails it leaves an INVALID index that must be dropped and rebuilt.
CREATE INDEX CONCURRENTLY customers_last_first_idx
    ON migration_demo.customers (last_name, first_name);

-- Release 2: the application now reads and writes first_name / last_name.
-- Release 3 (contract), only after every reader has moved and a full backup cycle has passed:
DROP TRIGGER customers_sync_name_parts ON migration_demo.customers;
DROP FUNCTION migration_demo.sync_name_parts();
ALTER TABLE migration_demo.customers DROP COLUMN full_name;

-- Verification: no NULL first names, the expected number of single-word names, and a valid index.
SELECT COUNT(*)                                   AS total_rows,
       COUNT(*) FILTER (WHERE first_name IS NULL) AS missing_first_name,
       COUNT(*) FILTER (WHERE last_name IS NULL)  AS single_word_names
FROM   migration_demo.customers;

SELECT indexrelid::regclass AS index_name, indisvalid AS is_valid
FROM   pg_index
WHERE  indrelid = 'migration_demo.customers'::regclass;

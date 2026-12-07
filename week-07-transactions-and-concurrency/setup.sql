-- =============================================================================
-- Week 07 practice schema: txn
--
-- Small tables built for reproducing races: store-credit accounts, stock per warehouse, a product
-- list with stock and a version column, an on-call rota, and a job queue.
--
-- Run it as the learner, from the repository root:
--   Get-Content week-07-transactions-and-concurrency/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
--   docker exec -i sql-practice-db psql -U learner -d sql_practice < week-07-transactions-and-concurrency/setup.sql
-- or paste it into the lab and press Run.
--
-- Re-running it drops and rebuilds txn, so it is also the "start this exercise over" button.
-- Reset database does not touch txn (it rebuilds public only). Remove it with DROP SCHEMA txn CASCADE;
-- Nothing here references public, so a reset never breaks it.
-- =============================================================================

DROP SCHEMA IF EXISTS txn CASCADE;
CREATE SCHEMA txn;

-- Store credit. Money only moves between accounts, so SUM(balance) never changes (2,000.00).
CREATE TABLE txn.accounts (
    account_id  integer        PRIMARY KEY,
    owner       text           NOT NULL,
    balance     numeric(12,2)  NOT NULL CHECK (balance >= 0),
    version     integer        NOT NULL DEFAULT 1,
    updated_at  timestamptz    NOT NULL DEFAULT now()
);

INSERT INTO txn.accounts (account_id, owner, balance) VALUES
    (1, 'Amit Kumar',    500.00),
    (2, 'Neha Gupta',    300.00),
    (3, 'John Smith',    900.00),
    (4, 'Emily Johnson', 200.00),
    (5, 'Rajesh Iyer',   100.00);

CREATE TABLE txn.transfers (
    transfer_id   bigint         GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    from_account  integer        NOT NULL REFERENCES txn.accounts,
    to_account    integer        NOT NULL REFERENCES txn.accounts,
    amount        numeric(12,2)  NOT NULL CHECK (amount > 0),
    created_at    timestamptz    NOT NULL DEFAULT now(),
    CHECK (from_account <> to_account)
);
CREATE INDEX ON txn.transfers (from_account);
CREATE INDEX ON txn.transfers (to_account);

-- Products with a single stock figure, for the "last item" and lost-update races.
CREATE TABLE txn.products (
    product_id  integer        PRIMARY KEY,
    name        text           NOT NULL,
    unit_price  numeric(10,2)  NOT NULL CHECK (unit_price >= 0),
    stock_qty   integer        NOT NULL CHECK (stock_qty >= 0),
    version     integer        NOT NULL DEFAULT 1
);

INSERT INTO txn.products (product_id, name, unit_price, stock_qty) VALUES
    ( 2, 'Gaming Laptop X17',   1899.00,    6),
    ( 7, 'Wireless Mouse',        25.00, 1000),
    (10, 'Noise Cancelling Headphones', 249.00, 60),
    (12, 'Robot Vacuum',         399.00,   12),
    (13, 'Espresso Machine',     549.00,   10);

-- Stock split across warehouses. A transfer between warehouses must not change a product's total.
CREATE TABLE txn.warehouses (
    warehouse_id  integer  PRIMARY KEY,
    city          text     NOT NULL UNIQUE
);

INSERT INTO txn.warehouses VALUES (1, 'Mumbai'), (2, 'Delhi'), (3, 'Bengaluru');

CREATE TABLE txn.stock (
    warehouse_id  integer  NOT NULL REFERENCES txn.warehouses,
    product_id    integer  NOT NULL REFERENCES txn.products,
    qty           integer  NOT NULL CHECK (qty >= 0),
    PRIMARY KEY (warehouse_id, product_id)
);
CREATE INDEX ON txn.stock (product_id);

INSERT INTO txn.stock (warehouse_id, product_id, qty) VALUES
    (1,  2,  4), (2,  2,  2), (3,  2, 0),
    (1,  7, 500), (2,  7, 300), (3,  7, 200),
    (1, 10, 30), (2, 10, 20), (3, 10, 10),
    (1, 12,  8), (2, 12,  4), (3, 12, 0),
    (1, 13,  5), (2, 13,  3), (3, 13, 2);

-- The support rota. Business rule: at least one engineer must be on call at all times.
CREATE TABLE txn.on_call (
    employee_id  integer  PRIMARY KEY,
    name         text     NOT NULL,
    on_call      boolean  NOT NULL
);

INSERT INTO txn.on_call VALUES
    (3, 'Rohan Mehta',   true),
    (4, 'Sneha Kapoor',  true),
    (5, 'Vikram Singh',  false);

-- A job queue: 1,000 "send the order confirmation email" jobs.
CREATE TABLE txn.jobs (
    job_id        bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    kind          text         NOT NULL,
    payload       jsonb        NOT NULL,
    status        text         NOT NULL DEFAULT 'queued'
                               CHECK (status IN ('queued', 'running', 'done', 'failed')),
    attempts      integer      NOT NULL DEFAULT 0,
    max_attempts  integer      NOT NULL DEFAULT 3,
    run_after     timestamptz  NOT NULL DEFAULT now(),
    locked_by     text,
    locked_at     timestamptz,
    last_error    text,
    created_at    timestamptz  NOT NULL DEFAULT now(),
    finished_at   timestamptz
);

INSERT INTO txn.jobs (kind, payload)
SELECT 'order_confirmation', jsonb_build_object('order_id', n)
FROM   generate_series(1, 1000) AS n;

-- Every time a worker "sends" an email it records it here, so you can prove each job ran once.
CREATE TABLE txn.job_runs (
    run_id   bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job_id   bigint       NOT NULL REFERENCES txn.jobs,
    worker   text         NOT NULL,
    ran_at   timestamptz  NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX ON txn.job_runs (job_id);

ANALYZE txn.accounts, txn.products, txn.stock, txn.on_call, txn.jobs;

SELECT 'txn ready' AS status,
       (SELECT SUM(balance) FROM txn.accounts) AS total_balance,
       (SELECT COUNT(*) FROM txn.jobs)         AS jobs;

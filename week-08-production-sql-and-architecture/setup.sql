-- =============================================================================
-- Week 08 practice schema: mkt (the ShopSphere marketplace)
--
-- Third-party sellers list products and receive orders. The schema holds personal data (customer
-- emails and phones) and financial data (seller bank accounts), so it is the place to practise views,
-- triggers, privileges, row-level security, backups and restores.
--
-- Run it as the learner, from the repository root:
--   Get-Content week-08-production-sql-and-architecture/setup.sql -Raw | docker exec -i sql-practice-db psql -U learner -d sql_practice
--   docker exec -i sql-practice-db psql -U learner -d sql_practice < week-08-production-sql-and-architecture/setup.sql
-- or paste it into the lab and press Run.
--
-- Re-running it drops and rebuilds mkt, including every view, function, policy and grant you added,
-- so it is also the "start this exercise over" button. Every exercise starts from a fresh build.
-- Reset database does not touch mkt. The data is generated deterministically: every build is identical.
-- =============================================================================

-- Objects the exercises create outside mkt: the reporting schema (Exercise 3), the schemas of the
-- restore drill (Exercise 6), and the learner's global default privileges for new functions
-- (Exercise 3).
DROP SCHEMA IF EXISTS mkt_reporting CASCADE;
DROP SCHEMA IF EXISTS mkt_recovery CASCADE;
DROP SCHEMA IF EXISTS mkt_live CASCADE;
ALTER DEFAULT PRIVILEGES GRANT EXECUTE ON FUNCTIONS TO PUBLIC;

DROP SCHEMA IF EXISTS mkt CASCADE;
CREATE SCHEMA mkt;

CREATE TABLE mkt.sellers (
    seller_id        integer       PRIMARY KEY,
    name             text          NOT NULL UNIQUE,
    contact_email    text          NOT NULL UNIQUE,
    payout_iban      text          NOT NULL,                 -- financial data: never for analysts
    commission_rate  numeric(4,3)  NOT NULL DEFAULT 0.100 CHECK (commission_rate BETWEEN 0 AND 0.5),
    joined_on        date          NOT NULL
);

INSERT INTO mkt.sellers VALUES
    (1, 'Lotus Electronics', 'accounts@lotus.example',  'IN12LOTS0000000000000001', 0.080, '2023-06-01'),
    (2, 'Chai and Co',       'hello@chaico.example',    'IN34CHAI0000000000000002', 0.120, '2023-09-15'),
    (3, 'Kitab Ghar',        'books@kitabghar.example', 'IN56KITB0000000000000003', 0.150, '2024-01-10');

CREATE TABLE mkt.customers (
    customer_id  integer  PRIMARY KEY,
    full_name    text     NOT NULL,
    email        text     NOT NULL UNIQUE,                   -- personal data
    phone        text     NOT NULL,                          -- personal data
    city         text     NOT NULL
);

INSERT INTO mkt.customers VALUES
    (1, 'Amit Kumar',     'amit.kumar@mail.example',     '+91-98100-00001', 'Delhi'),
    (2, 'Neha Gupta',     'neha.gupta@mail.example',     '+91-98100-00002', 'Mumbai'),
    (3, 'John Smith',     'john.smith@mail.example',     '+1-415-555-0103', 'San Francisco'),
    (4, 'Emily Johnson',  'emily.j@mail.example',        '+44-20-7946-0104', 'London'),
    (5, 'Rajesh Iyer',    'rajesh.iyer@mail.example',    '+91-98100-00005', 'Chennai'),
    (6, 'Sophie Brown',   'sophie.brown@mail.example',   '+61-2-5550-0106', 'Sydney'),
    (7, 'Arjun Reddy',    'arjun.reddy@mail.example',    '+91-98100-00007', 'Hyderabad'),
    (8, 'Lucas Martin',   'lucas.martin@mail.example',   '+33-1-5550-0108', 'Paris');

CREATE TABLE mkt.listings (
    listing_id  integer        PRIMARY KEY,
    seller_id   integer        NOT NULL REFERENCES mkt.sellers,
    title       text           NOT NULL,
    price       numeric(10,2)  NOT NULL CHECK (price > 0),
    stock       integer        NOT NULL CHECK (stock >= 0),
    is_active   boolean        NOT NULL DEFAULT true,
    updated_at  timestamptz    NOT NULL DEFAULT now()
);
CREATE INDEX ON mkt.listings (seller_id);

INSERT INTO mkt.listings (listing_id, seller_id, title, price, stock) VALUES
    ( 1, 1, 'USB-C Charger 65W',          1499.00, 120),
    ( 2, 1, 'Bluetooth Speaker',          2999.00,  45),
    ( 3, 1, 'Smart Watch Strap',           499.00, 300),
    ( 4, 1, 'Wireless Earbuds',           3999.00,  60),
    ( 5, 2, 'Assam Breakfast Tea 500g',    450.00, 200),
    ( 6, 2, 'Masala Chai Gift Box',        899.00,  80),
    ( 7, 2, 'Ceramic Tea Cups (set of 4)', 1299.00, 35),
    ( 8, 2, 'Darjeeling First Flush 100g', 750.00, 150),
    ( 9, 3, 'The Guide - R. K. Narayan',   299.00,  90),
    (10, 3, 'Malgudi Days',                349.00,  70),
    (11, 3, 'Train to Pakistan',           399.00,  55),
    (12, 3, 'Gitanjali (Hardcover)',       599.00,  25);

CREATE TABLE mkt.orders (
    order_id     bigint         PRIMARY KEY,
    seller_id    integer        NOT NULL REFERENCES mkt.sellers,
    customer_id  integer        NOT NULL REFERENCES mkt.customers,
    listing_id   integer        NOT NULL REFERENCES mkt.listings,
    qty          integer        NOT NULL CHECK (qty > 0),
    amount       numeric(12,2)  NOT NULL CHECK (amount >= 0),
    status       text           NOT NULL CHECK (status IN ('placed', 'delivered', 'cancelled', 'refunded')),
    created_at   timestamptz    NOT NULL
);

-- 30,000 orders spread evenly over 2024 (one every 17 minutes 31 seconds), from every listing.
INSERT INTO mkt.orders
SELECT n,
       l.seller_id,
       1 + (n * 5) % 8,
       l.listing_id,
       1 + n % 3,
       l.price * (1 + n % 3),
       CASE WHEN n % 20 = 0 THEN 'cancelled'
            WHEN n % 20 = 1 THEN 'refunded'
            WHEN n > 29900  THEN 'placed'
            ELSE 'delivered' END,
       timestamptz '2024-01-01 00:00:00+00' + n * interval '1051 seconds'
FROM   generate_series(1, 30000) AS n
JOIN   mkt.listings l ON l.listing_id = 1 + (n * 7) % 12;

ANALYZE mkt.sellers, mkt.customers, mkt.listings, mkt.orders;

SELECT 'mkt ready' AS status,
       (SELECT COUNT(*) FROM mkt.orders)    AS orders,
       (SELECT SUM(amount) FROM mkt.orders) AS total_amount;

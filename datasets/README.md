# The ShopSphere practice database

Every exercise in this course runs against one small, hand-written database: **ShopSphere**, a
fictional online electronics and home-goods store with its own staff. It is deliberately tiny
(about 200 rows in total) so that you can check any answer by eye, and deliberately *dirty* in a few
places so that the classic SQL traps actually bite.

Later weeks add their own data:

- **`legacy_orders`** (17 rows, Week 05): a flat export from the store's old system, with planted
  anomalies to find and normalise. It is part of the normal scripts.
- **The `perf` schema** (about 3 million rows, Week 06): a generated, deterministic copy of
  ShopSphere at scale, for measuring query plans. It is built on demand, not loaded by default. See
  [The large dataset](#the-large-dataset-perf).
- **The `txn` and `mkt` schemas** (Weeks 07 and 08): small practice schemas for concurrency, security,
  partitioning and backups, each built by its week's `setup.sql`. See
  [Practice schemas for Weeks 07 and 08](#practice-schemas-for-weeks-07-and-08).

## Load it

| Option | Command | Notes |
| --- | --- | --- |
| SQL Lab in Docker (recommended) | `.\lab.ps1 up` or `./lab.sh up` from the repository root | Loads both scripts automatically on first start, and adds the browser lab with answer checking at http://localhost:8080 |
| Existing PostgreSQL | `psql -U postgres -c "CREATE DATABASE sql_practice"` then `psql -U postgres -d sql_practice -f 01-schema.sql -f 02-seed.sql` | PostgreSQL 14 or newer |

Full setup instructions, including GUI clients: [../index/getting-started.md](../index/getting-started.md).
The lab itself: [../lab/README.md](../lab/README.md).

**Reset to a clean state** at any time (for example after a DML exercise went wrong): click
**Reset database** in the lab, or run `.\lab.ps1 reset` (`./lab.sh reset`). Both reload these two
scripts in a few seconds. Reset rebuilds the `public` schema only: schemas you create in Week 05 and
the `perf` dataset are left alone.

## Entity relationship diagram

```mermaid
erDiagram
    departments ||--o{ employees : "employs"
    employees   |o--o{ employees : "manages"
    employees   |o--o{ orders    : "sells (NULL = online)"
    customers   ||--o{ orders    : "places"
    customers   |o--o{ customers : "referred"
    orders      ||--|{ order_items : "contains"
    products    ||--o{ order_items : "appears in"
    categories  |o--o{ products  : "classifies"
    categories  |o--o{ categories : "parent of"
    orders      ||--o{ payments  : "paid by"

    departments {
        int department_id PK
        varchar name
        varchar location "nullable"
    }
    employees {
        int employee_id PK
        varchar first_name
        varchar last_name
        varchar email
        int department_id FK "nullable"
        int manager_id FK "nullable, self"
        varchar job_title
        numeric salary
        date hire_date
        numeric commission_pct "nullable"
    }
    customers {
        int customer_id PK
        varchar first_name
        varchar last_name
        varchar email
        varchar city "nullable"
        varchar country
        date signup_date
        int referred_by_customer_id FK "nullable, self"
    }
    categories {
        int category_id PK
        varchar name
        int parent_category_id FK "nullable, self"
    }
    products {
        int product_id PK
        varchar name
        int category_id FK "nullable"
        numeric unit_price
        numeric unit_cost
        int stock_qty
        boolean is_discontinued
    }
    orders {
        int order_id PK
        int customer_id FK
        int employee_id FK "nullable"
        timestamp order_date
        varchar status
    }
    order_items {
        int order_id PK, FK
        int product_id PK, FK
        int quantity
        numeric unit_price "price at time of sale"
        numeric discount "0.00 to 0.99"
    }
    payments {
        int payment_id PK
        int order_id FK
        numeric amount "negative = refund"
        varchar method
        timestamp paid_at
    }
```

## Tables at a glance

| Table | Rows | What it models |
| --- | ---: | --- |
| `departments` | 6 | Company departments |
| `employees` | 16 | Staff, with a manager hierarchy (`manager_id` points back into `employees`) |
| `customers` | 20 | Store customers, some referred by other customers |
| `categories` | 8 | A two-level category tree (`parent_category_id` points back into `categories`) |
| `products` | 20 | The catalogue |
| `orders` | 30 | Order headers, January 2023 to December 2024 |
| `order_items` | 53 | Order lines. Line revenue = `quantity * unit_price * (1 - discount)` |
| `payments` | 29 | Payments against orders; split payments and refunds included |
| `legacy_orders` | 17 | Week 05 only: one wide row per order line from the old system (order, customer, sales rep and product copied onto every line). Not connected to the tables above by foreign keys. |

## Business rules worth knowing

- **Revenue** in this course means the sum of order-line revenue for orders whose status is
  `delivered` or `shipped`, unless an exercise says otherwise. Cancelled, returned and pending orders
  are excluded.
- `order_items.unit_price` is the price **when the order was placed**. It can differ from the
  current `products.unit_price`. Never compute historical revenue from the products table.
- `orders.employee_id` is the sales rep. `NULL` means the order was placed online with no rep.
- `employees.commission_pct` only applies to sales staff. `NULL` means "no commission," and you must
  decide how to treat it in arithmetic.

## Deliberate traps (you will meet all of these)

Without spoiling the exercises: the data contains NULLs in places where `= NULL`, `NOT IN` and
`COUNT(column)` will mislead you, rows that an `INNER JOIN` silently drops, an order placed late on
the last day of a year, a customer email with unusual capitalisation, two employees with identical
salaries, and orders whose items and payments will double-count each other if you join carelessly.

## The large dataset (`perf`)

Performance problems are invisible on 30 orders: every plan is a sequential scan of one page. Week 06
measures plans on a scaled-up copy of ShopSphere in its own schema, `perf`, generated by
[03-large-dataset.sql](03-large-dataset.sql):

| Table | Rows | Notes |
| --- | ---: | --- |
| `perf.customers` | 100,000 | 12 cities, each always in the same country (correlated columns); every 20th email has mixed case |
| `perf.products` | 1,000 | 8 categories |
| `perf.orders` | 1,000,000 | 2021-01-01 to 2024-12-29, inserted in date order; heavily skewed by customer (customer 1 has 21,581 orders); 89% `delivered`, 0.5% `pending` |
| `perf.order_items` | 2,000,000 | Primary key `(order_id, line_no)` |

Build it (or rebuild it from scratch, which also removes every index you added) from the repository
root:

```powershell
.\lab.ps1 bigdata      # Windows
./lab.sh bigdata       # macOS / Linux
```

- **Deterministic**: the script seeds the random generator, so everyone gets the same rows and the
  numbers in the Week 06 solutions are reproducible.
- **About 10 seconds and 280 MB.** Only primary keys, the unique email, and foreign keys are created;
  the exercises add the other indexes. The script ends with `VACUUM (ANALYZE)`.
- **Owned by the learner role**, so the lab can create indexes and statistics on it.
- **Survives Reset database**, which rebuilds only `public`. Remove it with
  `DROP SCHEMA perf CASCADE;`.

## Practice schemas for Weeks 07 and 08

Races, roles and restores need data you can break and rebuild in a second, so Weeks 07 and 08 each
build a small schema of their own. Neither depends on `public`, and **Reset database** does not touch
them: run the week's `setup.sql` again to start over.

| Schema | Built by | Contents | Used for |
| --- | --- | --- | --- |
| `txn` | [week-07 setup.sql](../week-07-transactions-and-concurrency/setup.sql) | 5 bank accounts (total `2000.00`), 3 warehouses of stock, an on-call rota, a 1,000-job queue | Anomalies, isolation levels, locks, deadlocks, job queues, idempotent checkout |
| `mkt` | [week-08 setup.sql](../week-08-production-sql-and-architecture/setup.sql) | A marketplace: 3 sellers (with bank details), 8 customers, 12 listings, 30,000 orders in 2024 | Views, functions, triggers, roles, SQL injection, row-level security, backup and restore |
| `market` | [week-08 capstone.sql](../week-08-production-sql-and-architecture/solutions/exercise-07/capstone.sql) | 20 sellers, 5,000 customers, 400 listings, 300,000 orders in monthly partitions, a star schema | The Week 08 capstone |

Week 08's `setup.sql` is a full reset: it also drops the extra schemas its exercises create
(`mkt_reporting`, `mkt_recovery`, `mkt_live`) and restores the default privileges that Exercise 3
changes. The generated values (amounts, dates, statuses) are deterministic, so the numbers in the
solutions are reproducible.

## Dialect note

The scripts use standard SQL wherever possible. PostgreSQL-specific pieces are limited to the data
types (`NUMERIC`, `BOOLEAN`, `TIMESTAMP`), which translate directly to MySQL (`DECIMAL`, `TINYINT(1)`,
`DATETIME`) and SQL Server (`DECIMAL`, `BIT`, `DATETIME2`). Each week's cheatsheet lists the dialect
differences for the syntax introduced that week.

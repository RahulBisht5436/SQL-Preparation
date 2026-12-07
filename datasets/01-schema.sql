-- =============================================================================
-- ShopSphere practice database - schema
-- Dialect: PostgreSQL 14+ (tested on 17)
--
-- Loaded automatically by the repository's docker-compose.yml on first start,
-- and reloaded by the SQL Lab's "Reset database" (lab.ps1 reset / lab.sh reset).
-- To load manually:  psql -U postgres -d sql_practice -f 01-schema.sql
-- =============================================================================

DROP TABLE IF EXISTS payments, order_items, orders, products, categories,
                     customers, employees, departments, legacy_orders CASCADE;

-- -----------------------------------------------------------------------------
-- HR side: departments and employees (employees has a self-referencing manager)
-- -----------------------------------------------------------------------------
CREATE TABLE departments (
    department_id   INTEGER      PRIMARY KEY,
    name            VARCHAR(50)  NOT NULL UNIQUE,
    location        VARCHAR(50)                     -- NULL = not yet assigned
);

CREATE TABLE employees (
    employee_id     INTEGER       PRIMARY KEY,
    first_name      VARCHAR(50)   NOT NULL,
    last_name       VARCHAR(50)   NOT NULL,
    email           VARCHAR(100)  NOT NULL UNIQUE,
    department_id   INTEGER       REFERENCES departments (department_id),
    manager_id      INTEGER       REFERENCES employees (employee_id),
    job_title       VARCHAR(60)   NOT NULL,
    salary          NUMERIC(10,2) NOT NULL CHECK (salary > 0),
    hire_date       DATE          NOT NULL,
    commission_pct  NUMERIC(4,2)  CHECK (commission_pct BETWEEN 0 AND 1)
);

-- -----------------------------------------------------------------------------
-- Commerce side
-- -----------------------------------------------------------------------------
CREATE TABLE customers (
    customer_id            INTEGER       PRIMARY KEY,
    first_name             VARCHAR(50)   NOT NULL,
    last_name              VARCHAR(50)   NOT NULL,
    email                  VARCHAR(100)  NOT NULL UNIQUE,
    city                   VARCHAR(50),
    country                VARCHAR(50)   NOT NULL,
    signup_date            DATE          NOT NULL,
    referred_by_customer_id INTEGER      REFERENCES customers (customer_id)
);

CREATE TABLE categories (
    category_id         INTEGER      PRIMARY KEY,
    name                VARCHAR(50)  NOT NULL UNIQUE,
    parent_category_id  INTEGER      REFERENCES categories (category_id)
);

CREATE TABLE products (
    product_id       INTEGER        PRIMARY KEY,
    name             VARCHAR(100)   NOT NULL UNIQUE,
    category_id      INTEGER        REFERENCES categories (category_id),
    unit_price       NUMERIC(10,2)  NOT NULL CHECK (unit_price >= 0),
    unit_cost        NUMERIC(10,2)  NOT NULL CHECK (unit_cost >= 0),
    stock_qty        INTEGER        NOT NULL DEFAULT 0 CHECK (stock_qty >= 0),
    is_discontinued  BOOLEAN        NOT NULL DEFAULT FALSE
);

CREATE TABLE orders (
    order_id     INTEGER      PRIMARY KEY,
    customer_id  INTEGER      NOT NULL REFERENCES customers (customer_id),
    employee_id  INTEGER      REFERENCES employees (employee_id),  -- NULL = online order, no sales rep
    order_date   TIMESTAMP    NOT NULL,
    status       VARCHAR(20)  NOT NULL
                 CHECK (status IN ('pending', 'shipped', 'delivered', 'cancelled', 'returned'))
);

-- unit_price is the price *at the time of sale*; it can differ from products.unit_price.
CREATE TABLE order_items (
    order_id    INTEGER        NOT NULL REFERENCES orders (order_id),
    product_id  INTEGER        NOT NULL REFERENCES products (product_id),
    quantity    INTEGER        NOT NULL CHECK (quantity > 0),
    unit_price  NUMERIC(10,2)  NOT NULL CHECK (unit_price >= 0),
    discount    NUMERIC(3,2)   NOT NULL DEFAULT 0 CHECK (discount >= 0 AND discount < 1),
    PRIMARY KEY (order_id, product_id)
);

-- A negative amount is a refund. An order can have zero, one or many payments.
CREATE TABLE payments (
    payment_id  INTEGER        PRIMARY KEY,
    order_id    INTEGER        NOT NULL REFERENCES orders (order_id),
    amount      NUMERIC(10,2)  NOT NULL CHECK (amount <> 0),
    method      VARCHAR(20)    NOT NULL
                CHECK (method IN ('card', 'upi', 'netbanking', 'wallet', 'cod')),
    paid_at     TIMESTAMP      NOT NULL
);

-- PostgreSQL does not index foreign key columns automatically. These support the joins
-- used throughout the course (Week 06 explains why they matter).
CREATE INDEX idx_employees_department ON employees (department_id);
CREATE INDEX idx_employees_manager    ON employees (manager_id);
CREATE INDEX idx_products_category    ON products (category_id);
CREATE INDEX idx_orders_customer      ON orders (customer_id);
CREATE INDEX idx_orders_employee      ON orders (employee_id);
CREATE INDEX idx_order_items_product  ON order_items (product_id);
CREATE INDEX idx_payments_order       ON payments (order_id);

-- -----------------------------------------------------------------------------
-- legacy_orders: a flat export from the store's pre-2023 system, one row per order line.
-- It is deliberately NOT normalised (Week 05 cleans it up). customer_phones can hold several
-- numbers separated by ';'. Nothing references it, and it references nothing.
-- -----------------------------------------------------------------------------
CREATE TABLE legacy_orders (
    order_ref        VARCHAR(10)    NOT NULL,
    order_date       DATE           NOT NULL,
    customer_email   VARCHAR(100)   NOT NULL,
    customer_name    VARCHAR(100)   NOT NULL,
    customer_city    VARCHAR(50),
    customer_phones  VARCHAR(100),
    sales_rep        VARCHAR(50),                    -- NULL = online order
    rep_office       VARCHAR(50),
    product_sku      VARCHAR(20)    NOT NULL,
    product_name     VARCHAR(100)   NOT NULL,
    category         VARCHAR(50)    NOT NULL,
    unit_price       NUMERIC(10,2)  NOT NULL,
    quantity         INTEGER        NOT NULL,
    PRIMARY KEY (order_ref, product_sku)
);

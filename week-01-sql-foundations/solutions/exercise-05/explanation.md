# Exercise 5 - Explanation

## 5.1: the table design, decision by decision

```sql
CREATE TABLE product_reviews (
    review_id    BIGINT       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id   INTEGER      NOT NULL REFERENCES products (product_id),
    customer_id  INTEGER      NOT NULL REFERENCES customers (customer_id),
    rating       SMALLINT     NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_text  TEXT,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_review_per_customer UNIQUE (product_id, customer_id)
);
```

| Decision | Why |
| --- | --- |
| `GENERATED ALWAYS AS IDENTITY` | SQL-standard auto-increment. `ALWAYS` stops applications inventing their own ids. `SERIAL` still works but is legacy PostgreSQL syntax |
| `BIGINT` id | Costs 4 extra bytes per row and removes the risk of running out of ids at 2.1 billion, a real outage that has hit large companies |
| `NOT NULL` on the foreign keys | A review with no product makes no sense. A nullable foreign key means "optional relationship" |
| `CHECK (rating BETWEEN 1 AND 5)` | The rule lives in one place and protects every writer, including manual fixes |
| `TIMESTAMPTZ` | Stores an absolute instant. Reviews come from many time zones |
| Named `UNIQUE` constraint | Error messages and migrations refer to it by a readable name |
| `review_text` nullable | A rating without text is a legitimate review |

**Alternative design**: since a customer reviews a product at most once, `(product_id, customer_id)` could
be the primary key and `review_id` dropped. Both are defensible. A surrogate key is simpler to reference
from other tables (review photos, helpful-votes) and makes it easier to relax the rule later.

**Index note**: the `UNIQUE (product_id, customer_id)` constraint creates an index that also serves
"reviews for product X." It does not serve "reviews by customer Y," because `customer_id` is the second
column. Week 06 explains why column order in a composite index matters.

## 5.2: multi-row insert with `RETURNING`

One `INSERT` with four `VALUES` rows is one round trip and one transaction: either all four rows are
inserted or none are. `RETURNING` (PostgreSQL, SQLite, MariaDB; SQL Server uses `OUTPUT`) gives back the
generated ids without a second query, and without the race condition of "insert, then select the max id."

## 5.3: reading the errors

| Insert | Error (abridged) | Constraint |
| --- | --- | --- |
| rating 6 | `violates check constraint "product_reviews_rating_check"` | `CHECK` |
| product 999 | `violates foreign key constraint "product_reviews_product_id_fkey"` | `REFERENCES` |
| customer 1 reviews product 1 again | `duplicate key value violates unique constraint "uq_review_per_customer"` | `UNIQUE` |
| no rating | `null value in column "rating" ... violates not-null constraint` | `NOT NULL` |
| explicit review_id | `cannot insert a non-DEFAULT value into column "review_id"` | `GENERATED ALWAYS` |

Notice the names PostgreSQL generated for unnamed constraints (`product_reviews_rating_check`) versus the
one you named. In production, applications often map constraint names to user-facing messages ("You have
already reviewed this product"), so readable names matter.

Also notice that **failed inserts still consumed identity values**: the two surviving reviews keep ids 1
and 2, but the next successful insert would not get 5. Sequences are not transactional. Never assume
identity values are gap-free; never use them as invoice numbers that legally must be consecutive.

## 5.4: the transaction habit

```sql
SELECT COUNT(*) FROM products WHERE category_id = 4;   -- 4

BEGIN;
UPDATE products SET unit_price = ROUND(unit_price * 1.10, 2) WHERE category_id = 4 RETURNING ...;
ROLLBACK;
```

The sequence of count first, then change inside a transaction, then inspect, then decide, is what experienced
engineers do on production data. It costs 30 seconds and prevents the "I updated every row" incident.

Two details:

- `ROUND(..., 2)`: the column is `NUMERIC(10,2)`, so PostgreSQL would round anyway, but being explicit
  documents that rounding was intended and chooses where it happens.
- While a transaction holds an uncommitted `UPDATE`, it holds **row locks**. Other sessions trying to
  update those rows will wait. Do not open a transaction on production and go to lunch. Week 07 covers
  this.

## 5.5: preview, then delete

Writing `SELECT ... WHERE rating < 3` first and then changing `SELECT ...` to `DELETE` with the **same**
`WHERE` clause is the safest manual workflow. `DELETE ... RETURNING` also gives you a record of what was
removed.

## 5.6: DROP versus TRUNCATE versus DELETE

`DROP TABLE` removes the table and its data, indexes, constraints and permissions. If you only wanted the
rows gone, `TRUNCATE product_reviews RESTART IDENTITY` would empty it and reset the id counter.

# Exercise 2 - Explanation

Normalising is mechanical once the functional dependencies are known: **one table per determinant**,
containing the determinant as its key and everything that depends on it.

## From dependencies to tables

| Functional dependency | Table | Key |
| --- | --- | --- |
| `email -> full_name, city` | `customers` | `email` (plus a surrogate `customer_id`) |
| `email ->> phone` (one customer, many phones) | `customer_phones` | `(customer_id, phone)` |
| `sales_rep -> office` | `sales_reps` | `name` (plus `rep_id`) |
| `product_sku -> product_name, category` | `products` | `product_sku` |
| `order_ref -> order_date, customer, sales_rep` | `orders` | `order_ref` |
| `(order_ref, product_sku) -> quantity, unit_price` | `order_lines` | `(order_ref, product_sku)` |

```mermaid
erDiagram
    customers ||--o{ customer_phones : has
    customers ||--o{ orders : places
    sales_reps |o--o{ orders : "sells (NULL = online)"
    orders ||--|{ order_lines : contains
    products ||--o{ order_lines : "appears in"
```

Check each normal form:

- **1NF**: phones are rows, not a packed string.
- **2NF**: no non-key column depends on part of a composite key. The only composite keys are
  `order_lines (order_ref, product_sku)`, where quantity and price need both columns, and
  `customer_phones`, which has no non-key columns.
- **3NF**: no non-key column depends on another non-key column. `office` moved out of the order into
  `sales_reps`; `full_name` and `city` moved out of the order into `customers`.
- **BCNF**: every determinant is a candidate key of its table. That holds here, so the result is BCNF.
  3NF and BCNF only differ when a table has overlapping composite candidate keys, which is rare in
  practice (see `01-concepts.md`, Part 3).

## 2.1, 2.3, 2.5: choosing one value out of many (survivorship)

Normalising forces a decision the old design postponed: when copies disagree, which is true? This is
a **business** rule. Here it is "the latest order wins", implemented with `DISTINCT ON`:

```sql
SELECT DISTINCT ON (LOWER(customer_email))
       LOWER(customer_email) AS email, customer_name AS full_name, customer_city AS city
FROM   legacy_orders
ORDER  BY LOWER(customer_email), order_date DESC, order_ref DESC;
```

`DISTINCT ON (key)` keeps the **first** row of each key group in `ORDER BY` order, so the leading
`ORDER BY` columns must match the `DISTINCT ON` expressions, followed by the columns that decide which
row is first. `order_ref DESC` breaks ties, so the result is deterministic. The portable version is
`ROW_NUMBER() OVER (PARTITION BY LOWER(customer_email) ORDER BY order_date DESC, order_ref DESC) = 1`
from Week 04.

Note that the rule picks values from **one** row, so `full_name` and `city` come from the same order.
Taking `MAX(customer_name)` and `MAX(customer_city)` independently could combine values that never
appeared together.

Other rules are equally valid: the most frequent value, the value from the most trusted source, or a
manual review queue for conflicts. Whatever you choose, write it down. Data migrations are where
silent, unreviewable decisions creep in.

## 2.2: splitting a multi-valued column

```sql
SELECT DISTINCT LOWER(lo.customer_email) AS email, TRIM(p.phone) AS phone
FROM   legacy_orders AS lo
CROSS  JOIN LATERAL unnest(string_to_array(lo.customer_phones, ';')) AS p (phone)
WHERE  TRIM(p.phone) <> '';
```

`string_to_array` turns `'98200 11111; 98200 22222'` into an array, `unnest` turns the array into
rows, and `TRIM` drops the space after the separator. `string_to_array(NULL, ';')` is NULL, and
unnesting NULL yields no rows, so Sam and Maria simply have no phones. That is the correct
representation of "no phone": absence of rows, not a NULL. The `WHERE` guards against `'a;;b'` or a
trailing `;`. `regexp_split_to_table(customer_phones, '\s*;\s*')` does the split and most of the trim
in one step.

## 2.4: aggregating the header

`GROUP BY order_ref` with `MIN(order_date)` takes the earliest date where L-1005's lines disagree.
`MIN` on the customer and rep is just a way to pick the single value each order has; if they could
disagree, a survivorship rule would be needed here too. Exercise 1.5 showed they do not.

## 2.7: the load, and proving it was lossless

Load parents before children (customers, reps and products, then orders, then lines) so every
foreign key has something to point at. The child loads translate natural keys into surrogate keys by
joining: `JOIN legacy_clean.customers c ON c.email = LOWER(lo.customer_email)`.

A decomposition is **lossless** when joining the pieces gives back exactly the original information.
The second acceptance query proves it for the facts that were never in conflict:

```sql
SELECT * FROM original EXCEPT SELECT * FROM rebuilt   -- 0 rows
UNION ALL
SELECT * FROM rebuilt  EXCEPT SELECT * FROM original  -- 0 rows
```

Both directions matter: a join that **adds** rows (for example a customer join without a unique key)
is as wrong as one that loses them. Conflicting columns (Anita's old name) cannot round-trip by
design. That information was resolved on purpose and should be recorded in the migration notes.

Design notes on the DDL:

- `CHECK (email = LOWER(email))` plus `UNIQUE (email)` makes the case-variant duplicate impossible.
  The alternative, a unique index on `LOWER(email)` with the raw value stored, keeps the user's
  original spelling for display. Choose based on whether the original spelling matters.
- `GENERATED ALWAYS AS IDENTITY` surrogate keys for customers and reps. Emails and names change;
  primary keys should not. Products keep `product_sku` as their key because a SKU is a stable,
  business-issued identifier.
- `ON DELETE CASCADE` only where the child is part of its parent (phones of a customer, lines of an
  order).
- Indexes on the foreign key columns (`orders.customer_id`, `order_lines.product_sku`): PostgreSQL
  does not create them automatically, and without them deleting a parent row scans the whole child
  table (Week 06).

## Common mistakes

- Choosing each attribute's survivor independently (`MAX(name)`, `MAX(city)`), creating combinations
  that never existed.
- Forgetting the tie-breaker in `DISTINCT ON`, making the load non-deterministic.
- Splitting phones but keeping the surrounding spaces, so `'98200 22222'` and `' 98200 22222'` become
  two different numbers.
- Moving `unit_price` into `products` because "it depends on the product". It depends on the sale.
- Loading children before parents, then disabling foreign keys "temporarily" to make it work.

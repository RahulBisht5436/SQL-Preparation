# Exercise 5 - Explanation

Extending a schema that already holds data is most of real-world database design. The new design
has to be correct, and it also has to be reachable from the current one without breaking the
application that is running today.

## 5.1 and 5.2: let the data justify the design

- **5.1** returns 34 (customer, product) pairs from delivered orders: exactly the reviews that may
  carry a "verified purchase" badge. It is also the definition you will reuse in the view below.
- **5.2** shows products 1, 2, 8 and 10 were sold at two different prices. The single column
  `products.unit_price` cannot answer "what did product 1 cost in September 2023?". Order lines
  remember the price charged, but nothing remembers the **list** price over time. That is the argument
  for effective-dated prices.

## 5.3: variants

```mermaid
erDiagram
    products ||--|{ product_variants : "comes in"
    product_variants ||--o{ product_prices : "priced in"
    currencies ||--o{ product_prices : "denominates"
    product_variants ||--o{ wishlist_items : "saved in"
    customers ||--o{ wishlist_items : saves
    customers ||--o{ product_reviews : writes
    products ||--o{ product_reviews : "reviewed in"
```

Key decisions:

- **Every product gets a default variant** (backfilled from `products`, carrying its `stock_qty`).
  Then stock, prices, wishlists and eventually order lines can all reference a variant, with no
  "product without variants" special case in the code. A partial unique index guarantees exactly one
  default per product.
- **Attributes as JSONB.** The attributes that distinguish variants differ by category (colour for a
  mouse, size for a T-shirt, capacity for a phone). Three options:

| Option | Pros | Cons |
| --- | --- | --- |
| Columns (`colour`, `size`, ...) | Typed, constrainable, simple queries | Mostly NULL; a migration for every new attribute |
| Attribute/value table (EAV) | Fully flexible | No types, painful queries, weak constraints |
| `JSONB` object | Flexible, indexable (GIN), one column | Weaker typing; constraints need `CHECK`s on expressions |

  JSONB is the pragmatic choice for a small set of display attributes that vary by category. The
  `CHECK (jsonb_typeof(attributes) = 'object')` and `UNIQUE (product_id, attributes)` keep it honest
  (JSONB equality ignores key order and whitespace, so `{"a":1,"b":2}` equals `{"b":2,"a":1}`). If an
  attribute starts driving business logic (shipping weight, tax category), promote it to a real column.

## 5.4: effective-dated, multi-currency prices

```sql
CREATE TABLE product_prices (
    variant_id    INTEGER        NOT NULL REFERENCES product_variants ON DELETE CASCADE,
    currency      CHAR(3)        NOT NULL REFERENCES currencies,
    amount        NUMERIC(12,2)  NOT NULL CHECK (amount >= 0),
    valid_during  DATERANGE      NOT NULL CHECK (NOT isempty(valid_during)),
    EXCLUDE USING gist (variant_id WITH =, currency WITH =, valid_during WITH &&)
);
```

- **One range column instead of `valid_from` / `valid_to`.** The exclusion constraint (Exercise 4.6)
  makes overlapping prices impossible, so "the price on date D" (`valid_during @> D`) can never return
  two rows. With two date columns, you would need a trigger to guarantee that.
- **Open upper bound = current price.** `DATERANGE('2023-01-01', NULL)` is unbounded above. A price
  change closes the current range (`UPPER_INF(valid_during)` finds it) and inserts the new one, in one
  transaction.
- **Currency is a lookup table**, not a `CHECK` list, because currencies carry data (`minor_units`: JPY
  has no cents) and the set changes. `CHAR(3)` matches ISO 4217 codes; the `CHECK` enforces the format.
- **`NUMERIC`, never `FLOAT`, for money.** Floating point cannot represent `0.10` exactly. Store the
  amount with its currency. Convert currencies with dated exchange rates at query time, not by
  storing converted copies that drift.
- PostgreSQL 18 adds temporal keys, `PRIMARY KEY (variant_id, currency, valid_during WITHOUT
  OVERLAPS)`, which declare the same rule directly (still backed by a GiST index and btree_gist). The
  exclusion constraint works on every version this course supports.

## 5.5: reviews and "verified purchase"

The primary key `(customer_id, product_id)` gives "one review per customer per product" for free.
Verified purchase is **derived**: a view computes it with `EXISTS` over delivered orders.

| Approach | Trade-off |
| --- | --- |
| Compute in a view (solution) | Always correct; costs a lookup per review on read |
| Store `verified BOOLEAN`, set on insert | Fast to read; goes stale if an order is later returned |
| Forbid unverified reviews entirely (trigger) | Strong rule, but blocks legitimate gifts and in-store purchases |

Start with the derived version. Denormalise into a stored column only when reads are measured to be
too slow, and then decide who keeps it correct (a trigger on orders, or a periodic job).

## 5.6: wishlists

A pure junction table `(customer_id, variant_id)` with a timestamp. It references the **variant**,
not the product, because "I want the blue one" is the actual intent. The composite primary key
prevents duplicates, and the extra index on `variant_id` supports "who wishlisted this?" queries and
the foreign key.

## What is still to do (and why it is a separate migration)

`order_items` still references `products`. Moving it to variants means adding a nullable
`variant_id`, backfilling it with each product's default variant, then making it `NOT NULL`. That is
exactly the expand-and-contract sequence of Exercise 6. Shipping it separately keeps each change
small and reversible.

## Common mistakes

- Adding variant columns to `products` (`colour_1`, `colour_2`): the repeating group again.
- Price history with `valid_from` / `valid_to` and no overlap protection, so a date can have two
  prices.
- `FLOAT` or `REAL` for money, or amounts without a currency.
- Storing derived flags (verified purchase, review counts) without a plan for keeping them correct.
- Changing `order_items` in the same release as introducing variants.

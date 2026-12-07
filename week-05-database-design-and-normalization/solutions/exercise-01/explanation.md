# Exercise 1 - Explanation

Normalisation starts with evidence. Before redesigning anything, prove that the current design lets
the data contradict itself. Every query in this exercise has the same shape:

```sql
SELECT determinant, COUNT(DISTINCT dependent) AS versions
FROM   legacy_orders
GROUP  BY determinant
HAVING COUNT(DISTINCT dependent) > 1;
```

This tests a **functional dependency** (FD), written `determinant -> dependent`: "for one value of the
determinant there is exactly one value of the dependent". Rows returned are values where the FD is
broken **in the data**. Note the asymmetry: an empty result does not prove the FD is a business rule
(the data may just not have broken it yet). Only the business can tell you that "a SKU has one name".
The query can only show where the data already contradicts it.

## 1.1 and 1.2: the customer

`LOWER(customer_email) -> customer_name, customer_city` fails twice:

| Customer | What the data says | Why |
| --- | --- | --- |
| `anita.d@example.com` | `Anita Desai` on L-1005, `Anita Desai-Rao` on L-1008 | She changed her name; the old lines kept the old one |
| `priya.n@example.com` | `Mumbai` on L-1002, `Pune` on L-1006 | She moved; the old lines kept the old city |

Neither row is "wrong" when it was written. The problem is structural: the customer's *current* name
is stored many times, so it can only be updated by updating every copy (an **update anomaly**).

1.2 groups by `LOWER(email)` but counts distinct **raw** emails. `Ravi.K@example.com` and
`ravi.k@example.com` are one person split in two by a case-sensitive comparison. Email local parts are
technically case-sensitive (RFC 5321), but virtually every provider treats them case-insensitively, and
the business wants one customer. The fix belongs in the schema: store a normalised form and enforce
uniqueness on it (Exercise 4.5 and Exercise 6.2).

Grouping by `LOWER(customer_email)` matters in 1.1 as well. Group by the raw email and Ravi's two
spellings become separate groups, hiding a conflict if the two "customers" had different cities.

## 1.3 to 1.5: products, reps and order headers

- `SKU-104` is `USB-C Cable 1m` and `USB C Cable 1m`; `SKU-103` is filed under `Peripherals` once and
  `Accessories` once. A report "revenue by category" double-counts nothing, but silently splits
  `SKU-103`'s revenue across two categories.
- `Kiran` sits in `Delhi` and `New Delhi`. This is the textbook **transitive dependency**:
  `order_ref -> sales_rep -> rep_office`. The office is a fact about the rep, not about the order, yet
  it is stored on every order line.
- `L-1005` has two lines with different `order_date`s. The header (`order_ref -> order_date,
  customer`) is copied onto every line, so lines of one order can disagree. This is a **partial
  dependency**: the table's key is `(order_ref, product_sku)`, but `order_date` depends on only part of
  it (`order_ref`).

## 1.6: 1NF

`customer_phones = '98200 11111; 98200 22222'` stores a list in a single column. First normal form
requires every column to hold one atomic value **as far as the database is concerned**. The test of
"atomic" is practical: do you ever need to search, constrain, join or update a part of the value? Here
you do (find a customer by phone, check the format, remove one number), so it violates 1NF. A string
you always use whole, such as a street address line, is atomic for your purposes even though it
contains spaces.

The fix is a child table with one row per phone (Exercise 2.2), not `phone1`, `phone2`, `phone3`
columns: a "repeating group" is the same violation, spread across columns.

## 1.7 and 1.8: the three anomalies

| Anomaly | Example in this data |
| --- | --- |
| **Update** | Priya moved to Pune. To record that, every one of her lines must be updated; L-1002 still says Mumbai, so "where does Priya live?" now has two answers. |
| **Insert** | The store adds a new product, `SKU-107`. It cannot be recorded until someone orders it, because `order_ref` is part of the primary key. The same goes for a new sales rep or a customer who signed up but has not ordered yet. |
| **Delete** | Cher appears only on `L-1010`. Delete that order (a refund, or a GDPR request about the order) and the store forgets that Cher was ever a customer. 1.7 finds the four customers in this situation. |

## Not an anomaly: `unit_price`

`SKU-101` sold at `49.00` and `47.00`. That is correct: `unit_price` is the price **charged on that
line**, so it depends on the whole key `(order_ref, product_sku)`, not on the SKU. The product's
*list* price would depend on the SKU alone and belongs in the product table. ShopSphere's own
`order_items.unit_price` makes the same distinction. Keeping the price on the line is deliberate, not
denormalisation: it records a historical fact that the product table cannot.

## Common mistakes

- Grouping by the raw email, which hides the case-variant duplicate and its conflicts.
- Using `COUNT(DISTINCT x)` without remembering it ignores NULLs: a city that is sometimes NULL is a
  conflict this query cannot see. Add `COUNT(*) FILTER (WHERE x IS NULL)` when that matters.
- Concluding from an empty result that an FD is a rule. Data shows violations, never rules.
- Calling every difference an anomaly: prices that change over time are history, not inconsistency.

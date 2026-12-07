# Exercise 5 - Explanation

`LIMIT 20 OFFSET 200000` does not jump to row 200,001. There is nothing to jump to: the database
produces rows in order and **discards** the first 200,000. Every page costs as much as all the pages
before it plus one.

## Measured on perf

Newest orders first by `order_id` (the primary key, scanned backwards), 20 rows per page:

| Page | Method | Rows read | Buffers | Time |
| --- | --- | --- | --- | --- |
| 1 | `OFFSET 0` | 20 | 6 | 0.2 ms |
| 10,001 | `OFFSET 200000` | 200,020 | ~2,800 | ~55 ms |
| 10,001 | keyset `WHERE order_id < 800001` | 20 | 7 | 0.2 ms |

Both return the same 20 rows (the solution proves it). Keyset pagination costs the same on every page.

## How keyset pagination works

Instead of a page number, the client keeps the **sort key of the last row it saw** and asks for "the
next 20 after that". With the sort `ORDER BY order_date DESC, order_id DESC`:

```sql
WHERE  (order_date, order_id) < (:last_date, :last_id)
ORDER  BY order_date DESC, order_id DESC
LIMIT  20;
```

- **The tie-breaker.** `order_date` alone is not unique: two orders placed in the same second could
  swap places between requests, so a row is shown twice or skipped. Ending the sort with a unique
  column (`order_id`) makes the order total.
- **The row comparison.** `(a, b) < (x, y)` means `a < x OR (a = x AND b < y)`: exactly "comes after
  in a DESC, DESC sort". PostgreSQL turns it into a single index range on an index over
  `(order_date, order_id)`, and stops after 20 entries. The expanded `OR` form gives the same rows but
  is harder for the planner to use as one range.
- **Mixed directions** (`order_date DESC, order_id ASC`) break the row comparison, because "after"
  means smaller in one column and larger in the other. Write it out:
  `order_date < :d OR (order_date = :d AND order_id > :id)`, with an index of matching directions
  `(order_date DESC, order_id ASC)`. Simpler: use the same direction for every column.

## 5.3: the previous page

To go back from a page whose first row is order 15, flip everything: rows **before** that key in the
display order are **greater** in it, so use `>`, sort **ascending**, take 5, then sort the result
descending again for display. The outer query re-sorts only 5 rows.

An API usually returns both cursors with each page: `next = last row's key`, `prev = first row's key`.
Encode them opaquely (for example, base64 of the values), so clients do not build them by hand and you
can change the sort later.

## The index

`CREATE INDEX ON orders (order_date DESC, order_id DESC);`, or the same columns ascending, since a
B-tree can be read in either direction. It must match the sort key column for column. If the list is
filtered (for example, one customer's orders), the filter columns come first:
`(customer_id, order_date DESC, order_id DESC)`, which is Exercise 7's history page.

On ShopSphere's 30 rows the planner still reads the table. That is correct, and it is why the
measurement is on `perf`.

## Why OFFSET is also wrong under writes

With `OFFSET`, a page is defined by **position**. If a new order arrives while a user is on page 3,
every row shifts down one place, and page 4 starts with the row the user has already seen. A deletion
makes a row disappear between pages. Keyset pages are defined by **value**, so new rows appear only
on page 1 and nothing shifts.

## What keyset cannot do

- **Jump to page 500.** There is no key for "page 500" without reading the first 499. Offer
  next/previous, "load more", or filters (a date picker) instead; users rarely need page 500.
- **Show "page 7 of 312"** cheaply. An exact `COUNT(*)` over a large filtered set costs a scan of its
  own. Show an estimate, or "more than 1,000".

When `OFFSET` is acceptable: small, bounded result sets, and admin screens where deep pages are rare.
Many APIs cap `OFFSET` (say at 10,000) and require keyset beyond it.

## Common mistakes

- No tie-breaker in the sort.
- Using the row comparison with mixed sort directions.
- An index that does not match the sort, so every page sorts the whole filtered set.
- Building cursors from a non-unique column.
- Batch jobs that walk a table with `OFFSET` (Week 05 Exercise 6: batches are key ranges).

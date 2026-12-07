# Exercise 7 - Explanation

The schema you normalised all week is designed for **writes**: each fact in one place, so updates
are cheap and consistent. Analytics has the opposite workload: few writes (a nightly load), huge
reads that scan and aggregate millions of rows along a handful of business dimensions. Dimensional
modelling (Ralph Kimball's star schema) is designed for that.

## The star

```mermaid
erDiagram
    dim_date ||--o{ fact_sales : "when"
    dim_customer ||--o{ fact_sales : "who"
    dim_product ||--o{ fact_sales : "what"
    fact_sales {
        int order_id "degenerate dimension"
        int product_key FK
        int customer_key FK
        int date_key FK
        int quantity
        numeric revenue
        numeric cost
    }
```

- **Facts** are the measurements of a business process: one row per event at a declared **grain**,
  holding numeric, ideally additive measures (`quantity`, `revenue`, `cost`).
- **Dimensions** are the context you filter and group by: who, what, when. They are wide, descriptive,
  and deliberately **denormalised**: `dim_product` contains both `category` and `top_category`,
  flattening ShopSphere's category tree so that no query needs a recursive CTE or a chain of joins.
  (Normalising dimensions into sub-tables is a "snowflake" schema. It saves little space and costs a
  join in every query.)

## 7.1: the date dimension

Why a table for dates, when `order_date` already contains the date? Because the business slices by
attributes that are tedious or impossible to derive inline: fiscal quarters, public holidays, "is a
weekend", promotional periods. One row per day is tiny (3,653 rows for ten years), and every report
uses the same definitions.

- `date_key` is an integer `YYYYMMDD`: readable in raw data and naturally sorted. It is the one
  common exception to "surrogate keys carry no meaning".
- `TO_CHAR(d, 'FMMonth')`: `'Month'` pads to 9 characters (`'May      '`); the `FM` prefix removes the
  padding. A classic source of "why doesn't `month_name = 'May'` match?".
- `EXTRACT(ISODOW ...)` numbers Monday 1 to Sunday 7 (ISO 8601). `EXTRACT(DOW ...)` numbers Sunday 0
  to Saturday 6. State which one you use.

## 7.2: the grain

The grain is **one product on one order** (one order line). Declare it first, before choosing
columns: every measure must be true at that grain. 43 completed order lines give 43 fact rows, summing
to the familiar `18738.25`.

- `revenue` and `cost` are **additive**: they can be summed along any dimension. Ratios such as
  margin percentage are not additive. Store the components and compute the ratio after summing:
  `SUM(revenue - cost) / SUM(revenue)`, never `AVG(margin_pct)`.
- `order_id` stays in the fact table without a dimension: a **degenerate dimension**. It is useful for
  drill-down and for counting orders (`COUNT(DISTINCT order_id)`), but has no attributes of its own
  (the order's date, customer and status are already captured).
- `cost` uses today's `products.unit_cost` because the source has no cost history. The fact table is
  only as good as its sources, and this is worth raising upstream: snapshot `unit_cost` onto the order
  line at sale time, exactly as `unit_price` already is.

## 7.3: surrogate keys and slowly changing dimensions

The dimensions get their own surrogate keys (`customer_key`, `product_key`) instead of reusing
`customer_id`. That is what makes **history** possible: one customer can have several dimension rows,
one per version.

| SCD type | On change | Effect on history |
| --- | --- | --- |
| Type 1 | Overwrite the attribute | History is restated: all past sales move to the new city |
| Type 2 | Close the current row, insert a new one with a new key | Past sales stay with the old city |
| Type 3 | Keep `previous_city` in a column | Only one level of history |

The fact load joins to the version valid on the order date:

```sql
JOIN mart.dim_customer dc ON dc.customer_id = o.customer_id
                         AND o.order_date::DATE >= dc.valid_from
                         AND o.order_date::DATE <  dc.valid_to
```

`valid_to = '9999-12-31'` for the current row avoids `NULL` handling in that join, and the partial
unique index `(customer_id) WHERE is_current` guarantees one current version per customer.

Unknown values become explicit members (`'Unknown'` city, `'Uncategorised'` product) rather than
NULLs, so every `GROUP BY` produces a labelled bucket. Many warehouses also add an "unknown" row with
key `-1` to every dimension, so facts with a missing reference still join.

## 7.4: star queries

Every query has the same shape: facts, joined to the dimensions you need, grouped by dimension
attributes:

```sql
SELECT d.year, p.top_category, SUM(f.revenue) AS revenue, SUM(f.revenue - f.cost) AS margin
FROM   mart.fact_sales f
JOIN   mart.dim_date    d ON d.date_key = f.date_key
JOIN   mart.dim_product p ON p.product_key = f.product_key
GROUP  BY d.year, p.top_category;
```

Compare it with Week 04 Exercise 6.1, which needed a self-join on categories and conditional
aggregation over the OLTP tables. Same numbers (Electronics `12045.70` and `4817.10`), but the star
version is simpler, and BI tools generate this shape automatically. Columnar warehouses (Snowflake,
BigQuery, Redshift, ClickHouse, or DuckDB locally) execute it very fast because they read only the
columns used.

## 7.5: a type 2 change in practice

Close the current row (`valid_to = '2025-01-01'`, `is_current = FALSE`), then insert the new version.
The order matters: the partial unique index would reject a second current row. Customer 1's 8
existing facts keep pointing at the Mumbai version. Revenue "by city" for 2024 is unchanged, as it
should be, while a 2025 sale would be attributed to Hyderabad.

## OLTP vs OLAP at a glance

| | OLTP (Weeks 01-05) | OLAP (star schema) |
| --- | --- | --- |
| Optimised for | Many small reads and writes | Few huge scans and aggregations |
| Design | Normalised (3NF/BCNF) | Denormalised dimensions around a fact table |
| Keys | Natural or surrogate | Surrogate, with history (SCD) |
| Updated by | The application, continuously | Batch or streaming loads (ETL/ELT) |
| Typical engine | PostgreSQL, MySQL, SQL Server | Snowflake, BigQuery, Redshift, ClickHouse |

## Common mistakes

- Not declaring the grain, then mixing order-level and line-level measures (for example, the order's
  shipping fee repeated on every line, then summed).
- Storing non-additive measures (percentages, averages) and summing them.
- Joining facts to the **current** dimension row by natural key, which silently restates history.
- NULL attributes in dimensions, producing unlabelled groups.
- Reusing the OLTP schema for heavy analytics and wondering why the application slows down.

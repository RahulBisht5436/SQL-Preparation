# Exercise 7 - Explanation

RFM (recency, frequency, monetary) is a long-established customer segmentation used in retail and
e-commerce marketing. It needs only order history, and it combines the week's tools: aggregation into a
per-customer CTE, `NTILE` scores, and a `CASE` on top.

## The pipeline

```mermaid
graph LR
    A["orders + order_items<br/>completed only"] --> B["rfm CTE<br/>1 row per customer:<br/>recency_days, frequency, monetary"]
    B --> C["scored<br/>NTILE(3) per measure"]
    C --> D["segmented<br/>CASE rules in priority order"]
    D --> E["GROUP BY segment"]
```

## 7.1: the measures and scores

```sql
DATE '2025-01-01' - MAX(o.order_date)::date AS recency_days,
COUNT(DISTINCT o.order_id)                  AS frequency,
ROUND(SUM(line), 2)                         AS monetary
```

- **Fixed "today"**: `CURRENT_DATE` would make the result change every day, which breaks tests,
  reproducibility and the lab checker. In production, pass the as-of date as a parameter so a report can
  be re-run for any past date.
- **`COUNT(DISTINCT o.order_id)`**: the join to `order_items` produces one row per line, so `COUNT(*)`
  would count lines, not orders. This is the Week 02 grain lesson again.
- **Score direction**: `NTILE(3) OVER (ORDER BY recency_days DESC, ...)` puts the **longest** time since
  the last order in bucket 1, so the most recent customers get 3. Frequency and monetary sort ascending,
  so the most frequent and highest spending get 3. Getting a direction backwards is the most common bug.
- **Deterministic ties**: `customer_id` as the last sort key makes the bucket boundaries reproducible.

## 7.2: segments

```sql
CASE
    WHEN r_score = 3 AND m_score = 3  THEN 'Champion'
    WHEN f_score = 3                  THEN 'Loyal'
    WHEN r_score = 1 AND m_score >= 2 THEN 'At risk'
    ELSE 'Other'
END
```

`CASE` returns the **first** matching branch, so the order of the rules is part of the business logic.
Customer 1 (r 3, f 3, m 3) matches both Champion and Loyal, and is a Champion because that rule comes
first.

Result: Other 7, At risk 3, Loyal 3, Champion 1.

**Why Neha Gupta (customer 2) is "At risk"**: she is the third-highest spender (2356.10, m 3), but her
last completed order was 471 days before the as-of date (r 1). Her November 2024 order is still pending,
so it does not count yet. In plain words: "a valuable customer who has not completed a purchase in over
a year." That is exactly who a win-back campaign targets, and the pending order is worth flagging to the
person reading the report.

## The weakness of `NTILE` here

`NTILE` splits rows into equal-sized buckets **regardless of values**. Nine of the 14 customers have
exactly one completed order, so they fill the whole first frequency bucket (5 rows) and four of the five
places in the second. Which one-order customers get `f_score` 1 and which get 2 is decided only by
`customer_id`. The score looks precise but carries no information there.

Better options for low-cardinality measures:

| Option | How | Trade-off |
| --- | --- | --- |
| Business thresholds | `CASE WHEN frequency >= 3 THEN 3 WHEN frequency = 2 THEN 2 ELSE 1 END` | Explainable and stable; needs agreement on cut-offs |
| Percentile of the value | `LEAST(3, 1 + FLOOR(3 * PERCENT_RANK() OVER (ORDER BY frequency)))` | Equal values get equal scores, but buckets become unequal: here 9 customers score 1, none score 2 and 5 score 3 |

`NTILE` remains a reasonable choice for continuous measures such as monetary value, where exact ties
are rare. In a real project, choose with the marketing team and document the rule.

## Production considerations

- **Scale**: one pass over the order history, three sorts for the three `NTILE`s. On hundreds of
  millions of orders, compute the per-customer `rfm` table incrementally (for example nightly) instead
  of from scratch for every dashboard view.
- **Stability**: quantile scores are relative. A customer's score can change without them doing
  anything, because other customers did. Snapshot scores with their as-of date if campaigns depend on
  them.
- **Privacy**: segment labels such as "At risk" are customer profiling. Store them with the same access
  controls as the underlying personal data, and do not export identifiable segment lists more widely
  than the campaign needs.

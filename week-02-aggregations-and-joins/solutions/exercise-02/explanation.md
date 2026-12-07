# Exercise 2 - Explanation

## 2.1: the NULL group

`GROUP BY department_id` puts Tanvi, whose department is NULL, into her own group. Grouping treats all
NULLs as one group, even though `NULL = NULL` is not true in a `WHERE` clause. `ORDER BY department_id NULLS
LAST` keeps that group at the bottom. In a real report you would show a label:
`COALESCE(department_id::text, 'Unassigned')`, or join to `departments` and display names (Exercise 3.6).

## 2.2: sorting by an aggregate

`ORDER BY customers DESC, country`: you can sort by the alias of an aggregate because `ORDER BY` runs after
`SELECT`. The tie-breaker (`country`) makes Singapore and UAE (1 customer each) appear in a fixed order.

## 2.3: HAVING with an expression

```sql
HAVING SUM(quantity * unit_price * (1 - discount)) > 1000
```

You cannot write `HAVING order_value > 1000` in PostgreSQL. `HAVING` is evaluated before `SELECT`, so the
alias does not exist yet. (MySQL allows it as an extension.) Repeat the expression, or wrap the query in a
subquery or CTE and filter outside.

This task deliberately uses *all* statuses. Order 29 is pending, and it is the largest. Whether it belongs
in a "big orders" list depends on the question being asked, which is why every metric needs a written
definition.

## 2.4: grouping by month

```sql
GROUP BY DATE_TRUNC('month', order_date)
```

Two things to notice:

1. **The filter is a half-open range on the raw column**, applied in `WHERE` before grouping. That keeps
   it index-friendly and correct for the 31 December order.
2. **All twelve months appear only because every month of 2024 happens to have at least one order.** If
   one month had none, it would be missing entirely, not shown as zero. Interview question 9 shows how to
   guarantee every month with `generate_series`.

## 2.5: HAVING for a group condition

```sql
GROUP BY customer_id
HAVING COUNT(*) > 2
```

This is the textbook use of `HAVING`: the condition is about the group (how many orders), so it cannot be
evaluated until the groups exist.

## 2.6: WHERE vs HAVING for a row condition

```sql
WHERE amount > 0
GROUP BY method
```

"Exclude refunds" is a condition on individual **rows**, so it belongs in `WHERE`. Putting it in `HAVING`
would not even mean the same thing: `HAVING SUM(amount) > 0` filters out *methods* whose net total is not
positive, and still includes the refunds in the sums. Filtering rows early is also cheaper, because fewer
rows reach the grouping step.

The two refunds are both negative, and both on `card` or `netbanking` payments. Run the query without the
filter and compare the totals to see the difference.

## 2.7: finding duplicates

```sql
GROUP BY salary
HAVING COUNT(*) > 1
```

`GROUP BY` + `HAVING COUNT(*) > 1` is the standard way to find duplicate values in any column or combination
of columns. You will use it constantly in data-quality checks, for example "which emails are registered more
than once?" Try `GROUP BY LOWER(email) HAVING COUNT(*) > 1` on `customers`. (No duplicates exist, but that
is the query that would find `Neha.Gupta@Gmail.com` and `neha.gupta@gmail.com` as the same person.)

`STRING_AGG(first_name, ', ' ORDER BY first_name)` lists the members of each group. The `ORDER BY` inside
the aggregate makes the list deterministic.

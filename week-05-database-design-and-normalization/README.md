# Week 05 - Database Design and Normalisation

> From "I query other people's tables" to "I can design a schema that keeps data correct, evolves
> safely, and serves the queries the product needs."

> **Status: outline.** The full concepts file, exercises and solutions will follow the format of
> Weeks 01 and 02.

## Learning outcomes

1. Model a business domain as entities, attributes and relationships, and draw an ER diagram.
2. Apply **1NF, 2NF, 3NF and BCNF**, recognise the update, insert and delete anomalies each one prevents,
   and explain 4NF and 5NF at a conceptual level.
3. Decide when to **denormalise**, and what it costs.
4. Choose between natural and surrogate keys, `BIGINT` identity and `UUID` (including UUIDv7).
5. Enforce business rules with constraints: `CHECK`, `UNIQUE` (including partial and expression unique
   indexes), foreign keys with the right `ON DELETE` behaviour, and exclusion constraints.
6. Choose data types deliberately, including `TIMESTAMPTZ`, enums vs lookup tables, and `JSONB`.
7. Plan **schema migrations** that are safe on large, live tables.

## Topic outline

### Level 1 - Foundations
- Requirements → entities → attributes → relationships
- Cardinality: one-to-one, one-to-many, many-to-many and junction tables
- Keys: candidate, primary, alternate, foreign
- The anomalies of a single wide table (update, insert, delete)
- 1NF: atomic values, no repeating groups (no `phone1`, `phone2`, `phone3`)

### Level 2 - Intermediate
- Functional dependencies, explained without heavy notation
- 2NF (partial dependencies) and 3NF (transitive dependencies), with ShopSphere examples
- BCNF and when 3NF is not enough
- Constraint design: `ON DELETE RESTRICT` vs `CASCADE` vs `SET NULL`, and their real-world consequences
- Modelling NULL deliberately: documenting meaning, avoiding "magic" NULLs
- Lookup tables vs enums vs `CHECK` constraints for status columns
- Soft delete (`deleted_at`) vs hard delete, and their effect on unique constraints

### Level 3 - Advanced and senior
- Denormalisation patterns: derived columns, counter caches, snapshots (prices on order lines),
  materialised views; consistency strategies for each
- Surrogate keys: `BIGINT` identity vs UUIDv4 vs UUIDv7/ULID (index locality, size, exposure in URLs)
- `JSONB`: when semi-structured data is the right call, and when it hides a schema you should have designed
- Temporal data: slowly changing dimensions, effective-dated rows, audit and history tables
- Multi-tenant designs: shared schema with a tenant column, schema per tenant, database per tenant
- Zero-downtime migrations: expand and contract; adding `NOT NULL` columns and foreign keys without long
  locks (`NOT VALID` then `VALIDATE CONSTRAINT`); `CREATE INDEX CONCURRENTLY`; backfills in batches
- OLTP (normalised) vs OLAP (star schema: facts and dimensions) design; introduction to dimensional modelling
- Relational vs document, key-value, wide-column and graph databases: choosing the right tool

## Planned exercises

| # | Exercise | Focus |
| --- | --- | --- |
| 1 | Spot the anomalies | A denormalised order spreadsheet; list every anomaly |
| 2 | Normalise to 3NF | Decompose it step by step, with the functional dependencies |
| 3 | Design from requirements | Design a schema for a library or clinic system; ER diagram plus DDL |
| 4 | Constraints as business rules | Partial unique index, exclusion constraint for overlapping bookings, `ON DELETE` choices |
| 5 | Extend ShopSphere | Add product variants, wishlists, reviews and multi-currency prices |
| 6 | A safe migration | Plan and script splitting `customers.full_name` on a 50M-row table without downtime |
| 7 | Mini-capstone | Design a star schema for ShopSphere sales analytics and load it with SQL |

## Planned interview questions

- Explain 1NF, 2NF and 3NF with an example
- What is denormalisation, and when would you do it?
- Natural vs surrogate keys; UUID vs auto-increment
- Design a schema for Twitter / Uber / a hotel booking system (classic design rounds)
- Senior: how do you add a `NOT NULL` column to a billion-row table?
- Staff: multi-tenancy strategies and their isolation, cost and operational trade-offs

## Starter resources

| Resource | Type | Link |
| --- | --- | --- |
| Database Design Course - freeCodeCamp | Video | https://www.youtube.com/watch?v=ztHopE5Wnpc |
| Learn Database Normalization - 1NF, 2NF, 3NF, 4NF, 5NF - Decomplexify | Video | https://www.youtube.com/watch?v=GFQaEYEc8_8 |
| 7 Database Paradigms - Fireship | Video | https://www.youtube.com/watch?v=W2Z7fbCLSTw |
| SQL vs NoSQL Explained - Be A Better Dev | Video | https://www.youtube.com/watch?v=ruz-vK8IesE |
| PostgreSQL docs: data definition (constraints, schemas, partitions) | Docs | https://www.postgresql.org/docs/current/ddl.html |
| PostgreSQL docs: JSON types | Docs | https://www.postgresql.org/docs/current/datatype-json.html |
| PostgreSQL wiki: Don't Do This | Article | https://wiki.postgresql.org/wiki/Don%27t_Do_This |
| *SQL Antipatterns* by Bill Karwin | Book | Pragmatic Bookshelf |
| *Designing Data-Intensive Applications* by Martin Kleppmann, chapters 2 and 3 | Book | O'Reilly |

---

Previous: [Week 04](../week-04-window-functions-and-analytics/README.md) | Up: [Course index](../index/README.md) |
Next: [Week 06 - Indexing and Query Optimisation](../week-06-indexing-and-query-optimization/README.md)

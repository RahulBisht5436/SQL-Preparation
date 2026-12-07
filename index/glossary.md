# Glossary

Plain-English definitions of the terms used in this course, with the week where each is covered in depth.
Terms are in alphabetical order.

| Term | Plain-English meaning | Week |
| --- | --- | :---: |
| **ACID** | The four guarantees of a transaction: Atomic (all or nothing), Consistent (rules are never broken), Isolated (concurrent transactions do not interfere), Durable (committed data survives a crash) | 07 |
| **Aggregate function** | A function that turns many rows into one value: `COUNT`, `SUM`, `AVG`, `MIN`, `MAX` | 02 |
| **Alias** | A temporary name for a column (`AS total`) or a table (`FROM orders o`) | 01 |
| **Anti-join** | Finding rows in one table that have *no* match in another ("customers who never ordered") | 02, 03 |
| **Autocommit** | A client mode where every statement is committed immediately as its own transaction | 01, 07 |
| **B-tree** | The default index structure: a balanced, sorted tree that finds a value in a few page reads | 06 |
| **BCNF** | Boyce-Codd Normal Form, a stricter version of 3NF | 05 |
| **Cardinality** | (1) The number of rows. (2) The type of relationship: one-to-one, one-to-many, many-to-many | 02, 05 |
| **Cartesian product** | Every row of one table paired with every row of another. What a `CROSS JOIN` produces | 02 |
| **CDC** | Change Data Capture: streaming every change made to a database to other systems | 08 |
| **Collation** | The rules a database uses to compare and sort text, including case sensitivity | 01 |
| **Constraint** | A rule the database enforces on data: `PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `NOT NULL`, `CHECK` | 01, 05 |
| **Correlated subquery** | A subquery that refers to a column of the outer query, so it is (logically) evaluated per outer row | 03 |
| **Covering index** | An index that contains every column a query needs, so the table itself is never read | 06 |
| **CTE** | Common Table Expression: a named subquery defined with `WITH name AS (...)` | 03 |
| **DCL / DDL / DML / DQL / TCL** | The SQL sub-languages: permissions / structure / data changes / queries / transactions | 01 |
| **Deadlock** | Two transactions each waiting for a lock the other holds. The database kills one of them | 07 |
| **Declarative** | Describing *what* result you want rather than *how* to compute it | 01 |
| **Denormalisation** | Deliberately storing data redundantly to make reads faster or simpler, at the cost of keeping copies consistent | 05 |
| **Derived table** | A subquery used in `FROM` as if it were a table | 02, 03 |
| **Dirty read** | Reading another transaction's uncommitted changes | 07 |
| **EXPLAIN** | Shows the execution plan the database chose for a query. `EXPLAIN ANALYZE` also runs it and reports real timings | 01, 06 |
| **Fan-out** | Rows multiplying because of a one-to-many join, which inflates sums and counts | 02 |
| **Foreign key** | A column whose values must exist as a key in another table | 01 |
| **Frame (window frame)** | The subset of rows within a window partition that a window function looks at, for example "the previous 2 rows and this one" | 04 |
| **Functional dependency** | When one column's value determines another's (a customer id determines the customer's name) | 02, 05 |
| **Grain** | What one row of a result represents: one order, one order line, one customer per month | 02 |
| **Half-open range** | A range that includes its start and excludes its end: `>= start AND < end`. The correct way to filter timestamps | 01 |
| **Hash join** | A join algorithm that builds a hash table from one input and probes it with the other | 02, 06 |
| **Idempotent** | An operation that has the same effect whether it runs once or several times | 07 |
| **Index** | A separate data structure that lets the database find rows without reading the whole table | 06 |
| **Isolation level** | How strictly concurrent transactions are separated: Read Committed, Repeatable Read, Serializable | 07 |
| **Join** | Combining rows from two tables that satisfy a condition | 02 |
| **Keyset pagination** | Paging by "rows after the last one I saw" (`WHERE id > :last`) instead of `OFFSET`. Fast at any depth | 01, 06 |
| **Lost update** | Two transactions read the same value, both modify it, and one overwrites the other's change | 07 |
| **Materialised view** | A view whose result is stored and refreshed on demand, trading freshness for speed | 08 |
| **Merge join** | A join algorithm that walks two inputs sorted on the join key | 02, 06 |
| **MVCC** | Multi-Version Concurrency Control: keeping several versions of a row so that readers and writers do not block each other | 07 |
| **Nested loop join** | A join algorithm that, for each row of one input, looks up matches in the other | 02, 06 |
| **Normalisation** | Organising tables so each fact is stored once, preventing update, insert and delete anomalies | 05 |
| **NULL** | A marker meaning "unknown" or "not applicable". It is not zero and not an empty string | 01 |
| **OLTP / OLAP** | Online Transaction Processing (many small reads and writes) vs Online Analytical Processing (large scans and aggregations) | 05, 08 |
| **Optimizer / planner** | The part of the database that chooses how to execute a query | 01, 06 |
| **Partitioning** | Splitting one large table into smaller physical pieces (for example one per month) that still behave as one table | 08 |
| **Phantom read** | Re-running a query in the same transaction and seeing new rows that another transaction inserted | 07 |
| **PITR** | Point-In-Time Recovery: restoring a database to its exact state at a chosen moment | 08 |
| **Primary key** | The column or columns that uniquely identify each row; unique and never NULL | 01 |
| **Recursive CTE** | A CTE that refers to itself, used to walk trees and graphs of unknown depth | 03 |
| **Replication** | Keeping copies of a database on other servers, for availability and read scaling | 08 |
| **Row-level security (RLS)** | Policies that restrict which rows each user can see or change | 08 |
| **SARGable** | "Search ARGument able": a condition written so that an index can be used (for example no function wrapped around the indexed column) | 01, 06 |
| **Schema** | (1) The structure of a database: tables, columns, constraints. (2) In PostgreSQL, a namespace that contains tables | 01, 05 |
| **Selectivity** | The fraction of rows a condition matches. Selective conditions (few rows) benefit most from indexes | 06 |
| **Self join** | Joining a table to itself, for example to pair employees with their managers | 02 |
| **Semi-join** | Returning rows from one table that have *at least one* match in another, without duplicating them (`EXISTS`) | 03 |
| **Sharding** | Splitting data across several independent database servers by a key | 08 |
| **SQL injection** | An attack where user input is executed as SQL because it was concatenated into a query string | 01, 08 |
| **Statistics** | Summary information about the data (row counts, value distributions) that the planner uses to estimate costs | 01, 06 |
| **Surrogate key** | An artificial identifier with no business meaning, such as an identity number or UUID | 05 |
| **Three-valued logic** | SQL's logic with TRUE, FALSE and UNKNOWN. Comparisons with NULL give UNKNOWN | 01 |
| **Transaction** | A group of statements that succeed or fail together | 01, 07 |
| **VACUUM** | PostgreSQL maintenance that reclaims space from old row versions left behind by MVCC | 07 |
| **View** | A saved query that can be selected from like a table | 08 |
| **WAL** | Write-Ahead Log: the journal of changes that makes durability, crash recovery and replication possible | 07, 08 |
| **Window function** | A function that computes over a set of related rows without collapsing them, such as `ROW_NUMBER()` or a running total | 04 |
| **Write skew** | An anomaly where two transactions each read overlapping data, make decisions based on it, and write different rows, together breaking a rule | 07 |

---

Back to the [course index](README.md)

# Glossary

Plain-English definitions of the terms used in this course, with the week where each is covered in depth.
Terms are in alphabetical order.

| Term | Plain-English meaning | Week |
| --- | --- | :---: |
| **ACID** | The four guarantees of a transaction: Atomic (all or nothing), Consistent (rules are never broken), Isolated (concurrent transactions do not interfere), Durable (committed data survives a crash) | 07 |
| **ADR** | Architecture Decision Record: a short document recording one design decision, the options considered, the choice and its consequences | 08 |
| **Advisory lock** | A lock on an application-chosen number rather than a row or table, used to make sure only one process does a job at a time (`pg_try_advisory_lock`) | 07 |
| **Aggregate function** | A function that turns many rows into one value: `COUNT`, `SUM`, `AVG`, `MIN`, `MAX` | 02 |
| **Alias** | A temporary name for a column (`AS total`) or a table (`FROM orders o`) | 01 |
| **Anomaly (update, insert, delete)** | The ways a table that stores several facts per row goes wrong: copies that disagree, facts that cannot be recorded alone, facts lost with an unrelated row | 05 |
| **Anti-join** | Finding rows in one table that have *no* match in another ("customers who never ordered") | 02, 03 |
| **Autocommit** | A client mode where every statement is committed immediately as its own transaction | 01, 07 |
| **BCNF** | Boyce-Codd Normal Form, a stricter version of 3NF | 05 |
| **Bitmap scan** | An index access that first collects the matching table pages, then reads each page once in physical order. Can combine several indexes (`BitmapAnd`, `BitmapOr`) | 06 |
| **Bloat** | Space in a table or index taken by dead row versions or empty pages. `VACUUM` makes it reusable; a rebuild shrinks it | 06 |
| **BRIN** | Block Range INdex: stores only the minimum and maximum of each range of pages. Tiny, and useful when a column follows the table's physical order (append-only timestamps) | 06 |
| **B-tree** | The default index structure: a balanced, sorted tree that finds a value in a few page reads | 06 |
| **Buffers** | In a plan, the number of 8 kB pages a step touched: `hit` (from PostgreSQL's cache) or `read` (from the operating system) | 06 |
| **Cardinality** | (1) The number of rows. (2) The type of relationship: one-to-one, one-to-many, many-to-many | 02, 05 |
| **Cartesian product** | Every row of one table paired with every row of another. What a `CROSS JOIN` produces | 02 |
| **CDC** | Change Data Capture: streaming every change made to a database to other systems | 08 |
| **Cohort** | A group of customers who share a starting point, such as the quarter of their first order, compared over time | 03 |
| **Collation** | The rules a database uses to compare and sort text, including case sensitivity | 01 |
| **Column privilege** | A privilege granted on specific columns only, such as `GRANT SELECT (id, name) ON sellers`, so a role cannot read the others | 08 |
| **Composite (multicolumn) index** | An index on several columns, sorted by the first, then the second, and so on. Serves queries on any leading prefix of its columns | 06 |
| **Connection pooler** | A service such as PgBouncer that shares a few database connections among many application clients, because each PostgreSQL connection is an expensive process | 08 |
| **Constraint** | A rule the database enforces on data: `PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, `NOT NULL`, `CHECK` | 01, 05 |
| **Correlated subquery** | A subquery that refers to a column of the outer query, so it is (logically) evaluated per outer row | 03 |
| **Covering index** | An index that contains every column a query needs, so the table itself is never read | 06 |
| **CTE** | Common Table Expression: a named subquery defined with `WITH name AS (...)` | 03 |
| **DCL / DDL / DML / DQL / TCL** | The SQL sub-languages: permissions / structure / data changes / queries / transactions | 01 |
| **Deadlock** | Two transactions each waiting for a lock the other holds. The database kills one of them | 07 |
| **Declarative** | Describing *what* result you want rather than *how* to compute it | 01 |
| **Decorrelation** | The optimizer rewriting a correlated subquery into a join so it does not run once per outer row | 03 |
| **Default privileges** | Privileges applied automatically to objects a role creates in the future (`ALTER DEFAULT PRIVILEGES`) | 08 |
| **Denormalisation** | Deliberately storing data redundantly to make reads faster or simpler, at the cost of keeping copies consistent | 05 |
| **Derived table** | A subquery used in `FROM` as if it were a table | 02, 03 |
| **Deterministic query** | A query that returns the same rows in the same order every time on the same data. Ranking and `ORDER BY ... LIMIT` need a unique tie-breaker to be deterministic | 01, 04 |
| **Dimension table** | In a star schema, a table of descriptive attributes (customer, product, date) that facts are analysed by | 05 |
| **Dirty read** | Reading another transaction's uncommitted changes | 07 |
| **Exclusion constraint** | A constraint that no two rows satisfy a condition together, such as "no overlapping bookings for the same room" (`EXCLUDE USING gist`) | 05 |
| **Expand and contract** | A zero-downtime migration pattern: add the new structure, migrate data and code, then remove the old structure | 05 |
| **EXPLAIN** | Shows the execution plan the database chose for a query. `EXPLAIN ANALYZE` also runs it and reports real timings | 01, 06 |
| **Expression index** | An index on a computed value, such as `LOWER(email)`. The query must use the same expression | 05, 06 |
| **Extended statistics** | Statistics about several columns together (`CREATE STATISTICS`), so the planner knows that, for example, city determines country | 06 |
| **Fact table** | In a star schema, the table of measurable events (one row per order line) with foreign keys to dimensions | 05 |
| **Failover** | Promoting a standby to primary when the primary fails, and redirecting clients to it | 08 |
| **Fan-out** | Rows multiplying because of a one-to-many join, which inflates sums and counts | 02 |
| **Fencing** | Making sure a failed or isolated old primary can no longer accept writes, so two primaries never exist at once | 08 |
| **Foreign key** | A column whose values must exist as a key in another table | 01 |
| **Frame (window frame)** | The subset of rows within a window partition that a window function looks at, for example "the previous 2 rows and this one" | 04 |
| **Functional dependency** | When one column's value determines another's (a customer id determines the customer's name) | 02, 05 |
| **Gaps and islands** | Finding runs of consecutive rows that share a property (islands) and the breaks between them (gaps), such as login streaks | 04 |
| **GIN / GiST** | Index types for values with many parts (GIN: `JSONB`, arrays, full-text, trigrams) and for overlap and distance (GiST: ranges, geometry, exclusion constraints) | 05, 06 |
| **Grain** | What one row of a result represents: one order, one order line, one customer per month | 02 |
| **GROUPING SETS / ROLLUP / CUBE** | `GROUP BY` extensions that compute several groupings in one query, for example detail rows plus subtotals and a grand total | 04 |
| **Half-open range** | A range that includes its start and excludes its end: `>= start AND < end`. The correct way to filter timestamps | 01 |
| **Hash join** | A join algorithm that builds a hash table from one input and probes it with the other | 02, 06 |
| **Heap** | PostgreSQL's table storage: rows placed in 8 kB pages in no particular order. Indexes point into it | 06 |
| **HOT update** | Heap-Only Tuple: an update that touches no indexed column and fits on the same page, so no index needs a new entry | 06 |
| **Idempotency key** | A unique value a client sends with a request so that a retry of the same request is recognised and not executed twice | 07, 08 |
| **Idempotent** | An operation that has the same effect whether it runs once or several times | 07 |
| **Index** | A separate data structure that lets the database find rows without reading the whole table | 06 |
| **Index-only scan** | Answering a query from an index alone, skipping the table for pages that the visibility map marks as all-visible | 06 |
| **Isolation level** | How strictly concurrent transactions are separated: Read Committed, Repeatable Read, Serializable | 07 |
| **Join** | Combining rows from two tables that satisfy a condition | 02 |
| **Keyset pagination** | Paging by "rows after the last one I saw" (`WHERE id > :last`) instead of `OFFSET`. Fast at any depth | 01, 06 |
| **LATERAL** | A subquery in `FROM` that can refer to tables listed before it, so it runs once per row; used for top N per group | 03 |
| **Least privilege** | Giving each role exactly the privileges its job needs, so a compromised component can do as little damage as possible | 08 |
| **Logical / physical backup** | A logical backup (`pg_dump`) exports definitions and data; a physical backup copies the data files and, with archived WAL, allows point-in-time recovery | 08 |
| **Lost update** | Two transactions read the same value, both modify it, and one overwrites the other's change | 07 |
| **Materialised view** | A view whose result is stored and refreshed on demand, trading freshness for speed | 08 |
| **MCV list** | Most Common Values: the frequent values of a column and their frequencies, stored by `ANALYZE` for the planner | 06 |
| **Median** | The middle value of a sorted list. Less affected by a few extreme values than the mean (`PERCENTILE_CONT(0.5)`) | 04 |
| **Merge join** | A join algorithm that walks two inputs sorted on the join key | 02, 06 |
| **Misestimate** | A large difference between the rows the planner expected a step to produce and the rows it actually produced; the usual cause of bad plans | 06 |
| **MVCC** | Multi-Version Concurrency Control: keeping several versions of a row so that readers and writers do not block each other | 07 |
| **N+1 queries** | Loading a list with one query and then running one more query per item, usually from an ORM. Each query is fast; together they are slow | 06 |
| **Natural key** | A key with business meaning, such as a SKU or an ISO country code | 05 |
| **Nested loop join** | A join algorithm that, for each row of one input, looks up matches in the other | 02, 06 |
| **Normalisation** | Organising tables so each fact is stored once, preventing update, insert and delete anomalies | 05 |
| **NULL** | A marker meaning "unknown" or "not applicable". It is not zero and not an empty string | 01 |
| **OLTP / OLAP** | Online Transaction Processing (many small reads and writes) vs Online Analytical Processing (large scans and aggregations) | 05, 08 |
| **Optimistic / pessimistic concurrency** | Optimistic: assume no conflict and detect it at write time (a version column). Pessimistic: lock first (`SELECT ... FOR UPDATE`) | 07 |
| **Optimizer / planner** | The part of the database that chooses how to execute a query | 01, 06 |
| **Outbox** | A table written in the same transaction as a business change, holding events that a separate process publishes after commit | 07 |
| **Page** | The 8 kB block in which PostgreSQL stores table and index data; the unit of disk and cache I/O | 06 |
| **Partial index** | An index with a `WHERE` clause that contains only some rows, such as pending orders | 05, 06 |
| **Partition pruning** | The planner skipping partitions whose bounds cannot match a query's conditions on the partition key | 08 |
| **Partitioning** | Splitting one large table into smaller physical pieces (for example one per month) that still behave as one table | 08 |
| **Peers** | Rows with the same `ORDER BY` value inside a window. A `RANGE` frame treats them as one step | 04 |
| **pg_stat_statements** | A PostgreSQL extension that records every statement shape with its call count and total time, used to find the queries that cost the most overall | 06, 08 |
| **Phantom read** | Re-running a query in the same transaction and seeing new rows that another transaction inserted | 07 |
| **PITR** | Point-In-Time Recovery: restoring a database to its exact state at a chosen moment | 08 |
| **Pivot** | Turning values of one column into separate columns, such as one revenue column per year | 04 |
| **Policy** | In row-level security, a predicate attached to a table that decides which rows a role may see (`USING`) or write (`WITH CHECK`) | 08 |
| **Primary key** | The column or columns that uniquely identify each row; unique and never NULL | 01 |
| **Procedure** | Stored code run with `CALL` that, unlike a function, can commit and roll back inside its body | 08 |
| **Read replica** | A standby server that serves read-only queries, adding read capacity at the cost of replication lag | 08 |
| **Read skew** | Reading related rows at different moments within one transaction and seeing a combination that never existed | 07 |
| **Recursive CTE** | A CTE that refers to itself, used to walk trees and graphs of unknown depth | 03 |
| **Relational division** | Finding rows related to *every* member of another set, such as customers who bought from every category | 03 |
| **Replication** | Keeping copies of a database on other servers, for availability and read scaling | 08 |
| **Replication lag** | How far a replica is behind the primary; the reason a user may not see their own write on a replica | 08 |
| **RFM** | Recency, Frequency, Monetary: a customer segmentation based on how recently, how often and how much customers buy | 04 |
| **Right-censoring** | When recent data has not had time to show an outcome yet, such as young cohorts that look like they never return | 03 |
| **Role** | In PostgreSQL, a user or a group: a role with `LOGIN` can connect, and roles can be members of other roles | 08 |
| **Row-level security (RLS)** | Policies that restrict which rows each user can see or change | 08 |
| **RPO / RTO** | Recovery Point Objective (how much data you can afford to lose) and Recovery Time Objective (how long you can be down) | 08 |
| **Saga** | A business process split into local transactions, each with a compensating action that undoes it if a later step fails | 07 |
| **SARGable** | "Search ARGument able": a condition written so that an index can be used (for example no function wrapped around the indexed column) | 01, 06 |
| **Savepoint** | A marker inside a transaction that you can roll back to without abandoning the whole transaction | 07 |
| **Scalar subquery** | A subquery that returns one row and one column, usable anywhere a single value is. Returns NULL when it finds no rows | 03 |
| **Schema** | (1) The structure of a database: tables, columns, constraints. (2) In PostgreSQL, a namespace that contains tables | 01, 05 |
| **SECURITY DEFINER** | A function that runs with its owner's privileges instead of its caller's; must pin `search_path` and never build SQL from its arguments | 08 |
| **Selectivity** | The fraction of rows a condition matches. Selective conditions (few rows) benefit most from indexes | 06 |
| **Self join** | Joining a table to itself, for example to pair employees with their managers | 02 |
| **Semi-join** | Returning rows from one table that have *at least one* match in another, without duplicating them (`EXISTS`) | 03 |
| **Sequential scan** | Reading every page of a table in physical order. Best when a query needs a large fraction of the rows, or the table is small | 06 |
| **Serialization failure** | Error `40001`: the database aborted a transaction to keep its isolation guarantee; the application must retry the whole transaction | 07 |
| **Sessionisation** | Splitting a stream of events into sessions, starting a new one after a period of inactivity | 04 |
| **Set operation** | Combining whole result sets with `UNION`, `INTERSECT` or `EXCEPT` | 03 |
| **Sharding** | Splitting data across several independent database servers by a key | 08 |
| **SKIP LOCKED** | A locking option that skips rows other transactions have locked, so several workers can take different jobs from one queue table | 07 |
| **Slowly changing dimension (SCD)** | A way to keep history in a dimension. Type 2 adds a new row with validity dates when an attribute changes | 05 |
| **Snapshot** | The set of committed transactions a statement or transaction can see; under MVCC, each reader works from one | 07 |
| **Split brain** | Two nodes both acting as primary and accepting writes after a failover went wrong | 08 |
| **SQL injection** | An attack where user input is executed as SQL because it was concatenated into a query string | 01, 08 |
| **Star schema** | An analytics design with a central fact table surrounded by dimension tables | 05, 08 |
| **Statistics** | Summary information about the data (row counts, value distributions) that the planner uses to estimate costs | 01, 06 |
| **Surrogate key** | An artificial identifier with no business meaning, such as an identity number or UUID | 05 |
| **Three-valued logic** | SQL's logic with TRUE, FALSE and UNKNOWN. Comparisons with NULL give UNKNOWN | 01 |
| **Transaction** | A group of statements that succeed or fail together | 01, 07 |
| **Trigger** | A function the database runs automatically before or after rows are inserted, updated or deleted | 08 |
| **Trigram index** | A GIN or GiST index (from the `pg_trgm` extension) on every 3-character piece of a text, so `LIKE '%x%'` can use an index | 06 |
| **VACUUM** | PostgreSQL maintenance that reclaims space from old row versions left behind by MVCC | 07 |
| **View** | A saved query that can be selected from like a table | 08 |
| **Visibility map** | One bit per table page saying "every row here is visible to everyone"; set by `VACUUM`, it lets index-only scans skip the table | 06 |
| **Volatility (IMMUTABLE / STABLE / VOLATILE)** | A function's promise to the planner about whether its result can change, which decides how often it is called and whether it can be indexed | 08 |
| **WAL** | Write-Ahead Log: the journal of changes that makes durability, crash recovery and replication possible | 07, 08 |
| **Window function** | A function that computes over a set of related rows without collapsing them, such as `ROW_NUMBER()` or a running total | 04 |
| **Write skew** | An anomaly where two transactions each read overlapping data, make decisions based on it, and write different rows, together breaking a rule | 07 |

---

Back to the [course index](README.md)

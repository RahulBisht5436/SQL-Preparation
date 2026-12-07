# Week 07 Resources - Transactions and Concurrency

Every video link was checked against YouTube when this course was written. If a link breaks, search for
the title and channel.

## Watch first

### 1. Relational Database ACID Transactions (Explained by Example)
- **Channel**: Hussein Nasser
- **Link**: https://www.youtube.com/watch?v=pomxJOFVcQs
- **Level**: Beginner
- **Why**: Atomicity, isolation, the read phenomena (dirty, non-repeatable and phantom reads, lost
  updates), the isolation levels and consistency, all with worked examples. Watch before Part 1 of the
  concepts file and Exercise 2.

### 2. All Postgres Locks Explained | A Deep Dive
- **Channel**: Hussein Nasser
- **Link**: https://www.youtube.com/watch?v=URwmzTeuHdk
- **Level**: Intermediate
- **Why**: Every PostgreSQL table and row lock mode, what takes each one, the conflict matrices,
  deadlocks and advisory locks, read straight from the documentation. Watch before Part 4 and
  Exercise 5.

### 3. "Transactions: myths, surprises and opportunities"
- **Speaker**: Martin Kleppmann (Strange Loop)
- **Link**: https://www.youtube.com/watch?v=5ZjhNTM8XU8
- **Level**: Intermediate
- **Why**: What ACID really promises, why isolation level names mislead, write skew, and how
  transactions relate to distributed systems. The talk version of the transactions chapter of
  *Designing Data-Intensive Applications*.

## Then: deeper

### 4. MVCC Unmasked
- **Speaker**: Bruce Momjian (PGConf India 2024)
- **Link**: https://www.youtube.com/watch?v=KSAy0QjHTN4
- **Level**: Intermediate to advanced
- **Why**: How PostgreSQL's row versions, `xmin` and `xmax`, snapshots and `VACUUM` work, from a core
  team member, with live examples. Watch with Part 3 and Exercise 3.

### 5. Explaining the PG concurrency control mechanisms using rollercoasters
- **Speaker**: Derk van Veen (PGConf.EU 2023)
- **Link**: https://www.youtube.com/watch?v=SkxwaN46K88
- **Level**: Intermediate
- **Why**: A memorable explanation of transactions, MVCC, visibility, vacuum and freezing. A good
  second pass on Part 3 if the first did not stick.

### 6. Understanding Locking and Concurrency in PostgreSQL
- **Speaker**: Pavan Deolasee (PGConf India 2026)
- **Link**: https://www.youtube.com/watch?v=f2TR-e4DFJg
- **Level**: Advanced
- **Why**: The lock manager from the inside: lock layers, row locks stored in the tuple header,
  deadlock detection, diagnosing with `pg_locks` and `pg_stat_activity`, and the danger of
  `ACCESS EXCLUSIVE` during DDL. The senior view of Part 4 and Exercise 5.

### 7. From Unreliable to Resilient: Mastering Distributed Systems
- **Speaker**: Arne Blankerts (International PHP Conference, Berlin 2026)
- **Link**: https://www.youtube.com/watch?v=hGcJe7NU6WA
- **Level**: Intermediate
- **Why**: Why exactly-once delivery is impossible, the outbox and inbox patterns, idempotency, and
  sagas with compensating actions. The background for Part 6 and Exercise 7. The examples are
  language-neutral.

### 8. Why External APIs Break Idempotency
- **Channel**: CodeOpinion
- **Link**: https://www.youtube.com/watch?v=5_DyX3PnKxg
- **Level**: Intermediate
- **Why**: A short look at the exact problem in Exercise 7.6: why a payment call cannot sit inside your
  transaction, and how outboxes, idempotency keys and reconciliation fit together.

## Official documentation

| Topic | Link |
| --- | --- |
| Transaction isolation (start here) | https://www.postgresql.org/docs/current/transaction-iso.html |
| Explicit locking: table, row and advisory locks, deadlocks | https://www.postgresql.org/docs/current/explicit-locking.html |
| Concurrency control (MVCC) overview | https://www.postgresql.org/docs/current/mvcc-intro.html |
| `SELECT ... FOR UPDATE`, `SKIP LOCKED` (the locking clause) | https://www.postgresql.org/docs/current/sql-select.html#SQL-FOR-UPDATE-SHARE |
| `INSERT ... ON CONFLICT` | https://www.postgresql.org/docs/current/sql-insert.html#SQL-ON-CONFLICT |
| Routine vacuuming and transaction ID wraparound | https://www.postgresql.org/docs/current/routine-vacuuming.html |
| Viewing locks (`pg_locks`) | https://www.postgresql.org/docs/current/view-pg-locks.html |
| `pgbench` (the load tool used in Exercises 4 to 7) | https://www.postgresql.org/docs/current/pgbench.html |
| Serialization failure handling | https://www.postgresql.org/docs/current/mvcc-serialization-failure-handling.html |

## Articles and books

- **PostgreSQL's MVCC series** (Postgres Professional, Egor Rogov):
  https://postgrespro.com/blog/pgsql/5967892
  Row versions, snapshots, `xmin` and `xmax`, in detail, with queries you can run. It became the book
  *PostgreSQL 14 Internals*, free from the same site.
- **Hermitage: testing transaction isolation levels** (Martin Kleppmann):
  https://github.com/ept/hermitage
  Two-session test cases for every anomaly, run against PostgreSQL, MySQL, SQL Server, Oracle and
  others, with a results table. The best evidence that isolation level names mean different things in
  different databases.
- **Designing robust and predictable APIs with idempotency** (Stripe engineering blog):
  https://stripe.com/blog/idempotency
  How idempotency keys work in a payments API, from the company that popularised them.
- **Transactional outbox** (microservices.io, Chris Richardson):
  https://microservices.io/patterns/data/transactional-outbox.html
  The pattern from Exercise 7, with its variations.

| Book | Why |
| --- | --- |
| *Designing Data-Intensive Applications* by Martin Kleppmann (O'Reilly), chapters 7 and 9 | The best explanation of isolation levels, write skew, serializability and distributed consistency anywhere. |
| *PostgreSQL 14 Internals* by Egor Rogov (Postgres Professional, free PDF) | MVCC, vacuum, locks and the buffer cache, from the source code up. |
| *Database Internals* by Alex Petrov (O'Reilly), part II | Distributed transactions, consensus and replication, for the staff-level questions. |

## How much of this to actually consume

1. Hussein Nasser's ACID video (about 40 minutes).
2. The PostgreSQL documentation page on transaction isolation (it is short, and every sentence
   matters).
3. Before Exercise 5, the locks video; before Exercise 7, Kleppmann's talk and the Stripe article.
4. Hermitage's results table, whenever someone says "Repeatable Read prevents phantoms".

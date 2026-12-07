# Week 05 Resources - Database Design and Normalisation

Every video link was checked against YouTube when this course was written. If a link breaks, search for
the title and channel.

## Watch first

### 1. Learn Database Normalization - 1NF, 2NF, 3NF, 4NF, 5NF
- **Channel**: Decomplexify
- **Link**: https://www.youtube.com/watch?v=GFQaEYEc8_8
- **Level**: Beginner to intermediate
- **Why**: The clearest half-hour on normal forms available. Each form is motivated by the anomaly it
  prevents, exactly as in Part 2 of the concepts file. Watch before Exercises 1 and 2.

### 2. Database Design Course - Learn how to design and plan a database for beginners
- **Channel**: freeCodeCamp.org
- **Link**: https://www.youtube.com/watch?v=ztHopE5Wnpc
- **Level**: Beginner
- **Why**: A long, thorough course: entities, relationships, keys, cardinality, ER diagrams and
  normalisation. You do not need all of it; watch the sections on keys, relationships and ER diagrams
  before Exercise 3.

## Then: the bigger picture

### 3. 7 Database Paradigms
- **Channel**: Fireship
- **Link**: https://www.youtube.com/watch?v=W2Z7fbCLSTw
- **Level**: Beginner
- **Why**: Ten minutes on key-value, wide-column, document, relational, graph, search and multi-model
  databases. Context for Part 7, section 26.

### 4. SQL vs NoSQL Explained
- **Channel**: Be A Better Dev
- **Link**: https://www.youtube.com/watch?v=ruz-vK8IesE
- **Level**: Beginner to intermediate
- **Why**: A balanced comparison of when a relational design is the right tool and when it is not.

### 5. Master Dimensional Modeling Lesson 01 - Why Use a Dimensional Model?
- **Channel**: Bryan Cafferky
- **Link**: https://www.youtube.com/watch?v=CZM__QtHCB0
- **Level**: Intermediate
- **Why**: A short introduction to star schemas, facts and dimensions. Watch before Exercise 7.

### 6. The Star Schema: Fact vs Dimension
- **Channel**: Chris Gambill | Data Engineering
- **Link**: https://www.youtube.com/watch?v=JI-_Qk94OH0
- **Level**: Beginner
- **Why**: A concrete retail example of what goes in a fact table and what goes in a dimension.

## Official documentation

| Topic | Link |
| --- | --- |
| Data definition: tables, constraints, schemas (start here) | https://www.postgresql.org/docs/current/ddl.html |
| Constraints: `CHECK`, `UNIQUE`, foreign keys, exclusion | https://www.postgresql.org/docs/current/ddl-constraints.html |
| `ALTER TABLE`, including `NOT VALID` and lock levels | https://www.postgresql.org/docs/current/sql-altertable.html |
| Explicit locking: which statement takes which lock | https://www.postgresql.org/docs/current/explicit-locking.html |
| `CREATE INDEX`, including partial, expression and `CONCURRENTLY` | https://www.postgresql.org/docs/current/sql-createindex.html |
| Range types and exclusion constraints | https://www.postgresql.org/docs/current/rangetypes.html |
| The `btree_gist` extension | https://www.postgresql.org/docs/current/btree-gist.html |
| JSON types | https://www.postgresql.org/docs/current/datatype-json.html |

## Articles worth reading

- **PostgreSQL wiki: Don't Do This**: https://wiki.postgresql.org/wiki/Don%27t_Do_This
  A short list of common design mistakes in PostgreSQL (`TIMESTAMP` without time zone, `MONEY`,
  `CHAR(n)`, `SERIAL`, and more), each with the reason. Read it in full; it takes 15 minutes.
- **Kimball Group: Dimensional Modeling Techniques**:
  https://www.kimballgroup.com/data-warehouse-business-intelligence-resources/kimball-techniques/dimensional-modeling-techniques/
  The original reference for grain, facts, dimensions and slowly changing dimension types.
- **Avoiding downtime in migrations** (GitLab engineering docs):
  https://docs.gitlab.com/development/database/avoiding_downtime_in_migrations/
  How a large PostgreSQL user runs schema changes in production: dropping and renaming columns,
  batched background migrations, and adding constraints and indexes safely. Read with Exercise 6.
- **Falsehoods Programmers Believe About Names** (Patrick McKenzie):
  https://www.kalzumeus.com/2010/06/17/falsehoods-programmers-believe-about-names/
  Why Exercise 6's "split the full name" is harder than it looks.

## Books

| Book | Why |
| --- | --- |
| *SQL Antipatterns, Volume 1* by Bill Karwin (Pragmatic Bookshelf) | Design mistakes (EAV, polymorphic associations, comma-separated lists, ...) and their fixes. The most practical design book for application developers. |
| *Designing Data-Intensive Applications* by Martin Kleppmann (O'Reilly), chapters 2 and 3 | Data models (relational, document, graph) and how storage engines work. The senior-level view. |
| *The Data Warehouse Toolkit* by Ralph Kimball and Margy Ross (Wiley) | The standard text on dimensional modelling, if Exercise 7 interests you. |

## Practice

- Draw ER diagrams in [Mermaid Live](https://mermaid.live) (the syntax this course uses) or
  [dbdiagram.io](https://dbdiagram.io).
- Take any spreadsheet you use at work or home and normalise it on paper: list the functional
  dependencies first.
- Classic design-interview prompts to practise out loud: a library, a hotel booking system, a ride-hailing
  app, a URL shortener, Twitter's timeline. See `interview-questions.md`.

## How much of this to actually consume

1. Decomplexify on normalisation (30 minutes).
2. The keys and relationships sections of the freeCodeCamp course.
3. The PostgreSQL wiki "Don't Do This" page.
4. Before Exercise 6, the GitLab migration guide; before Exercise 7, the two star-schema videos.

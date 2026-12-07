-- Week 06 - Exercise 1 - The indexes you already have
-- 1.1-1.3 are auto-checked catalog queries on ShopSphere (public). 1.4 inspects the large perf
-- dataset; build it first with .\lab.ps1 bigdata (./lab.sh bigdata).

-- 1.1 Every index on a public table, with its definition. Expected on a fresh database: 21 rows
--     (9 primary keys, 5 unique constraints, 7 foreign-key indexes created by the schema script).
-- @check 1.1 columns=tablename,indexname
SELECT tablename, indexname, indexdef
FROM   pg_indexes
WHERE  schemaname = 'public'
ORDER  BY tablename, indexname;

-- 1.2 Foreign-key columns with no index that starts with that column. Expected: 2 rows.
--     PostgreSQL indexes the referenced side (it must be a primary key or unique) but never the
--     referencing side. Without an index, every DELETE or key UPDATE on the parent scans the child,
--     and joins from parent to child cannot use an index.
--     indkey[0] is the first column of the index; an index on (a, b) also serves lookups on a.
--     (Single-column foreign keys only, which is all ShopSphere has.)
-- @check 1.2 columns=table_name,column_name,referenced_table
SELECT c.conrelid::regclass::text   AS table_name,
       a.attname                    AS column_name,
       c.confrelid::regclass::text  AS referenced_table
FROM   pg_constraint c
JOIN   pg_attribute  a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
WHERE  c.contype = 'f'
  AND  c.connamespace = 'public'::regnamespace
  AND  NOT EXISTS (SELECT 1
                   FROM   pg_index i
                   WHERE  i.indrelid = c.conrelid
                     AND  i.indkey[0] = c.conkey[1])
ORDER  BY table_name, column_name;

-- 1.3 Indexes that do not enforce a constraint: they exist purely for speed, so each one must earn
--     its keep. Expected on a fresh database: the 7 idx_* foreign-key indexes.
-- @check 1.3 columns=table_name,index_name
SELECT i.indrelid::regclass::text    AS table_name,
       i.indexrelid::regclass::text  AS index_name
FROM   pg_index i
JOIN   pg_class t ON t.oid = i.indrelid
WHERE  t.relnamespace = 'public'::regnamespace
  AND  NOT EXISTS (SELECT 1
                   FROM   pg_constraint c
                   WHERE  c.conindid = i.indexrelid
                     AND  c.contype IN ('p', 'u', 'x'))
ORDER  BY table_name, index_name;

-- -----------------------------------------------------------------------------
-- 1.4 The perf dataset (not auto-checked)
-- -----------------------------------------------------------------------------
-- Row counts, and the size of each table and of its indexes. Expected: 100,000 customers, 1,000
-- products, 1,000,000 orders, 2,000,000 order items; orders is about 65 MB, order_items about 125 MB.
-- reltuples is the planner's estimate, refreshed by VACUUM and ANALYZE; it is not an exact count.
SELECT c.relname                                         AS table_name,
       c.reltuples::BIGINT                               AS estimated_rows,
       pg_size_pretty(pg_relation_size(c.oid))           AS table_size,
       pg_size_pretty(pg_indexes_size(c.oid))            AS indexes_size,
       pg_relation_size(c.oid) / current_setting('block_size')::INT AS pages
FROM   pg_class c
WHERE  c.relnamespace = 'perf'::regnamespace
  AND  c.relkind = 'r'
ORDER  BY pg_relation_size(c.oid) DESC;

-- The only indexes perf starts with: primary keys and the unique email (5 rows). Of the three foreign
-- keys, order_items.order_id is served by the primary key (order_id, line_no), because it is the
-- index's first column; orders.customer_id and order_items.product_id have no index at all.
SELECT tablename, indexname, indexdef
FROM   pg_indexes
WHERE  schemaname = 'perf'
ORDER  BY tablename, indexname;

-- How the data is distributed: this is what the planner's statistics will capture.
SELECT status, COUNT(*) AS orders, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM   perf.orders
GROUP  BY status
ORDER  BY orders DESC;

SELECT customer_id, COUNT(*) AS orders
FROM   perf.orders
GROUP  BY customer_id
ORDER  BY orders DESC
LIMIT  5;

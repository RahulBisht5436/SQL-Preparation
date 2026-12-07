# Week 08 Cheatsheet - Production SQL and Architecture

## Views and materialised views

```sql
CREATE VIEW v AS SELECT ...;                       -- CREATE OR REPLACE can only add columns at the end
CREATE VIEW v AS SELECT ... WITH LOCAL CHECK OPTION;   -- writes through v must stay visible in v
ALTER VIEW v SET (security_invoker = true);        -- PG 15+: apply the CALLER's privileges and RLS
DROP VIEW v;                                        -- needed before changing a column type it uses

CREATE MATERIALIZED VIEW mv AS SELECT ...;         -- WITH NO DATA: create empty, fill on first refresh
CREATE UNIQUE INDEX ON mv (key_cols);              -- required for CONCURRENTLY
REFRESH MATERIALIZED VIEW mv;                      -- ACCESS EXCLUSIVE: readers wait
REFRESH MATERIALIZED VIEW CONCURRENTLY mv;         -- readers keep reading; slower, writes more
```

```sql
-- Views that depend on a table: check before ALTER or DROP
SELECT DISTINCT v.oid::regclass AS dependent_view
FROM   pg_depend d
JOIN   pg_rewrite r ON r.oid = d.objid
JOIN   pg_class v   ON v.oid = r.ev_class
WHERE  d.refobjid = 'mkt.orders'::regclass AND v.oid <> 'mkt.orders'::regclass;
```

| | View | Materialised view |
| --- | --- | --- |
| Stores data | No | Yes |
| Fresh | Always | As of the last refresh |
| RLS on base tables | Bypassed unless `security_invoker` (owner's privileges) | Never applies (it is a copy) |
| Indexable | No (the base tables are) | Yes |

## Functions and procedures

```sql
CREATE FUNCTION f(p_a integer, p_b date)
RETURNS numeric
LANGUAGE sql                    -- or plpgsql
STABLE                          -- IMMUTABLE | STABLE | VOLATILE (default)
-- STRICT                       -- returns NULL if any argument is NULL, without running
-- PARALLEL SAFE                -- may run in parallel workers
AS $$ SELECT ... $$;

CREATE PROCEDURE p(p_batch integer DEFAULT 500)
LANGUAGE plpgsql
AS $$ BEGIN LOOP ...; COMMIT; END LOOP; END $$;
CALL p(1000);                   -- top level only: not inside BEGIN, not in a multi-statement string
```

| Volatility | Reads tables | Same result | Use in index expression |
| --- | --- | --- | --- |
| `IMMUTABLE` | No | Forever | Yes |
| `STABLE` | Yes | Within one statement | No (but usable as an index condition) |
| `VOLATILE` | Yes, may write | No guarantee | No |

`COMMIT` in a procedure fails (`invalid transaction termination`) inside `BEGIN`, in a multi-statement
string, in a procedure with a `SET` clause or `SECURITY DEFINER`, and always in a function.

## PL/pgSQL essentials

```sql
DECLARE v_total numeric := 0;  v_row mkt.orders;  v_n integer;
BEGIN
    SELECT amount INTO v_total FROM mkt.orders WHERE order_id = p_id;   -- INTO STRICT: error unless exactly 1 row
    IF NOT FOUND THEN RAISE EXCEPTION 'order % not found', p_id USING ERRCODE = 'no_data_found'; END IF;
    UPDATE ... ;  GET DIAGNOSTICS v_n = ROW_COUNT;
    FOR v_row IN SELECT * FROM mkt.orders WHERE ... LOOP ... END LOOP;
    RETURN QUERY SELECT ...;                       -- in RETURNS TABLE / SETOF functions
    RAISE NOTICE 'moved % rows', v_n;
EXCEPTION
    WHEN unique_violation THEN ...;                -- each EXCEPTION block is a subtransaction: not per row
END;
```

## Triggers

```sql
CREATE FUNCTION trg() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at := now();      -- BEFORE row trigger: modify NEW, RETURN NEW (RETURN NULL skips the row)
    RETURN NEW;
END $$;

CREATE TRIGGER t BEFORE UPDATE ON tbl
    FOR EACH ROW WHEN (OLD.* IS DISTINCT FROM NEW.*) EXECUTE FUNCTION trg();

CREATE TRIGGER t_audit AFTER UPDATE OF price ON tbl          -- only when price is in the SET list
    FOR EACH ROW WHEN (OLD.price IS DISTINCT FROM NEW.price) EXECUTE FUNCTION audit();

CREATE TRIGGER t_stmt AFTER UPDATE ON tbl
    REFERENCING OLD TABLE AS old_rows NEW TABLE AS new_rows   -- transition tables
    FOR EACH STATEMENT EXECUTE FUNCTION audit_stmt();

ALTER TABLE tbl DISABLE TRIGGER t;   -- bulk maintenance; ENABLE afterwards
```

Variables in trigger functions: `TG_OP`, `TG_TABLE_NAME`, `TG_TABLE_SCHEMA`, `TG_WHEN`, `TG_LEVEL`,
`TG_ARGV[0]`, `OLD`, `NEW`. Triggers on the same event fire in name order.

## Roles and privileges

```sql
CREATE ROLE app_rw LOGIN PASSWORD '...';            -- store it in a secrets manager, never in code
CREATE ROLE reporting NOLOGIN;  GRANT reporting TO alice;
SET ROLE shop_app;  SELECT current_user, session_user;  RESET ROLE;

GRANT USAGE ON SCHEMA mkt TO shop_app;
GRANT SELECT, INSERT ON mkt.orders TO shop_app;
GRANT SELECT (seller_id, name) ON mkt.sellers TO shop_app;   -- column privilege
GRANT UPDATE (status) ON mkt.orders TO shop_app;
GRANT EXECUTE ON FUNCTION mkt.place_order(bigint, bigint, integer, uuid) TO shop_app;
REVOKE ALL ON SCHEMA mkt FROM PUBLIC;

ALTER DEFAULT PRIVILEGES IN SCHEMA rpt GRANT SELECT ON TABLES TO reporting;   -- objects created later
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;             -- must be global, not IN SCHEMA
```

```sql
-- Who may do what
SELECT has_table_privilege('shop_app', 'mkt.orders', 'INSERT'),
       has_column_privilege('shop_app', 'mkt.sellers', 'payout_iban', 'SELECT'),
       has_function_privilege('shop_app', 'mkt.place_order(bigint,bigint,integer,uuid)', 'EXECUTE');
SELECT * FROM information_schema.role_table_grants  WHERE grantee = 'shop_app';
SELECT * FROM information_schema.column_privileges  WHERE grantee = 'shop_app';
SELECT defaclrole::regrole, defaclnamespace::regnamespace, defaclobjtype, defaclacl FROM pg_default_acl;
```

## SECURITY DEFINER, safely

```sql
CREATE FUNCTION mkt.do_privileged(p_id bigint) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp          -- always pin it
AS $$ BEGIN ... END $$;
REVOKE EXECUTE ON FUNCTION mkt.do_privileged(bigint) FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION mkt.do_privileged(bigint) TO shop_app;
```

```sql
-- Audit: definer functions anyone may run, or with an unpinned search_path
SELECT p.oid::regprocedure,
       has_function_privilege('public', p.oid, 'EXECUTE') AS public_can_execute,
       NOT COALESCE(EXISTS (SELECT 1 FROM unnest(p.proconfig) s WHERE s LIKE 'search_path=%'), false) AS unpinned
FROM   pg_proc p
WHERE  p.prosecdef AND p.pronamespace NOT IN ('pg_catalog'::regnamespace, 'information_schema'::regnamespace);
```

## Dynamic SQL without injection

```sql
EXECUTE format('SELECT ... FROM %I.%I WHERE col = $1 ORDER BY %I', p_schema, p_table, p_sort)
USING p_value;                                  -- values: USING; identifiers: allowlist + %I
-- %I identifier (quote_ident), %L literal (quote_literal), %s plain text: never for user input
-- escape LIKE wildcards in user input:
'%' || replace(replace(replace(p_term, '\', '\\'), '%', '\%'), '_', '\_') || '%'
```

## Row-level security

```sql
ALTER TABLE t ENABLE ROW LEVEL SECURITY;
ALTER TABLE t FORCE ROW LEVEL SECURITY;          -- the owner too (superusers and BYPASSRLS still bypass)

CREATE POLICY tenant_isolation ON t
    [AS PERMISSIVE | AS RESTRICTIVE]             -- permissive: OR-ed; restrictive: AND-ed
    [FOR ALL | SELECT | INSERT | UPDATE | DELETE]
    [TO shop_app]
    USING      (tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::integer)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.tenant_id', true), '')::integer);

-- per request, inside its transaction (safe with connection pools):
BEGIN;  SELECT set_config('app.tenant_id', $1, true);  ...  COMMIT;     -- or SET LOCAL app.tenant_id = '2'

SELECT tablename, policyname, roles, cmd, qual, with_check FROM pg_policies;
SELECT relname, relrowsecurity, relforcerowsecurity FROM pg_class WHERE relname = 't';
```

Holes: the owner (and superusers, `BYPASSRLS`) bypasses; views run as their owner (use
`security_invoker`); materialised views have no RLS; partitions queried directly skip the parent's
policies; session-level `SET` leaks through pools. `''` after `RESET`: use `NULLIF`.

## Partitioning

```sql
CREATE TABLE orders (..., created_at timestamptz NOT NULL, PRIMARY KEY (order_id, created_at))
    PARTITION BY RANGE (created_at);             -- or LIST (region), HASH (customer_id)
CREATE TABLE orders_2024_03 PARTITION OF orders
    FOR VALUES FROM ('2024-03-01 00:00+00') TO ('2024-04-01 00:00+00');   -- FROM in, TO out
CREATE TABLE orders_default PARTITION OF orders DEFAULT;
CREATE TABLE orders_h0 PARTITION OF orders_h FOR VALUES WITH (MODULUS 4, REMAINDER 0);
CREATE INDEX ON orders (customer_id);            -- created on every partition

ALTER TABLE orders DETACH PARTITION orders_2021_01 CONCURRENTLY;   -- not in a transaction; no default partition
DROP TABLE orders_2021_01;
ALTER TABLE orders ATTACH PARTITION staged FOR VALUES FROM (...) TO (...);   -- add a CHECK first to skip the scan
```

```sql
SELECT tableoid::regclass, count(*) FROM orders GROUP BY 1;           -- rows per partition
SELECT c.relname, pg_get_expr(c.relpartbound, c.oid), pg_size_pretty(pg_total_relation_size(c.oid))
FROM   pg_inherits i JOIN pg_class c ON c.oid = i.inhrelid
WHERE  i.inhparent = 'orders'::regclass ORDER BY 1;
```

Pruning needs a bare-key predicate: `created_at >= X AND created_at < Y`, never `date_trunc(..., created_at) = X`.

## Backup and restore

```bash
pg_dump    -U learner -d sql_practice -Fc -n mkt -f /tmp/mkt.dump      # custom format, one schema
pg_dump    -Fd -j 4 -f /backups/db.dir mydb                            # directory format, parallel
pg_restore -l /tmp/mkt.dump                                            # list contents
pg_restore -d mydb -j 4 --exit-on-error /tmp/mkt.dump                  # restore (parallel)
pg_restore -d mydb --no-owner --no-privileges file.dump                # into a db without the same roles
pg_restore --data-only -n mkt -t orders -f - /tmp/mkt.dump             # one table's data, as SQL, to stdout
pg_dumpall --roles-only > roles.sql                                    # roles are not in pg_dump
pg_basebackup -D /backups/base -Ft -z -X stream -P                     # physical base backup
```

```sql
-- prove two copies are identical
SELECT count(*), md5(string_agg(t::text, '|' ORDER BY pk)) FROM schema.table t;
SELECT count(*) FROM (SELECT * FROM a.t EXCEPT SELECT * FROM b.t) d;    -- and the other way round
```

PITR: base backup + `archive_mode = on` + `archive_command` (or a tool: pgBackRest, Barman, WAL-G);
restore with `restore_command` and `recovery_target_time`, plus a `recovery.signal` file.

## Observability

```sql
-- top queries (pg_stat_statements must be in shared_preload_libraries)
SELECT round(total_exec_time::numeric) AS total_ms, calls, round(mean_exec_time::numeric, 2) AS mean_ms,
       (shared_blks_hit + shared_blks_read) / NULLIF(calls, 0) AS blocks_per_call, rows, query
FROM   extensions.pg_stat_statements ORDER BY total_exec_time DESC LIMIT 10;
SELECT extensions.pg_stat_statements_reset();

-- cache hit ratio, deadlocks, temp files
SELECT round(100.0 * blks_hit / NULLIF(blks_hit + blks_read, 0), 2), deadlocks, temp_files, temp_bytes
FROM   pg_stat_database WHERE datname = current_database();

-- dead tuples and vacuum
SELECT relname, n_live_tup, n_dead_tup, last_autovacuum FROM pg_stat_user_tables ORDER BY n_dead_tup DESC;

-- unused indexes (observe for weeks, on every replica)
SELECT relname, indexrelname, idx_scan, pg_size_pretty(pg_relation_size(indexrelid))
FROM   pg_stat_user_indexes WHERE idx_scan = 0;

-- connections and long transactions
SELECT state, count(*), max(now() - xact_start) FROM pg_stat_activity GROUP BY state;

-- replication (on the primary) and slots
SELECT client_addr, state, sync_state, replay_lag FROM pg_stat_replication;
SELECT slot_name, active, pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS retained
FROM   pg_replication_slots;

-- transaction id age (wraparound)
SELECT datname, age(datfrozenxid) FROM pg_database ORDER BY 2 DESC;

-- sizes
SELECT pg_size_pretty(pg_database_size(current_database()));
SELECT pg_size_pretty(pg_total_relation_size('mkt.orders')), pg_size_pretty(pg_indexes_size('mkt.orders'));
```

## Scaling, at a glance

| Problem | First try | Then | Last |
| --- | --- | --- | --- |
| Slow queries | Indexes, rewrites (`pg_stat_statements`, `EXPLAIN`) | Materialised views, summary tables | Move analytics out |
| Too many connections | PgBouncer (transaction mode) | Fewer, larger app pools | |
| Read load | Caching | Read replicas | |
| Write load | Batch writes, fewer indexes, scale up | Partition, archive | Shard (Citus, distributed SQL) |
| Huge tables | Partition and drop old partitions | Archive to cheaper storage | |
| Analytics hurting OLTP | Replica for reports | Star schema, columnar warehouse, CDC | |

| Term | One line |
| --- | --- |
| RPO | How much data you can lose (time since the last recoverable point) |
| RTO | How long you can be down (detection + decision + restore + catch-up) |
| Replication lag | How far a standby is behind the primary |
| Split brain | Two nodes both accepting writes as primary |
| Fencing | Making sure the old primary can no longer accept writes |
| CDC | The WAL as a stream of row changes for other systems |
| Star schema | A fact table of events plus dimension tables that describe them |

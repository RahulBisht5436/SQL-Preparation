'use strict';

// All database access for the lab.
//
// Two roles:
// - learner (non-superuser): runs every learner query. Owns the ShopSphere tables, so DDL, DML and
//   indexes work, but it cannot read server files, run programs (COPY ... PROGRAM) or change server settings.
// - admin (the postgres superuser): used only to bootstrap the learner role and to reset the database.
// The two NOLOGIN practice roles (PRACTICE_ROLES) are never used to connect.
//
// Every request opens its own connection and closes it, so session state (SET, open transactions,
// temp tables) never leaks between runs. PostgreSQL rolls back anything left uncommitted on disconnect.

const fs = require('node:fs/promises');
const path = require('node:path');
const { Client } = require('pg');
const config = require('./config');

// Keep every value as PostgreSQL's text output so the comparison sees exactly what psql shows.
const RAW_TEXT_TYPES = { getTypeParser: () => (value) => value };

function connect(role, overrides = {}) {
  const creds = role === 'admin' ? config.admin : config.learner;
  return new Client({
    ...config.db,
    user: creds.user,
    password: creds.password,
    types: RAW_TEXT_TYPES,
    application_name: `sql-lab-${role}`,
    connectionTimeoutMillis: 5000,
    statement_timeout: config.limits.statementTimeoutMs,
    lock_timeout: config.limits.lockTimeoutMs,
    ...overrides,
  });
}

async function withClient(role, fn, overrides) {
  const client = connect(role, overrides);
  // An idle client can still emit 'error' (e.g. the server restarts); without a listener Node would crash.
  client.on('error', () => {});
  await client.connect();
  try {
    return await fn(client);
  } finally {
    await client.end().catch(() => {});
  }
}

function lineAndColumn(sql, position) {
  const before = sql.slice(0, Math.max(0, position - 1));
  const lines = before.split('\n');
  return { line: lines.length, column: lines[lines.length - 1].length + 1 };
}

/** Converts a pg error into a safe, learner-friendly payload (no stack traces). */
function toSqlError(err, sql) {
  if (!err || typeof err.code !== 'string') {
    return { message: 'Could not reach the database. Is the lab database running?' };
  }
  const out = { message: err.message, code: err.code };
  if (err.code === '42601' && /multiple commands/.test(err.message)) {
    out.message = 'A check takes exactly one query. Remove the other statements (use Run for scripts).';
  }
  if (err.code === '57014') out.message = `Query cancelled: it ran longer than ${config.limits.statementTimeoutMs / 1000}s.`;
  if (err.code === '25006') out.hint = 'Checks run read-only. Use Run to change data.';
  if (err.detail) out.detail = err.detail;
  if (err.hint) out.hint = err.hint;
  const position = Number.parseInt(err.position, 10);
  if (Number.isInteger(position) && sql) Object.assign(out, { position }, lineAndColumn(sql, position));
  return out;
}

function toResultPayload(result) {
  const max = config.limits.maxRowsPerResult;
  const fields = result.fields || [];
  return {
    command: result.command,
    rowCount: result.rowCount,
    columns: fields.map((f) => f.name),
    rows: fields.length > 0 ? result.rows.slice(0, max) : [],
    truncated: fields.length > 0 && result.rows.length > max,
  };
}

class SqlError extends Error {
  constructor(payload) {
    super(payload.message);
    this.payload = payload;
  }
}

/** Practice mode: runs a script (one or more statements) exactly as psql would, as the learner role. */
async function runScript(sql) {
  return withClient('learner', async (client) => {
    const started = process.hrtime.bigint();
    let result;
    try {
      result = await client.query({ text: sql, rowMode: 'array' });
    } catch (err) {
      throw new SqlError(toSqlError(err, sql));
    }
    const list = Array.isArray(result) ? result : [result];
    return {
      durationMs: Number(process.hrtime.bigint() - started) / 1e6,
      results: list.map(toResultPayload),
    };
  });
}

async function runSingle(client, sql) {
  return client.query({ text: sql, rowMode: 'array', queryMode: 'extended' });
}

/**
 * Check mode: runs the learner's single query and the reference query in the same read-only
 * snapshot (so both see identical data even if the learner changed it), then rolls back.
 */
async function runCheck(task, sql) {
  return withClient('learner', async (client) => {
    await client.query('BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY');
    try {
      let actual;
      try {
        actual = await runSingle(client, sql);
      } catch (err) {
        throw new SqlError(toSqlError(err, sql));
      }
      if (!actual.fields || actual.fields.length === 0) {
        throw new SqlError({ message: 'A check needs a query that returns rows (SELECT, or WITH ... SELECT).' });
      }
      const expected = await runSingle(client, task.reference);
      return {
        actual: { columns: actual.fields.map((f) => f.name), rows: actual.rows },
        expected: { columns: expected.fields.map((f) => f.name), rows: expected.rows },
      };
    } finally {
      await client.query('ROLLBACK').catch(() => {});
    }
  });
}

async function runReference(task) {
  return withClient('learner', async (client) => {
    await client.query('BEGIN TRANSACTION READ ONLY');
    try {
      return toResultPayload(await runSingle(client, task.reference));
    } finally {
      await client.query('ROLLBACK').catch(() => {});
    }
  });
}

async function describeSchema() {
  return withClient('learner', async (client) => {
    const { rows } = await client.query(`
      SELECT c.table_name, c.column_name, c.data_type, c.is_nullable
      FROM   information_schema.columns c
      JOIN   information_schema.tables  t
             ON t.table_schema = c.table_schema AND t.table_name = c.table_name
      WHERE  c.table_schema = 'public'
      ORDER  BY c.table_name, c.ordinal_position`);
    const tables = new Map();
    for (const r of rows) {
      if (!tables.has(r.table_name)) tables.set(r.table_name, []);
      tables.get(r.table_name).push({ name: r.column_name, type: r.data_type, nullable: r.is_nullable === 'YES' });
    }
    return [...tables].map(([name, columns]) => ({ name, columns }));
  });
}

async function ping() {
  try {
    await withClient('learner', (client) => client.query('SELECT 1'));
    return true;
  } catch {
    return false;
  }
}

// Week 08 practises GRANT, REVOKE and row-level security as a non-owner. The learner cannot create
// roles, so the lab provides these: they cannot log in, start with no privileges, and the learner can
// only SET ROLE to them, so they never hold more than the learner itself chose to grant them.
const PRACTICE_ROLES = ['shop_app', 'shop_analyst'];

function grantStatements(client) {
  const role = client.escapeIdentifier(config.learner.user);
  const db = client.escapeIdentifier(config.db.database);
  // CREATE on the database lets the learner create its own schemas and *trusted* extensions
  // (btree_gist, pg_trgm); untrusted extensions still require a superuser.
  return [
    `GRANT CONNECT, TEMPORARY, CREATE ON DATABASE ${db} TO ${role}`,
    `GRANT USAGE, CREATE ON SCHEMA public TO ${role}`,
  ];
}

/** Creates or updates the learner role and hands it the tables created by the first-start init scripts. */
async function bootstrap() {
  await withClient('admin', async (client) => {
    const role = client.escapeIdentifier(config.learner.user);
    const exists = await client.query('SELECT 1 FROM pg_roles WHERE rolname = $1', [config.learner.user]);
    if (exists.rowCount === 0) await client.query(`CREATE ROLE ${role}`);
    await client.query(
      `ALTER ROLE ${role} WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS `
      + `CONNECTION LIMIT 20 PASSWORD ${client.escapeLiteral(config.learner.password)}`,
    );
    for (const stmt of grantStatements(client)) await client.query(stmt);
    for (const name of PRACTICE_ROLES) {
      const practiceRole = client.escapeIdentifier(name);
      const found = await client.query('SELECT 1 FROM pg_roles WHERE rolname = $1', [name]);
      if (found.rowCount === 0) await client.query(`CREATE ROLE ${practiceRole}`);
      await client.query(
        `ALTER ROLE ${practiceRole} WITH NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS`,
      );
      await client.query(`GRANT ${practiceRole} TO ${role}`);
    }
    const { rows } = await client.query(
      `SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND tableowner <> $1`,
      [config.learner.user],
    );
    for (const { tablename } of rows) {
      await client.query(`ALTER TABLE public.${client.escapeIdentifier(tablename)} OWNER TO ${role}`);
    }
    await installStatStatements(client, role);
  });
}

// pg_stat_statements is untrusted, so the admin installs it. Non-superusers see the query text of their
// own statements only. Optional: the lab still starts if the server was not started with the library.
async function installStatStatements(client, role) {
  try {
    await client.query(`CREATE SCHEMA IF NOT EXISTS extensions AUTHORIZATION ${role}`);
    await client.query('CREATE EXTENSION IF NOT EXISTS pg_stat_statements WITH SCHEMA extensions');
    await client.query(
      `GRANT EXECUTE ON FUNCTION extensions.pg_stat_statements_reset(oid, oid, bigint, boolean) TO ${role}`,
    );
  } catch (err) {
    console.warn(`pg_stat_statements not installed: ${err.message}`);
  }
}

/** Restores the original ShopSphere data from datasets/*.sql. Drops everything else in the public schema. */
async function resetDatabase() {
  const datasets = path.join(config.courseRoot, 'datasets');
  const [schemaSql, seedSql] = await Promise.all([
    fs.readFile(path.join(datasets, '01-schema.sql'), 'utf8'),
    fs.readFile(path.join(datasets, '02-seed.sql'), 'utf8'),
  ]);
  await withClient('admin', async (client) => {
    await client.query(
      'SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE usename = $1 AND pid <> pg_backend_pid()',
      [config.learner.user],
    );
    await client.query('BEGIN');
    try {
      await client.query('DROP SCHEMA public CASCADE');
      await client.query('CREATE SCHEMA public AUTHORIZATION pg_database_owner');
      await client.query('GRANT USAGE ON SCHEMA public TO PUBLIC');
      for (const stmt of grantStatements(client)) await client.query(stmt);
      await client.query(`SET LOCAL ROLE ${client.escapeIdentifier(config.learner.user)}`);
      await client.query(schemaSql);
      await client.query(seedSql);
      await client.query('COMMIT');
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {});
      throw err;
    }
  }, { statement_timeout: 60000 });
}

module.exports = {
  SqlError,
  runScript,
  runCheck,
  runReference,
  describeSchema,
  ping,
  bootstrap,
  resetDatabase,
};

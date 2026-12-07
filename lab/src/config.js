'use strict';

const path = require('node:path');

function env(name, fallback) {
  const value = process.env[name];
  return value === undefined || value === '' ? fallback : value;
}

function intEnv(name, fallback) {
  const value = Number.parseInt(env(name, String(fallback)), 10);
  if (!Number.isInteger(value) || value <= 0) {
    throw new Error(`${name} must be a positive integer`);
  }
  return value;
}

function roleName(name, fallback) {
  const value = env(name, fallback);
  if (!/^[a-z_][a-z0-9_]{0,62}$/.test(value)) {
    throw new Error(`${name} must be a lower-case SQL identifier`);
  }
  return value;
}

const extraHosts = env('LAB_ALLOWED_HOSTS', '')
  .split(',')
  .map((h) => h.trim().toLowerCase())
  .filter(Boolean);

const config = Object.freeze({
  // Defaults to loopback; the container sets LAB_BIND=0.0.0.0 and Compose publishes on 127.0.0.1 only.
  bind: env('LAB_BIND', '127.0.0.1'),
  port: intEnv('PORT', 8080),
  courseRoot: path.resolve(env('COURSE_ROOT', path.join(__dirname, '..', '..'))),
  db: Object.freeze({
    host: env('PGHOST', '127.0.0.1'),
    port: intEnv('PGPORT', 5432),
    database: env('PGDATABASE', 'sql_practice'),
  }),
  admin: Object.freeze({
    user: env('LAB_ADMIN_USER', 'postgres'),
    password: env('LAB_ADMIN_PASSWORD', 'practice'),
  }),
  learner: Object.freeze({
    user: roleName('LAB_LEARNER_USER', 'learner'),
    password: env('LAB_LEARNER_PASSWORD', 'learner'),
  }),
  limits: Object.freeze({
    statementTimeoutMs: intEnv('LAB_STATEMENT_TIMEOUT_MS', 10000),
    lockTimeoutMs: intEnv('LAB_LOCK_TIMEOUT_MS', 3000),
    maxRowsPerResult: intEnv('LAB_MAX_ROWS', 1000),
    maxBodyBytes: 64 * 1024,
  }),
  allowedHosts: new Set(['localhost', '127.0.0.1', '[::1]', ...extraHosts]),
});

module.exports = config;

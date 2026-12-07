'use strict';

const http = require('node:http');
const fs = require('node:fs/promises');
const path = require('node:path');
const config = require('./config');
const db = require('./db');
const { loadCatalog, publicCatalog } = require('./catalog');
const { checkAnswer, expectedResult, requiredColumns } = require('./checker');

const PUBLIC_DIR = path.join(__dirname, '..', 'public');
const STATIC_FILES = new Map([
  ['/', ['index.html', 'text/html; charset=utf-8']],
  ['/app.js', ['app.js', 'text/javascript; charset=utf-8']],
  ['/style.css', ['style.css', 'text/css; charset=utf-8']],
]);
const SECURITY_HEADERS = {
  'Content-Security-Policy': "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; "
    + "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'no-referrer',
  'Cache-Control': 'no-store',
};
const MAX_CONCURRENT_DB_OPS = 8;
const CATALOG_TTL_MS = 3000;

let activeDbOps = 0;
let resetting = false;
let catalogCache = { at: 0, value: null };

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const requiredColumnsCache = new Map();

// Tells the UI which columns each answer must contain. Cached per reference query, so edits to a
// solution file are picked up without re-running unchanged references.
async function annotateRequiredColumns(catalog) {
  for (const task of catalog.tasks.values()) {
    const key = `${task.columns.join(',')}\n${task.reference}`;
    if (!requiredColumnsCache.has(key)) {
      try {
        requiredColumnsCache.set(key, await requiredColumns(task));
      } catch (err) {
        console.error(`[lab] reference query for ${task.id} failed: ${err.message}`);
      }
    }
    task.requiredColumns = requiredColumnsCache.get(key) || [];
  }
}

async function getCatalog() {
  if (!catalogCache.value || Date.now() - catalogCache.at > CATALOG_TTL_MS) {
    const catalog = await loadCatalog(config.courseRoot);
    await annotateRequiredColumns(catalog);
    catalogCache = { at: Date.now(), value: catalog };
  }
  return catalogCache.value;
}

function send(res, status, body, contentType = 'application/json; charset=utf-8') {
  const payload = typeof body === 'string' || Buffer.isBuffer(body) ? body : JSON.stringify(body);
  res.writeHead(status, { ...SECURITY_HEADERS, 'Content-Type': contentType, 'Content-Length': Buffer.byteLength(payload) });
  res.end(payload);
}

function hostnameOf(hostHeader) {
  if (!hostHeader) return '';
  const host = hostHeader.toLowerCase();
  return host.startsWith('[') ? host.slice(0, host.indexOf(']') + 1) : host.split(':')[0];
}

// Blocks DNS-rebinding and cross-site requests: the lab answers only to localhost names,
// and state-changing calls must be same-origin JSON (a plain HTML form cannot send that).
function assertTrustedRequest(req) {
  if (!config.allowedHosts.has(hostnameOf(req.headers.host))) {
    throw new HttpError(403, 'Host not allowed. Open the lab via http://localhost.');
  }
  if (req.method === 'POST') {
    const origin = req.headers.origin;
    if (origin) {
      let originHost;
      try {
        originHost = new URL(origin).host.toLowerCase();
      } catch {
        throw new HttpError(403, 'Bad Origin header.');
      }
      if (originHost !== String(req.headers.host).toLowerCase()) throw new HttpError(403, 'Cross-origin request blocked.');
    }
    if (!String(req.headers['content-type'] || '').startsWith('application/json')) {
      throw new HttpError(415, 'Content-Type must be application/json.');
    }
  }
}

async function readJson(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > config.limits.maxBodyBytes) throw new HttpError(413, 'Request too large.');
    chunks.push(chunk);
  }
  try {
    const value = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
    if (value === null || typeof value !== 'object' || Array.isArray(value)) throw new Error('not an object');
    return value;
  } catch {
    throw new HttpError(400, 'Body must be a JSON object.');
  }
}

function requireString(body, field, { optional = false } = {}) {
  const value = body[field];
  if (optional && value === undefined) return undefined;
  if (typeof value !== 'string') throw new HttpError(400, `"${field}" must be a string.`);
  return value;
}

async function withDbSlot(fn) {
  if (resetting) throw new HttpError(503, 'The database is being reset. Try again in a moment.');
  if (activeDbOps >= MAX_CONCURRENT_DB_OPS) throw new HttpError(429, 'Too many queries running. Wait for one to finish.');
  activeDbOps += 1;
  try {
    return await fn();
  } finally {
    activeDbOps -= 1;
  }
}

async function findTask(taskId) {
  const task = (await getCatalog()).tasks.get(taskId);
  if (!task) throw new HttpError(404, `Unknown task "${taskId}".`);
  return task;
}

const routes = {
  'GET /api/health': async () => ({ ok: true, database: await db.ping() }),

  'GET /api/catalog': async () => publicCatalog(await getCatalog()),

  'GET /api/schema': () => withDbSlot(() => db.describeSchema()),

  'POST /api/run': async (body) => {
    const sql = requireString(body, 'sql');
    if (sql.trim() === '') throw new HttpError(400, 'Write a query first.');
    return withDbSlot(async () => {
      try {
        return { ok: true, ...(await db.runScript(sql)) };
      } catch (err) {
        if (err instanceof db.SqlError) return { ok: false, error: err.payload };
        throw err;
      }
    });
  },

  'POST /api/check': async (body) => {
    const task = await findTask(requireString(body, 'taskId'));
    const sql = requireString(body, 'sql');
    return withDbSlot(() => checkAnswer(task, sql));
  },

  'POST /api/expected': async (body) => {
    const task = await findTask(requireString(body, 'taskId'));
    return withDbSlot(() => expectedResult(task));
  },

  'POST /api/reset': async () => {
    if (resetting) throw new HttpError(409, 'A reset is already running.');
    resetting = true;
    try {
      await db.resetDatabase();
      return { ok: true, message: 'Database restored to the original ShopSphere data.' };
    } finally {
      resetting = false;
    }
  },
};

async function serveStatic(req, res) {
  const entry = STATIC_FILES.get(new URL(req.url, 'http://localhost').pathname);
  if (!entry) return false;
  const [file, type] = entry;
  send(res, 200, await fs.readFile(path.join(PUBLIC_DIR, file)), type);
  return true;
}

async function handle(req, res) {
  const started = Date.now();
  try {
    assertTrustedRequest(req);
    const pathname = new URL(req.url, 'http://localhost').pathname;
    const route = routes[`${req.method} ${pathname}`];
    if (route) {
      const body = req.method === 'POST' ? await readJson(req) : undefined;
      send(res, 200, await route(body));
    } else if (req.method !== 'GET' || !(await serveStatic(req, res))) {
      throw new HttpError(404, 'Not found.');
    }
  } catch (err) {
    if (err instanceof HttpError) {
      send(res, err.status, { ok: false, error: { message: err.message } });
    } else {
      console.error(`[lab] ${req.method} ${req.url} failed:`, err.message);
      send(res, 500, { ok: false, error: { message: 'Internal error. See the lab container logs.' } });
    }
  } finally {
    // Never log request bodies: they contain learner SQL.
    console.log(`[lab] ${req.method} ${req.url} ${res.statusCode} ${Date.now() - started}ms`);
  }
}

async function bootstrapWithRetry(attempts = 30, delayMs = 2000) {
  for (let i = 1; i <= attempts; i += 1) {
    try {
      await db.bootstrap();
      return;
    } catch (err) {
      if (i === attempts) throw err;
      console.log(`[lab] waiting for database (${err.message})`);
      await new Promise((resolve) => setTimeout(resolve, delayMs));
    }
  }
}

async function main() {
  await bootstrapWithRetry();
  const catalog = await getCatalog();
  console.log(`[lab] ${catalog.tasks.size} auto-checked tasks loaded from ${config.courseRoot}`);

  const server = http.createServer(handle);
  server.requestTimeout = 60000;
  server.listen(config.port, config.bind, () => {
    console.log(`[lab] listening on ${config.bind}:${config.port}`);
  });

  const shutdown = () => server.close(() => process.exit(0));
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

main().catch((err) => {
  console.error('[lab] failed to start:', err.message);
  process.exit(1);
});

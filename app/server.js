// A small notes + file upload API. One process, Postgres over the local
// Unix socket, uploaded files on disk. Everything the server setup has to
// look after: a database, files, logs and a health check.
'use strict';

const http = require('node:http');
const fs = require('node:fs');
const fsp = require('node:fs/promises');
const path = require('node:path');
const crypto = require('node:crypto');
const { pipeline } = require('node:stream/promises');
const { Pool } = require('pg');

const PORT = Number(process.env.PORT || 3000);
const HOST = process.env.HOST || '127.0.0.1';
const UPLOAD_DIR = process.env.UPLOAD_DIR || '/var/lib/app/uploads';
const MAX_UPLOAD = Number(process.env.MAX_UPLOAD_BYTES || 5 * 1024 * 1024);
// Total size of all uploads. A public box must not turn into a free file host.
const STORAGE_QUOTA = Number(process.env.STORAGE_QUOTA_BYTES || 1024 * 1024 * 1024);
// Every /api/* request needs "Authorization: Bearer <API_TOKEN>". setup.sh generates it.
const API_TOKEN = process.env.API_TOKEN || '';
if (API_TOKEN.length < 32) {
  process.stderr.write('API_TOKEN must be set to at least 32 characters (see /etc/app/app.env)\n');
  process.exit(1);
}
const TOKEN_BUF = Buffer.from(`Bearer ${API_TOKEN}`);
// At most this many uploads at once. Bodies go to temp files before the quota lock,
// so in-flight uploads can add up to UPLOAD_SLOTS x MAX_UPLOAD on top of the quota.
const UPLOAD_SLOTS = Number(process.env.UPLOAD_SLOTS || 4);
// /healthz fails when the disk has less than this free, so the uptime check warns you.
const MIN_FREE_BYTES = Number(process.env.MIN_FREE_BYTES || 200 * 1024 * 1024);
let uploadsInFlight = 0;
const startedAt = Date.now();

// PGHOST=/var/run/postgresql and peer auth: no password exists to leak.
const pool = new Pool({ max: Number(process.env.PG_POOL_MAX || 10) });

function log(level, msg, extra = {}) {
  process.stdout.write(JSON.stringify({ level, msg, ...extra }) + '\n');
}

function authorized(req) {
  const got = Buffer.from(String(req.headers.authorization || ''));
  return got.length === TOKEN_BUF.length && crypto.timingSafeEqual(got, TOKEN_BUF);
}

async function usedBytes(db) {
  const { rows } = await db.query('SELECT coalesce(sum(bytes), 0)::bigint AS bytes FROM files');
  return Number(rows[0].bytes);
}

function send(res, status, body) {
  const json = JSON.stringify(body);
  res.writeHead(status, { 'content-type': 'application/json', 'content-length': Buffer.byteLength(json) });
  res.end(json);
}

async function readJson(req, limit = 64 * 1024) {
  let size = 0;
  const chunks = [];
  for await (const chunk of req) {
    size += chunk.length;
    if (size > limit) throw Object.assign(new Error('body too large'), { status: 413 });
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
  } catch {
    throw Object.assign(new Error('invalid JSON'), { status: 400 });
  }
}

async function migrate() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS notes (
      id bigserial PRIMARY KEY,
      title text NOT NULL,
      body text NOT NULL DEFAULT '',
      created_at timestamptz NOT NULL DEFAULT now()
    );
    CREATE TABLE IF NOT EXISTS files (
      id bigserial PRIMARY KEY,
      name text NOT NULL,
      sha256 text NOT NULL,
      bytes bigint NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now()
    );
    CREATE INDEX IF NOT EXISTS notes_created_at_idx ON notes (created_at DESC);
  `);
}

async function handle(req, res) {
  const url = new URL(req.url, 'http://localhost');
  const p = url.pathname;

  if (p === '/healthz' && req.method === 'GET') {
    // Healthy means the whole path works: the database answers and the upload dir is writable.
    await pool.query('SELECT 1');
    await fsp.access(UPLOAD_DIR, fs.constants.W_OK);
    const st = await fsp.statfs(UPLOAD_DIR);
    const free = st.bavail * st.bsize;
    if (free < MIN_FREE_BYTES) return send(res, 503, { ok: false, error: 'disk almost full', free_bytes: free });
    return send(res, 200, { ok: true, uptime_s: Math.round((Date.now() - startedAt) / 1000) });
  }

  if (p.startsWith('/api/') && !authorized(req)) {
    return send(res, 401, { error: 'missing or wrong bearer token' });
  }

  if (p === '/api/notes' && req.method === 'GET') {
    const limit = Math.min(Number(url.searchParams.get('limit') || 20), 100);
    const { rows } = await pool.query(
      'SELECT id, title, body, created_at FROM notes ORDER BY created_at DESC LIMIT $1',
      [limit],
    );
    return send(res, 200, rows);
  }

  if (p === '/api/notes' && req.method === 'POST') {
    const { title, body = '' } = await readJson(req);
    if (typeof title !== 'string' || !title.trim() || title.length > 200 || typeof body !== 'string') {
      return send(res, 400, { error: 'title (1-200 chars) and body (string) are required' });
    }
    const { rows } = await pool.query(
      'INSERT INTO notes (title, body) VALUES ($1, $2) RETURNING id, created_at',
      [title.trim(), body.slice(0, 10000)],
    );
    return send(res, 201, rows[0]);
  }

  const noteMatch = p.match(/^\/api\/notes\/(\d+)$/);
  if (noteMatch && req.method === 'GET') {
    const { rows } = await pool.query('SELECT id, title, body, created_at FROM notes WHERE id = $1', [noteMatch[1]]);
    return rows.length ? send(res, 200, rows[0]) : send(res, 404, { error: 'not found' });
  }

  if (p === '/api/files' && req.method === 'POST') {
    // Uploads must say their size up front (no chunked bodies). Node never hands us
    // more body than Content-Length, and we count the bytes that really arrive.
    if (req.headers['content-length'] === undefined) {
      req.resume();
      return send(res, 411, { error: 'Content-Length is required' });
    }
    const declared = Number(req.headers['content-length']);
    if (!Number.isSafeInteger(declared) || declared > MAX_UPLOAD) {
      req.resume();
      return send(res, 413, { error: 'file too large' });
    }
    if (uploadsInFlight >= UPLOAD_SLOTS) {
      req.resume();
      return send(res, 503, { error: 'too many uploads at once, try again' });
    }
    // Take the slot now, before any await, so concurrent requests cannot all pass the check.
    uploadsInFlight++;
    res.on('close', () => uploadsInFlight--);
    // Early answer without reading the body. The locked check below is the real one.
    if ((await usedBytes(pool)) + declared > STORAGE_QUOTA) {
      req.resume();
      return send(res, 507, { error: 'storage quota reached' });
    }
    const name = String(req.headers['x-filename'] || 'upload.bin').replace(/[^\w.-]/g, '_').slice(0, 100);
    const tmp = path.join(UPLOAD_DIR, `.tmp-${crypto.randomUUID()}`);
    const hash = crypto.createHash('sha256');
    let bytes = 0;
    try {
      await pipeline(
        req,
        async function* (source) {
          for await (const chunk of source) {
            bytes += chunk.length;
            if (bytes > MAX_UPLOAD) throw Object.assign(new Error('file too large'), { status: 413 });
            hash.update(chunk);
            yield chunk;
          }
        },
        fs.createWriteStream(tmp, { flags: 'wx', mode: 0o640 }),
      );
      if (bytes !== declared) throw Object.assign(new Error('body shorter than Content-Length'), { status: 400 });
      const sha256 = hash.digest('hex');

      // Check the quota and insert in one transaction, under a lock, so two uploads
      // at the same time cannot both fit into the last free space.
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        await client.query("SELECT pg_advisory_xact_lock(hashtext('files_quota'))");
        if ((await usedBytes(client)) + bytes > STORAGE_QUOTA) {
          await client.query('ROLLBACK');
          throw Object.assign(new Error('storage quota reached'), { status: 507 });
        }
        await fsp.rename(tmp, path.join(UPLOAD_DIR, sha256));
        const { rows } = await client.query(
          'INSERT INTO files (name, sha256, bytes) VALUES ($1, $2, $3) RETURNING id',
          [name, sha256, bytes],
        );
        await client.query('COMMIT');
        return send(res, 201, { id: rows[0].id, sha256, bytes });
      } catch (err) {
        await client.query('ROLLBACK').catch(() => {});
        throw err;
      } finally {
        client.release();
      }
    } catch (err) {
      await fsp.rm(tmp, { force: true });
      throw err;
    }
  }

  const fileMatch = p.match(/^\/api\/files\/(\d+)$/);
  if (fileMatch && req.method === 'GET') {
    const { rows } = await pool.query('SELECT name, sha256, bytes FROM files WHERE id = $1', [fileMatch[1]]);
    if (!rows.length) return send(res, 404, { error: 'not found' });
    res.writeHead(200, {
      'content-type': 'application/octet-stream',
      'content-length': rows[0].bytes,
      'content-disposition': `attachment; filename="${rows[0].name}"`,
    });
    return pipeline(fs.createReadStream(path.join(UPLOAD_DIR, rows[0].sha256)), res);
  }

  return send(res, 404, { error: 'not found' });
}

const server = http.createServer((req, res) => {
  const t0 = process.hrtime.bigint();
  handle(req, res)
    .catch((err) => {
      const status = err.status || 500;
      if (status >= 500) log('error', err.message, { path: req.url });
      if (!res.headersSent) send(res, status, { error: status >= 500 ? 'internal error' : err.message });
      else res.destroy();
    })
    .finally(() => {
      if (res.statusCode >= 500) {
        const ms = Number(process.hrtime.bigint() - t0) / 1e6;
        log('warn', 'request failed', { method: req.method, path: req.url, status: res.statusCode, ms });
      }
    });
});

server.keepAliveTimeout = 65_000;

async function start() {
  // Postgres can come up a little after us on boot. Retry instead of crashing.
  for (let attempt = 1; ; attempt++) {
    try {
      await migrate();
      break;
    } catch (err) {
      if (attempt >= 30) throw err;
      log('warn', 'database not ready, retrying', { attempt, error: err.message });
      await new Promise((r) => setTimeout(r, 1000));
    }
  }
  await fsp.mkdir(UPLOAD_DIR, { recursive: true });
  // Temp files left by a crash or a kill -9 in the middle of an upload.
  for (const f of await fsp.readdir(UPLOAD_DIR)) {
    if (f.startsWith('.tmp-')) await fsp.rm(path.join(UPLOAD_DIR, f), { force: true });
  }
  server.listen(PORT, HOST, () => log('info', 'listening', { host: HOST, port: PORT, node: process.version }));
}

function shutdown(signal) {
  log('info', 'shutting down', { signal });
  server.close(() => pool.end().then(() => process.exit(0)));
  setTimeout(() => process.exit(1), 10_000).unref();
}
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));

start().catch((err) => {
  log('error', 'startup failed', { error: err.message });
  process.exit(1);
});

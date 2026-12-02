// Integration test: starts server.js against a real Postgres (PG* env vars) and checks
// auth, uploads, the size limit and the storage quota. Run: node --test test.mjs
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import net from 'node:net';

const PORT = 3999;
const BASE = `http://127.0.0.1:${PORT}`;
const TOKEN = 'a'.repeat(64);
const auth = { authorization: `Bearer ${TOKEN}` };
let proc;

before(async () => {
  proc = spawn(process.execPath, ['server.js'], {
    cwd: import.meta.dirname,
    env: {
      ...process.env,
      PORT: String(PORT),
      API_TOKEN: TOKEN,
      UPLOAD_DIR: mkdtempSync(join(tmpdir(), 'uploads-')),
      MAX_UPLOAD_BYTES: '1000',
      STORAGE_QUOTA_BYTES: '2500',
    },
    stdio: 'inherit',
  });
  for (let i = 0; i < 50; i++) {
    try {
      if ((await fetch(`${BASE}/healthz`)).ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 200));
  }
  throw new Error('server did not start');
});

after(() => proc.kill('SIGTERM'));

test('health check is public', async () => {
  assert.equal((await fetch(`${BASE}/healthz`)).status, 200);
});

test('API needs the bearer token', async () => {
  assert.equal((await fetch(`${BASE}/api/notes`)).status, 401);
  assert.equal((await fetch(`${BASE}/api/notes`, { headers: { authorization: 'Bearer wrong' } })).status, 401);
  assert.equal((await fetch(`${BASE}/api/notes`, { headers: auth })).status, 200);
});

test('create and read a note', async () => {
  const res = await fetch(`${BASE}/api/notes`, {
    method: 'POST',
    headers: { ...auth, 'content-type': 'application/json' },
    body: JSON.stringify({ title: 'hello', body: 'world' }),
  });
  assert.equal(res.status, 201);
  const { id } = await res.json();
  const note = await (await fetch(`${BASE}/api/notes/${id}`, { headers: auth })).json();
  assert.equal(note.title, 'hello');
});

// Sends a raw HTTP request so the Content-Length header can lie.
function rawUpload(declared, body) {
  return new Promise((resolve, reject) => {
    const sock = net.connect(PORT, '127.0.0.1');
    let data = '';
    sock.on('data', (d) => (data += d));
    sock.on('end', () => resolve(data));
    sock.on('error', reject);
    sock.write(
      `POST /api/files HTTP/1.1\r\nHost: x\r\nAuthorization: Bearer ${TOKEN}\r\n` +
        `Content-Length: ${declared}\r\nConnection: close\r\n\r\n`,
    );
    sock.end(body);
  });
}

test('upload limit, lying Content-Length and storage quota', async () => {
  const up = (n) => fetch(`${BASE}/api/files`, { method: 'POST', headers: auth, body: Buffer.alloc(n, n % 251) });

  assert.equal((await up(1001)).status, 413); // over MAX_UPLOAD_BYTES (1000)

  const chunked = await fetch(`${BASE}/api/files`, {
    method: 'POST',
    headers: auth,
    body: new ReadableStream({ start(c) { c.enqueue(new Uint8Array(10)); c.close(); } }),
    duplex: 'half',
  });
  assert.equal(chunked.status, 411); // no Content-Length

  // Says 10 bytes, sends 5000. Node reads at most 10 bytes as the body and rejects the
  // rest as a broken request, so nothing bigger than the declared size is ever stored.
  const lie = await rawUpload(10, Buffer.alloc(5000, 7));
  assert.match(lie, /^HTTP\/1\.1 (400|201)/);
  if (lie.startsWith('HTTP/1.1 201')) assert.match(lie, /"bytes":10\b/);

  // Says 900 bytes, sends 10, then closes: rejected, nothing stored.
  const short = await rawUpload(900, Buffer.alloc(10, 8));
  assert.doesNotMatch(short, /^HTTP\/1\.1 201/);

  const ok = await up(1000);
  assert.equal(ok.status, 201);
  const { id, bytes } = await ok.json();
  assert.equal(bytes, 1000);
  const file = await fetch(`${BASE}/api/files/${id}`, { headers: auth });
  assert.equal(Buffer.from(await file.arrayBuffer()).length, 1000);
  assert.equal((await up(999)).status, 201); // 1999 (or 2009) of 2500 used

  // Two uploads at once that each fit, but not both: exactly one may win.
  const statuses = (await Promise.all([up(400), up(401)])).map((r) => r.status).sort();
  assert.deepEqual(statuses, [201, 507]);

  assert.equal((await up(200)).status, 507);
});

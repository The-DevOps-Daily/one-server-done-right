// Integration test: starts server.js against a real Postgres (PG* env vars) and checks
// auth, uploads, the size limit and the storage quota. Run: node --test test.mjs
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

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

test('upload limit and storage quota', async () => {
  const up = (n) => fetch(`${BASE}/api/files`, { method: 'POST', headers: auth, body: Buffer.alloc(n, 1) });
  assert.equal((await up(1001)).status, 413);
  const ok = await up(1000);
  assert.equal(ok.status, 201);
  const { id, bytes } = await ok.json();
  assert.equal(bytes, 1000);
  const file = await fetch(`${BASE}/api/files/${id}`, { headers: auth });
  assert.equal(Buffer.from(await file.arrayBuffer()).length, 1000);
  assert.equal((await up(999)).status, 201); // 1999 of 2500 used
  assert.equal((await up(900)).status, 507); // would be 2899
});

/* A db.json that is there but cannot be read is not a fresh instance. It used to boot as one, and
   the next sign-up saved an empty account list over everybody. The real server.js in a child: it
   must refuse to start, say why, and leave the file byte for byte as it was. */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import net from 'node:net';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const API = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const freePort = () => new Promise(r => {
  const s = net.createServer(); s.listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => r(p)); });
});

// Boots server.js over a db.json with this content (none at all for null), and waits until it
// either answers or exits.
async function boot(t, content) {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'gym-corrupt-'));
  const file = path.join(dataDir, 'db.json');
  if (content !== null) fs.writeFileSync(file, content);
  const port = await freePort();
  const child = spawn(process.execPath, ['server.js'], {
    cwd: API, stdio: ['ignore', 'pipe', 'pipe'],
    env: { ...process.env, PORT: String(port), DATA_DIR: dataDir, ORIGIN: 'http://localhost:8080', RP_ID: 'localhost' }
  });
  const h = { log: '', code: undefined, up: false, file };
  child.stdout.on('data', d => h.log += d);
  child.stderr.on('data', d => h.log += d);
  child.on('close', code => { h.code = code; });
  t.after(() => { child.kill('SIGKILL'); fs.rmSync(dataDir, { recursive: true, force: true }); });
  for (let i = 0; i < 100 && !h.up && h.code === undefined; i++) {
    try { h.up = (await fetch(`http://127.0.0.1:${port}/api/health`)).ok; } catch { /* not up yet */ }
    if (!h.up) await new Promise(r => setTimeout(r, 100));
  }
  return h;
}

const whole = JSON.stringify({ users: [{ id: 'u1', name: 'One' }], creds: [{ id: 'SECRETCRED', userId: 'u1' }], subs: [], invites: [] });
const damaged = {
  'cut short': whole.slice(0, 70),
  'garbage after a credential': '"SECRETCRED" ' + whole,
  empty: '',
  null: 'null',
  'a list': '[]',
  'users is not a list': '{"users":{},"creds":[]}'
};
for (const [name, content] of Object.entries(damaged)) {
  test(`a damaged db.json (${name}) stops the server and is left alone`, async t => {
    const h = await boot(t, content);
    assert.equal(h.up, false, 'it must not serve an empty instance');
    assert.equal(h.code, 1, h.log);
    assert.match(h.log, /Cannot read the account database .*db\.json/);
    assert.ok(!h.log.includes('SECRETCRED'), 'credentials stay out of the log');
    assert.equal(fs.readFileSync(h.file, 'utf8'), content);
  });
}

test('no db.json at all is a fresh instance, and one from before subs and invites still loads', async t => {
  assert.ok((await boot(t, null)).up);
  assert.ok((await boot(t, '{"users":[],"creds":[]}')).up);
});

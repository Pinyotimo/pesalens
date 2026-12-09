import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';

import { createNseStore, nseRouter } from './nse.js';

const sample = [
  {
    symbol: 'SCOM',
    name: 'Safaricom',
    price: 100,
    change: 1,
    changePercent: 1,
    volume: 1000,
    dividendYield: 4,
    updatedAt: new Date().toISOString(),
  },
];

async function withServer(store, { apiKey = null, allowAnon = false }, fn) {
  const app = express();
  app.use(
    '/api',
    nseRouter({
      store,
      apiKey,
      allowAnon,
      rateLimit: { windowMs: 60_000, max: 100 },
    }),
  );
  const server = app.listen(0);
  await new Promise((r) => server.once('listening', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    await fn(base);
  } finally {
    await new Promise((r) => server.close(r));
  }
}

async function seededStore() {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'nse-anon-'));
  return createNseStore({
    file: path.join(dir, 'cache.json'),
    log: { debug() {}, warn() {} },
    fetchQuotes: async () => sample,
  });
}

test('fails closed with a helpful hint when no key and no opt-in', async () => {
  const store = await seededStore();
  await withServer(store, { apiKey: null, allowAnon: false }, async (base) => {
    const res = await fetch(`${base}/api/nse`);
    assert.equal(res.status, 503);
    assert.match((await res.json()).error, /NSE_ALLOW_ANON=1/);
  });
});

test('allows anonymous reads when NSE_ALLOW_ANON is on', async () => {
  const store = await seededStore();
  await store.refresh();
  await withServer(store, { apiKey: null, allowAnon: true }, async (base) => {
    const res = await fetch(`${base}/api/nse`);
    assert.equal(res.status, 200);
    assert.equal((await res.json()).quotes.length, 1);
  });
});

test('still requires the key when one is configured, even with the opt-in', async () => {
  const store = await seededStore();
  await store.refresh();
  const app = express();
  app.use(
    '/api',
    nseRouter({
      store,
      apiKey: 'secret',
      allowAnon: true,
      rateLimit: { windowMs: 60_000, max: 100 },
    }),
  );
  const server = app.listen(0);
  await new Promise((r) => server.once('listening', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    assert.equal((await fetch(`${base}/api/nse`)).status, 401);
    assert.equal(
      (await fetch(`${base}/api/nse`, { headers: { 'x-api-key': 'secret' } }))
        .status,
      200,
    );
  } finally {
    await new Promise((r) => server.close(r));
  }
});
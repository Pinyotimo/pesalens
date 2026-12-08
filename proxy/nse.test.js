import assert from 'node:assert/strict';
import { test } from 'node:test';
import express from 'express';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {
  createNseStore,
  isTradingNow,
  nseRouter,
  startNseScheduler,
} from './nse.js';

const KEY = 'test-key';

const sampleFeed = async () => [
  {
    symbol: 'SCOM',
    name: 'Safaricom',
    price: 100,
    change: 0,
    changePercent: 0,
    volume: 1,
    dividendYield: 0,
    updatedAt: new Date().toISOString(),
  },
];

function eatIso(y, m, d, h, min) {
  return new Date(Date.UTC(y, m - 1, d, h - 3, min));
}

test('trading hours are weekdays 09:00-15:00 EAT', () => {
  assert.equal(isTradingNow(eatIso(2026, 12, 11, 9, 0)), true); // Fri 09:00
  assert.equal(isTradingNow(eatIso(2026, 12, 11, 14, 59)), true);
  assert.equal(isTradingNow(eatIso(2026, 12, 11, 15, 0)), false);
  assert.equal(isTradingNow(eatIso(2026, 12, 11, 8, 59)), false);
  assert.equal(isTradingNow(eatIso(2026, 12, 12, 12, 0)), false); // Sat
  assert.equal(isTradingNow(eatIso(2026, 12, 13, 12, 0)), false); // Sun
  assert.equal(isTradingNow(eatIso(2026, 12, 14, 12, 0)), true); // Mon
});

test('store refreshes, persists and reloads the cache', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'nse-'));
  const file = path.join(dir, 'cache.json');
  let calls = 0;
  const store = createNseStore({
    file,
    log: { debug() {}, warn() {} },
    fetchQuotes: async () => {
      calls++;
      return [
        {
          symbol: 'SCOM',
          name: 'Safaricom',
          price: 100,
          change: 1,
          changePercent: 1,
          volume: 10,
          dividendYield: 4,
          updatedAt: new Date().toISOString(),
        },
      ];
    },
  });

  assert.equal(store.get(), null);
  const data = await store.refresh();
  assert.equal(calls, 1);
  assert.equal(data.quotes.length, 1);
  assert.equal(data.source, 'sample');

  const reloaded = createNseStore({ file, log: { debug() {}, warn() {} } });
  assert.equal((await reloaded.load()).quotes.length, 1);
});

test('store surfaces feed failures', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'nse-'));
  const store = createNseStore({
    file: path.join(dir, 'cache.json'),
    log: { debug() {}, warn() {} },
    fetchQuotes: async () => {
      throw new Error('feed down');
    },
  });
  await assert.rejects(() => store.refresh(), /feed down/);
});

async function withServer(store, rateLimit, fn) {
  const app = express();
  app.use('/api', nseRouter({ store, apiKey: KEY, rateLimit }));
  const server = app.listen(0);
  await new Promise((r) => server.once('listening', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    await fn(base);
  } finally {
    await new Promise((r) => server.close(r));
  }
}

test('endpoint requires the api key and returns the cache', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'nse-'));
  const store = createNseStore({
    file: path.join(dir, 'cache.json'),
    log: { debug() {}, warn() {} },
    fetchQuotes: sampleFeed,
  });

  await withServer(store, undefined, async (base) => {
    assert.equal((await fetch(`${base}/api/nse`)).status, 401);
    assert.equal(
      (await fetch(`${base}/api/nse`, { headers: { 'x-api-key': 'wrong' } })).status,
      401,
    );
    assert.equal((await fetch(`${base}/api/nse`, { headers: { 'x-api-key': KEY } })).status, 503);

    await store.refresh();
    const res = await fetch(`${base}/api/nse`, { headers: { 'x-api-key': KEY } });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.quotes.length, 1);
  });
});

test('rate limit returns 429', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'nse-'));
  const store = createNseStore({
    file: path.join(dir, 'cache.json'),
    log: { debug() {}, warn() {} },
    fetchQuotes: sampleFeed,
  });

  await withServer(store, { windowMs: 60_000, max: 2 }, async (base) => {
    await store.refresh();
    const statuses = [];
    for (let i = 0; i < 4; i++) {
      const res = await fetch(`${base}/api/nse`, { headers: { 'x-api-key': KEY } });
      statuses.push(res.status);
    }
    assert.deepEqual(statuses, [200, 200, 429, 429]);
  });
});

test('refresh endpoint propagates feed failures', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'nse-'));
  const store = createNseStore({
    file: path.join(dir, 'cache.json'),
    log: { debug() {}, warn() {} },
    fetchQuotes: async () => {
      throw new Error('boom');
    },
  });

  await withServer(store, undefined, async (base) => {
    const res = await fetch(`${base}/api/nse/refresh`, {
      method: 'POST',
      headers: { 'x-api-key': KEY },
    });
    assert.equal(res.status, 502);
    assert.match((await res.json()).error, /boom/);
  });
});

test('scheduler refreshes while trading and stops when not', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'nse-'));
  let refreshes = 0;
  const store = createNseStore({
    file: path.join(dir, 'cache.json'),
    log: { debug() {}, warn() {} },
    fetchQuotes: async () => {
      refreshes++;
      return [
        {
          symbol: 'SCOM',
          name: 'Safaricom',
          price: 100,
          change: 0,
          changePercent: 0,
          volume: 1,
          dividendYield: 0,
          updatedAt: new Date().toISOString(),
        },
      ];
    },
  });

  const stop = startNseScheduler({
    store,
    intervalMs: 20,
    isTrading: () => true,
    log: { warn() {}, debug() {} },
  });
  await new Promise((r) => setTimeout(r, 120));
  stop();
  assert.ok(refreshes >= 1);

  const before = refreshes;
  const stop2 = startNseScheduler({
    store,
    intervalMs: 20,
    isTrading: () => false,
    log: { warn() {}, debug() {} },
  });
  await new Promise((r) => setTimeout(r, 100));
  stop2();
  assert.equal(refreshes, before);
});
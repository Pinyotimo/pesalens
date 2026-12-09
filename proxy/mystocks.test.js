import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';

import { createMystocksFetcher } from './mystocks.js';
import { createNseStore } from './nse.js';

function response(body, status = 200, headers = {}) {
  return {
    ok: status >= 200 && status < 300,
    status,
    headers: { get: (name) => headers[String(name).toLowerCase()] ?? null },
    json: async () => body,
  };
}

test('normalizes MyStocks quotes to the proxy feed shape', async () => {
  const fetchImpl = async (url, options) => {
    assert.match(url, /\/market\/quotes\?symbols=SCOM\.KE%2CEQTY\.KE/);
    assert.equal(options.headers['x-api-key'], 'test-key');
    return response({
      quotes: [
        {
          symbol: 'SCOM.KE',
          name: 'Safaricom PLC',
          price: 100.5,
          change: 1.5,
          change_pct: 0.015,
          volume: 1234,
          asOf: '2026-12-09T09:30:00Z',
        },
        {
          symbol: 'EQTY.KE',
          name: 'Equity Group',
          price: 30,
          change: -0.3,
          change_pct: -0.01,
          volume: 100,
        },
        { symbol: 'BROKEN.KE', name: 'Broken', price: 'not-a-number' },
      ],
      not_found: ['BROKEN.KE'],
    });
  };

  const fetchQuotes = createMystocksFetcher({
    apiKey: 'test-key',
    symbols: ['SCOM.KE', 'EQTY.KE', 'BROKEN.KE'],
    fetchImpl,
  });
  const quotes = await fetchQuotes();

  assert.deepEqual(quotes.map((quote) => quote.symbol), ['SCOM', 'EQTY']);
  assert.equal(quotes[0].name, 'Safaricom PLC');
  assert.equal(quotes[0].price, 100.5);
  assert.equal(quotes[0].changePercent, 1.5);
  assert.equal(quotes[1].changePercent, -1);
  assert.equal(quotes[0].volume, 1234);
  assert.equal(quotes[0].dividendYield, 0);
  assert.equal(quotes[0].updatedAt, '2026-12-09T09:30:00Z');
});

test('rejects 401 and 429 with actionable errors', async () => {
  let calls = 0;
  const unauthorized = createMystocksFetcher({
    apiKey: 'bad-key',
    fetchImpl: async () => {
      calls += 1;
      return response({ error: 'unauthorized' }, 401);
    },
  });
  await assert.rejects(unauthorized(), /rejected the API key \(401\/403\)/);
  assert.equal(calls, 2);

  const limited = createMystocksFetcher({
    apiKey: 'test-key',
    fetchImpl: async () =>
      response({ error: 'rate limited' }, 429, { 'retry-after': '30' }),
  });
  await assert.rejects(limited(), /rate limit reached \(429\), retry after 30s/);
});

test('rejects a response without a quotes array', async () => {
  const fetchQuotes = createMystocksFetcher({
    apiKey: 'test-key',
    fetchImpl: async () => response({ error: 'bad request' }, 200),
  });
  await assert.rejects(fetchQuotes(), /missing a quotes array/);
});

test('requires an API key', () => {
  assert.throws(() => createMystocksFetcher({ apiKey: '' }), /MYSTOCKS_API_KEY/);
});

test('store labels MyStocks data and caches it', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'pesa-mystocks-'));
  try {
    const store = createNseStore({
      file: path.join(dir, 'nse.json'),
      sourceLabel: 'mystocks',
      fetchQuotes: async () => [
        {
          symbol: 'SCOM',
          name: 'Safaricom PLC',
          price: 100.5,
          change: 1.5,
          changePercent: 1.5,
          volume: 1234,
          dividendYield: 0,
          updatedAt: '2026-12-09T09:30:00Z',
        },
      ],
    });
    const data = await store.refresh();
    assert.equal(data.source, 'mystocks');
    assert.equal(data.quotes.length, 1);
    assert.equal(data.quotes[0].symbol, 'SCOM');
    assert.ok(Date.parse(data.updatedAt) > 0);
    assert.equal(data.quotes[0].updatedAt, '2026-12-09T09:30:00Z');
  } finally {
    await fs.rm(dir, { recursive: true, force: true });
  }
});


test('reads MyStocks changePct, lastPriceUpdate and sandbox flag', async () => {
  const fetchImpl = async () =>
    response({
      data: [
        {
          symbol: 'SCOM.KE',
          name: 'Safaricom PLC',
          price: 33.8,
          change: -0.295,
          changePct: -0.00295,
          volume: 4125885,
          lastPriceUpdate: '2026-12-09T10:46:23.320Z',
          sandbox: true,
        },
      ],
      not_found: [],
      meta: {},
    });

  const quotes = await createMystocksFetcher({
    apiKey: 'test-key',
    symbols: ['SCOM.KE'],
    fetchImpl,
  })();

  assert.equal(quotes.length, 1);
  assert.equal(quotes[0].changePercent, -0.295);
  assert.equal(quotes[0].updatedAt, '2026-12-09T10:46:23.320Z');
  assert.equal(quotes[0].sandbox, true);
});

test('store marks MyStocks sandbox quotes as sandbox', async () => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'pesa-mystocks-sandbox-'));
  try {
    const store = createNseStore({
      file: path.join(dir, 'nse.json'),
      sourceLabel: 'mystocks',
      fetchQuotes: async () => [
        {
          symbol: 'SCOM',
          name: 'Safaricom PLC',
          price: 33.8,
          change: -0.295,
          changePercent: -0.295,
          volume: 4125885,
          dividendYield: 0,
          sandbox: true,
          updatedAt: '2026-12-09T10:46:23.320Z',
        },
      ],
    });
    const data = await store.refresh();
    assert.equal(data.source, 'mystocks-sandbox');
  } finally {
    await fs.rm(dir, { recursive: true, force: true });
  }
});

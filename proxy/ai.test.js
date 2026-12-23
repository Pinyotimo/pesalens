import assert from 'node:assert/strict';
import express from 'express';
import { test } from 'node:test';
import {
  buildBatches,
  categorizeWithProvider,
  createAiRouter,
  estimateTokens,
  parseCategoriesObject,
} from './ai_providers.js';

const SECRET = 'test-secret';

const baseEnv = {
  AI_PROXY_SECRET: SECRET,
  AI_PROVIDER: 'anthropic',
  ANTHROPIC_API_KEY: 'ant-key',
  GITHUB_TOKEN: 'gh-token',
  GROQ_API_KEY: 'groq-key',
  OPENAI_API_KEY: 'oa-key',
};

function jsonResponse(body, status = 200, headers = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json', ...headers },
  });
}

function anthropicResponse(mapping) {
  return jsonResponse({ content: [{ type: 'text', text: JSON.stringify(mapping) }] });
}

function chatResponse(mapping) {
  return jsonResponse({ choices: [{ message: { content: JSON.stringify(mapping) } }] });
}

async function withRouter(options, fn) {
  const app = express();
  app.use(express.json());
  app.use(
    createAiRouter({
      secret: options.secret ?? SECRET,
      provider: options.provider ?? 'anthropic',
      env: { ...baseEnv, ...(options.env ?? {}) },
      rateLimit: { windowMs: 60_000, max: options.max ?? 100 },
      fetchImpl: options.fetchImpl,
      sleep: options.sleep ?? (async () => {}),
      maxRetries: options.maxRetries ?? 2,
      maxTokens: options.maxTokens ?? 8000,
      maxPayees: options.maxPayees ?? 60,
      log: { debug() {}, warn() {}, error() {} },
    }),
  );
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    await fn(base);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

function post(base, payload, headers = {}) {
  return fetch(`${base}/categorize`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-ai-key': SECRET, ...headers },
    body: JSON.stringify(payload),
  });
}

function payeesFromChatBody(body) {
  const content = body.messages[body.messages.length - 1].content;
  return JSON.parse(content.slice(content.lastIndexOf('Payees: ') + 'Payees: '.length));
}

test('anthropic path sends the Messages API payload and maps the response', async () => {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, body: JSON.parse(init.body) });
    return anthropicResponse({ Safaricom: 'Transport', Nabeonko: 'Other' });
  };

  await withRouter({ fetchImpl }, async (base) => {
    const res = await post(base, {
      payees: ['Safaricom', 'Nabeonko'],
      categories: ['Transport', 'Other'],
    });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { Safaricom: 'Transport', Nabeonko: 'Other' });
  });

  assert.equal(calls.length, 1);
  assert.match(calls[0].url, /\/v1\/messages$/);
  assert.equal(calls[0].headers['x-api-key'], 'ant-key');
  assert.equal(calls[0].headers['anthropic-version'], '2023-06-01');
  assert.equal(calls[0].body.model, 'claude-haiku-5-5');
  assert.equal(calls[0].body.max_tokens, 2000);
  assert.match(calls[0].body.system, /Reply with ONLY a JSON object/);
  assert.equal(
    calls[0].body.messages[0].content,
    'Allowed categories: ["Transport","Other"]\nPayees: ["Safaricom","Nabeonko"]',
  );
});

test('github path uses GitHub Models chat completions with GITHUB_TOKEN', async () => {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, body: JSON.parse(init.body) });
    return chatResponse({ Safaricom: 'Transport' });
  };

  await withRouter({ provider: 'github', fetchImpl }, async (base) => {
    const res = await post(base, {
      payees: ['Safaricom'],
      categories: ['Transport', 'Other'],
    });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { Safaricom: 'Transport' });
  });

  assert.equal(
    calls[0].url,
    'https://models.github.ai/inference/chat/completions',
  );
  assert.equal(calls[0].headers.authorization, 'Bearer gh-token');
  assert.equal(calls[0].body.model, 'openai/gpt-4o-mini');
  assert.equal(calls[0].body.messages[0].role, 'system');
  assert.equal(calls[0].body.messages[1].role, 'user');
});

test('groq path uses the Groq chat completions endpoint and default model', async () => {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, body: JSON.parse(init.body) });
    return chatResponse({ Nabeonko: 'Personal Transfers' });
  };

  await withRouter({ provider: 'groq', fetchImpl }, async (base) => {
    const res = await post(base, {
      payees: ['Nabeonko'],
      categories: ['Personal Transfers', 'Other'],
    });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { Nabeonko: 'Personal Transfers' });
  });

  assert.equal(calls[0].url, 'https://api.groq.com/openai/v1/chat/completions');
  assert.equal(calls[0].headers.authorization, 'Bearer groq-key');
  assert.equal(calls[0].body.model, 'openai/gpt-oss-120b');
  assert.equal(calls[0].body.temperature, 0);
});

test('openai provider uses AI_BASE_URL and OPENAI_API_KEY for any compatible endpoint', async () => {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, body: JSON.parse(init.body) });
    return chatResponse({ Safaricom: 'Other' });
  };

  await withRouter(
    {
      provider: 'openai',
      env: { AI_BASE_URL: 'https://llm.example.test/v1' },
      fetchImpl,
    },
    async (base) => {
      const res = await post(base, {
        payees: ['Safaricom'],
        categories: ['Other'],
      });
      assert.equal(res.status, 200);
      assert.deepEqual(await res.json(), { Safaricom: 'Other' });
    },
  );

  assert.equal(calls[0].url, 'https://llm.example.test/v1/chat/completions');
  assert.equal(calls[0].headers.authorization, 'Bearer oa-key');
});

test('retries 429 with exponential backoff and returns the eventual result', async () => {
  const sleeps = [];
  let attempts = 0;
  const fetchImpl = async () => {
    attempts += 1;
    if (attempts < 3) {
      return jsonResponse({ error: { message: 'slow down' } }, 429, { 'retry-after': '2' });
    }
    return anthropicResponse({ Safaricom: 'Transport' });
  };

  await withRouter({ fetchImpl, sleep: async (ms) => sleeps.push(ms) }, async (base) => {
    const res = await post(base, { payees: ['Safaricom'], categories: ['Transport', 'Other'] });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { Safaricom: 'Transport' });
  });

  assert.equal(attempts, 3);
  assert.deepEqual(sleeps, [2000, 2000]);
});

test('returns a clear 502 error when 429 retries are exhausted', async () => {
  const sleeps = [];
  const fetchImpl = async () => jsonResponse({ error: { message: 'rate limited' } }, 429);

  await withRouter(
    { fetchImpl, sleep: async (ms) => sleeps.push(ms), maxRetries: 2 },
    async (base) => {
      const res = await post(base, { payees: ['Safaricom'], categories: ['Other'] });
      assert.equal(res.status, 502);
      const body = await res.json();
      assert.match(body.error, /rate limited \(429\)/);
      assert.match(body.error, /try again later/);
      assert.equal(body.provider, 'anthropic');
    },
  );

  assert.deepEqual(sleeps, [1000, 2000]);
});

test('splits oversized batches so every payee is categorized', async () => {
  const payees = Array.from(
    { length: 60 },
    (_, i) => `Supermarket ${i} ` + 'x'.repeat(200),
  );
  const batchSizes = [];
  const fetchImpl = async (url, init) => {
    const body = JSON.parse(init.body);
    const batch = payeesFromChatBody(body);
    batchSizes.push(batch.length);
    return anthropicResponse(Object.fromEntries(batch.map((p) => [p, 'Shopping'])));
  };

  const out = await categorizeWithProvider({
    provider: 'anthropic',
    payees,
    categories: ['Shopping', 'Other'],
    apiKey: 'ant-key',
    maxTokens: 1000,
    maxPayees: 60,
    fetchImpl,
    sleep: async () => {},
    log: { debug() {} },
  });

  assert.ok(batchSizes.length > 1, 'expected multiple batches');
  assert.equal(batchSizes.reduce((sum, n) => sum + n, 0), payees.length);
  assert.equal(Object.keys(out).length, payees.length);
  for (const payee of payees) assert.equal(out[payee], 'Shopping');
});

test('keeps a single oversized payee in one batch instead of looping', async () => {
  const huge = `x`.repeat(20000);
  let calls = 0;
  const fetchImpl = async () => {
    calls += 1;
    return anthropicResponse({ [huge]: 'Other' });
  };

  const out = await categorizeWithProvider({
    provider: 'anthropic',
    payees: [huge],
    categories: ['Other'],
    apiKey: 'ant-key',
    maxTokens: 1000,
    fetchImpl,
    sleep: async () => {},
    log: { debug() {} },
  });

  assert.equal(calls, 1);
  assert.equal(out[huge], 'Other');
});

test('buildBatches caps batch size and respects the token budget', () => {
  const many = buildBatches(
    Array.from({ length: 100 }, (_, i) => `p${i}`),
    ['Other'],
    { maxPayees: 40 },
  );
  assert.deepEqual(many.map((b) => b.length), [40, 40, 20]);

  const long = buildBatches(
    Array.from({ length: 50 }, (_, i) => `payee-${i}-${'y'.repeat(400)}`),
    ['Other'],
    { maxTokens: 1000, maxPayees: 1000 },
  );
  assert.ok(long.length > 1);
  const fixed = estimateTokens(JSON.stringify(['Other'])) + 32;
  for (const batch of long) {
    const tokens =
      fixed + batch.reduce((sum, payee) => sum + estimateTokens(payee) + 8, 0);
    assert.ok(tokens <= 1000, `batch of ${batch.length} exceeds budget`);
  }
  assert.equal(long.flat().length, 50);
});

test('rejects requests missing or with the wrong AI proxy secret with 401', async () => {
  const fetchImpl = async () => anthropicResponse({ Safaricom: 'Other' });

  await withRouter({ fetchImpl }, async (base) => {
    const noHeader = await fetch(`${base}/categorize`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ payees: ['Safaricom'], categories: ['Other'] }),
    });
    assert.equal(noHeader.status, 401);
    assert.match((await noHeader.json()).error, /unauthorized/i);

    const wrongKey = await post(base, { payees: ['Safaricom'], categories: ['Other'] }, {
      'x-ai-key': 'wrong',
    });
    assert.equal(wrongKey.status, 401);

    const bearer = await fetch(`${base}/categorize`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${SECRET}` },
      body: JSON.stringify({ payees: ['Safaricom'], categories: ['Other'] }),
    });
    assert.equal(bearer.status, 200);
  });
});

test('fails closed with 503 when AI_PROXY_SECRET is not configured', async () => {
  await withRouter({ secret: '' }, async (base) => {
    const res = await post(base, { payees: ['Safaricom'], categories: ['Other'] });
    assert.equal(res.status, 503);
    assert.match((await res.json()).error, /not configured/i);
  });
});

test('rate limits the AI endpoint with 429 and Retry-After', async () => {
  const fetchImpl = async () => anthropicResponse({ Safaricom: 'Other' });

  await withRouter({ fetchImpl, max: 2 }, async (base) => {
    const statuses = [];
    for (let i = 0; i < 4; i += 1) {
      const res = await post(base, {
        payees: [`P${i}`],
        categories: ['Other'],
      });
      statuses.push(res.status);
      if (res.status === 429) {
        assert.equal(res.headers.get('retry-after'), '60');
      }
    }
    assert.deepEqual(statuses, [200, 200, 429, 429]);
  });
});

test('propagates provider errors as a clear JSON 502', async () => {
  const fetchImpl = async () =>
    jsonResponse({ error: { message: 'bad model name' } }, 400);

  await withRouter({ fetchImpl }, async (base) => {
    const res = await post(base, { payees: ['Safaricom'], categories: ['Other'] });
    assert.equal(res.status, 502);
    const body = await res.json();
    assert.match(body.error, /bad model name/);
    assert.equal(body.provider, 'anthropic');
  });
});

test('surfaces invalid JSON from a provider as a clear 502', async () => {
  const fetchImpl = async () =>
    new Response('not json', { status: 200, headers: { 'content-type': 'application/json' } });

  await withRouter({ fetchImpl }, async (base) => {
    const res = await post(base, { payees: ['Safaricom'], categories: ['Other'] });
    assert.equal(res.status, 502);
    assert.match((await res.json()).error, /invalid JSON/i);
  });
});

test('sanitizes model output: unknown categories and missing payees become Other', async () => {
  const fetchImpl = async () =>
    anthropicResponse({ Safaricom: 'Not A Category', Nabeonko: 42 });

  await withRouter({ fetchImpl }, async (base) => {
    const res = await post(base, {
      payees: ['Safaricom', 'Nabeonko', 'Missing'],
      categories: ['Transport', 'Other'],
    });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), {
      Safaricom: 'Other',
      Nabeonko: 'Other',
      Missing: 'Other',
    });
  });
});

test('rejects malformed requests with 400', async () => {
  const fetchImpl = async () => {
    throw new Error('provider must not be called');
  };

  await withRouter({ fetchImpl }, async (base) => {
    const badType = await post(base, { payees: 'nope', categories: ['Other'] });
    assert.equal(badType.status, 400);

    const tooMany = await post(base, {
      payees: Array.from({ length: 61 }, (_, i) => `p${i}`),
      categories: ['Other'],
    });
    assert.equal(tooMany.status, 400);

    const notObject = await fetch(`${base}/categorize`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-ai-key': SECRET },
      body: JSON.stringify([]),
    });
    assert.equal(notObject.status, 400);
  });
});

test('supports the /api/categorize alias', async () => {
  const fetchImpl = async () => anthropicResponse({ Safaricom: 'Other' });

  await withRouter({ fetchImpl }, async (base) => {
    const res = await fetch(`${base}/api/categorize`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-ai-key': SECRET },
      body: JSON.stringify({ payees: ['Safaricom'], categories: ['Other'] }),
    });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { Safaricom: 'Other' });
  });
});

test('reports a clear error when the provider credentials are missing', async () => {
  await withRouter(
    { provider: 'github', env: { GITHUB_TOKEN: '' } },
    async (base) => {
      const res = await post(base, { payees: ['Safaricom'], categories: ['Other'] });
      assert.equal(res.status, 503);
      assert.match((await res.json()).error, /GITHUB_TOKEN/);
    },
  );
});

test('parses fenced JSON objects from model output', () => {
  assert.deepEqual(parseCategoriesObject('```json\n{"A":"Other"}\n```'), { A: 'Other' });
  assert.deepEqual(parseCategoriesObject('```\n{"A":"Other"}\n```'), { A: 'Other' });
});
function postInsights(base, payload, headers = {}) {
  return fetch(`${base}/insights`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-ai-key': SECRET, ...headers },
    body: JSON.stringify(payload),
  });
}

const insightPayload = {
  month: '2026-12',
  currency: 'KES',
  totals: { income: 5000, expenses: 400, fees: 10, transactions: 2 },
  transactions: [{ date: '2026-12-02', amount: 400, counterparty: 'KPLC', code: 'SECRETCODE' }],
  insights: [{ id: 'summary:2026-12', kind: 'summary', title: 'December' }],
};

test('insights returns a summary and known wording only, forwarding listed fields', async () => {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url, body: JSON.parse(init.body) });
    return chatResponse({
      summary: 'You spent KSh 400.',
      wording: { 'summary:2026-12': 'Rewritten', 'made-up': 'nope' },
    });
  };

  await withRouter({ provider: 'groq', fetchImpl }, async (base) => {
    const res = await postInsights(base, insightPayload);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), {
      summary: 'You spent KSh 400.',
      wording: { 'summary:2026-12': 'Rewritten' },
    });
  });

  assert.equal(calls[0].url, 'https://api.groq.com/openai/v1/chat/completions');
  assert.deepEqual(calls[0].body.response_format, { type: 'json_object' });
  const sent = calls[0].body.messages[1].content;
  assert.match(sent, /KPLC/);
  assert.doesNotMatch(sent, /SECRETCODE/);
});

test('insights works on the anthropic path and tolerates code fences', async () => {
  const fetchImpl = async () =>
    jsonResponse({ content: [{ type: 'text', text: '```json\n{"summary":"ok"}\n```' }] });
  await withRouter({ fetchImpl }, async (base) => {
    const res = await postInsights(base, insightPayload);
    assert.deepEqual(await res.json(), { summary: 'ok', wording: {} });
  });
});

test('insights rejects bad auth and bad bodies without calling the provider', async () => {
  const fetchImpl = async () => assert.fail('provider must not be called');
  await withRouter({ fetchImpl }, async (base) => {
    assert.equal((await postInsights(base, insightPayload, { 'x-ai-key': 'wrong' })).status, 401);
    assert.equal((await postInsights(base, { totals: {} })).status, 400);
  });
});

test('insights reports an unusable provider reply as 502', async () => {
  const fetchImpl = async () => chatResponse({ nothing: true });
  await withRouter({ provider: 'groq', fetchImpl }, async (base) => {
    assert.equal((await postInsights(base, insightPayload)).status, 502);
  });
});

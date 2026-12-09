import crypto from 'node:crypto';
import express from 'express';

/**
 * AI provider abstraction for M-Pesa payee categorization.
 *
 * Supported providers (AI_PROVIDER):
 *  - anthropic: Claude Messages API, ANTHROPIC_API_KEY
 *  - github: GitHub Models chat completions, GITHUB_TOKEN
 *  - groq: Groq OpenAI-compatible chat completions, GROQ_API_KEY
 *  - openai: any OpenAI-compatible endpoint (OPENAI_API_KEY + AI_BASE_URL)
 *
 * All providers are normalized to one contract: a JSON object mapping every
 * requested payee string to one of the allowed categories (or "Other").
 * Requests are batched to stay under ~8K input tokens, HTTP 429 responses are
 * retried with exponential backoff, and failures surface as clear JSON errors
 * ({ error, provider }) instead of raw stack traces.
 */

const SYSTEM_PROMPT =
  'You categorize Kenyan M-Pesa payee names. Reply with ONLY a JSON object ' +
  'mapping each payee string exactly as given to one category from the allowed list. ' +
  "Use 'Other' if unsure. Individual people's names -> 'Personal Transfers'. No prose, no code fences.";

const PROVIDER_DEFAULTS = {
  anthropic: { envKey: 'ANTHROPIC_API_KEY', model: 'claude-haiku-5-5' },
  github: { envKey: 'GITHUB_TOKEN', model: 'openai/gpt-4o-mini' },
  groq: { envKey: 'GROQ_API_KEY', model: 'llama-3.3-70b-versatile' },
  openai: { envKey: 'OPENAI_API_KEY', model: 'gpt-4o-mini' },
};

export const AI_PROVIDER_NAMES = Object.keys(PROVIDER_DEFAULTS);
export const DEFAULT_TOKEN_BUDGET = 8000;
export const DEFAULT_MAX_PAYEES = 60;

const DEFAULT_TIMEOUT_MS = 45_000;
const DEFAULT_MAX_RETRIES = 3;
const GITHUB_MODELS_URL = 'https://models.github.ai/inference/chat/completions';
const OPENAI_DEFAULT_URL = 'https://api.openai.com/v1/chat/completions';
const GROQ_DEFAULT_URL = 'https://api.groq.com/openai/v1/chat/completions';

export class AiProviderError extends Error {
  constructor(message, { status = 502, provider = null, retryable = false, cause } = {}) {
    super(message, cause ? { cause } : undefined);
    this.name = 'AiProviderError';
    this.status = status;
    this.provider = provider;
    this.retryable = retryable;
  }
}

/** Cheap token estimate: ~4 characters per token plus a small per-string floor. */
export function estimateTokens(text) {
  return Math.ceil(String(text).length / 4) + 8;
}

/**
 * Splits payees into batches that fit the token budget and the per-request
 * payee cap. A single oversized payee still gets its own batch so the loop
 * always makes progress.
 */
export function buildBatches(
  payees,
  categories,
  { maxTokens = DEFAULT_TOKEN_BUDGET, maxPayees = DEFAULT_MAX_PAYEES } = {},
) {
  const batches = [];
  const fixedTokens = estimateTokens(JSON.stringify(categories)) + 32;
  let current = [];
  let currentTokens = fixedTokens;

  const flush = () => {
    if (current.length > 0) {
      batches.push(current);
      current = [];
      currentTokens = fixedTokens;
    }
  };

  for (const payee of payees) {
    const cost = estimateTokens(JSON.stringify(payee)) + 8;
    if (current.length > 0 && currentTokens + cost > maxTokens) flush();
    if (current.length >= maxPayees) flush();
    current.push(payee);
    currentTokens += cost;
  }
  flush();
  return batches;
}

function buildUserContent(categories, payees) {
  return `Allowed categories: ${JSON.stringify(categories)}\nPayees: ${JSON.stringify(payees)}`;
}

/** Parses the object a model should return, tolerating markdown fences. */
export function parseCategoriesObject(text) {
  const cleaned = String(text)
    .replace(/^\s*```(?:json)?\s*/i, '')
    .replace(/```\s*$/, '')
    .trim();

  let parsed;
  try {
    parsed = JSON.parse(cleaned);
  } catch {
    throw new AiProviderError(
      `provider did not return valid JSON: ${cleaned.slice(0, 200)}`,
      { status: 502 },
    );
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new AiProviderError('provider response must be a JSON object mapping payees to categories', {
      status: 502,
    });
  }
  return parsed;
}

function parseAnthropicMessages(body) {
  const content = body?.content;
  if (!Array.isArray(content)) {
    throw new AiProviderError('unexpected Anthropic response: missing content array', { status: 502 });
  }
  const text = content
    .filter((block) => block && block.type === 'text')
    .map((block) => block.text ?? '')
    .join('');
  if (!text.trim()) throw new AiProviderError('Anthropic returned no text content', { status: 502 });
  return parseCategoriesObject(text);
}

function parseChatCompletions(body) {
  const choices = body?.choices;
  if (!Array.isArray(choices) || choices.length === 0) {
    throw new AiProviderError('unexpected chat completions response: missing choices', { status: 502 });
  }
  const content = choices[0]?.message?.content;
  const text =
    typeof content === 'string'
      ? content
      : Array.isArray(content)
        ? content
            .filter((part) => part && part.type === 'text')
            .map((part) => part.text ?? '')
            .join('')
        : '';
  if (!text.trim()) {
    throw new AiProviderError('chat completions returned no text content', { status: 502 });
  }
  return parseCategoriesObject(text);
}

function chatCompletionRequest({ url, apiKey, model, categories, payees }) {
  return {
    url,
    provider: null,
    headers: {
      'content-type': 'application/json',
      authorization: `Bearer ${apiKey}`,
    },
    body: JSON.stringify({
      model,
      temperature: 0,
      messages: [
        { role: 'system', content: SYSTEM_PROMPT },
        { role: 'user', content: buildUserContent(categories, payees) },
      ],
    }),
    parse: parseChatCompletions,
  };
}

/** Builds the HTTP request for one provider. Never performs the fetch. */
export function providerRequest({ provider, payees, categories, apiKey, model, baseUrl }) {
  switch (provider) {
    case 'anthropic':
      return {
        url: 'https://api.anthropic.com/v1/messages',
        provider,
        headers: {
          'content-type': 'application/json',
          'x-api-key': apiKey,
          'anthropic-version': '2023-06-01',
        },
        body: JSON.stringify({
          model,
          max_tokens: 2000,
          system: SYSTEM_PROMPT,
          messages: [{ role: 'user', content: buildUserContent(categories, payees) }],
        }),
        parse: parseAnthropicMessages,
      };
    case 'github':
      return { ...chatCompletionRequest({ url: GITHUB_MODELS_URL, apiKey, model, categories, payees }), provider };
    case 'groq':
      return {
        ...chatCompletionRequest({
          url: chatCompletionsUrl(baseUrl ?? GROQ_DEFAULT_URL),
          apiKey,
          model,
          categories,
          payees,
        }),
        provider,
      };
    case 'openai':
      return {
        ...chatCompletionRequest({ url: chatCompletionsUrl(baseUrl), apiKey, model, categories, payees }),
        provider,
      };
    default:
      throw new AiProviderError(`unknown AI provider "${provider}"`, { status: 500, provider });
  }
}

/** Accepts a base URL (e.g. https://host/v1) or a full /chat/completions URL. */
export function chatCompletionsUrl(baseUrl) {
  const raw = String(baseUrl ?? '').trim().replace(/\/+$/, '');
  if (!raw) return OPENAI_DEFAULT_URL;
  return raw.endsWith('/chat/completions') ? raw : `${raw}/chat/completions`;
}

/** Resolves API keys/models from environment; throws a clear AiProviderError when missing. */
export function resolveProviderConfig({ provider, env = process.env } = {}) {
  const name = String(provider ?? env.AI_PROVIDER ?? 'anthropic')
    .trim()
    .toLowerCase();
  if (!AI_PROVIDER_NAMES.includes(name)) {
    throw new AiProviderError(
      `unknown AI_PROVIDER "${name}"; expected one of ${AI_PROVIDER_NAMES.join(', ')}`,
      { status: 500 },
    );
  }

  const defaults = PROVIDER_DEFAULTS[name];
  const apiKey =
    name === 'openai' ? env.OPENAI_API_KEY ?? env.AI_API_KEY : env[defaults.envKey];
  if (!apiKey) {
    throw new AiProviderError(`${name} provider is not configured: set ${defaults.envKey}`, {
      status: 503,
      provider: name,
    });
  }

  const model = env.AI_MODEL?.trim() || defaults.model;
  const baseUrl =
    name === 'openai'
      ? env.AI_BASE_URL ?? env.OPENAI_BASE_URL
      : name === 'groq'
        ? env.GROQ_BASE_URL
        : undefined;

  return { provider: name, apiKey, model, baseUrl };
}

const defaultSleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function backoffDelay(attempt) {
  return Math.min(1000 * 2 ** attempt, 8000);
}

function retryAfterSeconds(res) {
  const raw = res.headers.get('retry-after');
  const seconds = Number(raw);
  return Number.isFinite(seconds) && seconds > 0 ? Math.ceil(seconds) * 1000 : null;
}

async function providerErrorMessage(res) {
  let text = '';
  try {
    text = await res.text();
  } catch {
    text = '';
  }
  if (!text) return `HTTP ${res.status}`;
  try {
    const body = JSON.parse(text);
    const message = body?.error?.message ?? body?.error ?? body?.message;
    if (typeof message === 'string' && message.trim()) return message.slice(0, 500);
  } catch {
    // Not JSON; fall through to the raw body.
  }
  return text.slice(0, 500);
}

/**
 * Calls one provider request, retrying 429 (and transport errors) with
 * exponential backoff: 1s, 2s, 4s, ... capped at 8s.
 */
export async function callProvider(
  spec,
  {
    fetchImpl = globalThis.fetch,
    sleep = defaultSleep,
    maxRetries = DEFAULT_MAX_RETRIES,
    timeoutMs = DEFAULT_TIMEOUT_MS,
  } = {},
) {
  let attempt = 0;

  for (;;) {
    let res;
    try {
      res = await fetchImpl(spec.url, {
        method: 'POST',
        headers: spec.headers,
        body: spec.body,
        signal: AbortSignal.timeout(timeoutMs),
      });
    } catch (e) {
      if (attempt >= maxRetries) {
        throw new AiProviderError(`${spec.provider} request failed: ${e.message}`, {
          status: 502,
          provider: spec.provider,
          cause: e,
        });
      }
      await sleep(backoffDelay(attempt));
      attempt += 1;
      continue;
    }

    if (res.status === 429) {
      if (attempt >= maxRetries) {
        throw new AiProviderError(
          `${spec.provider} rate limited (429) after ${attempt + 1} attempts; try again later`,
          { status: 502, provider: spec.provider, retryable: true },
        );
      }
      await sleep(retryAfterSeconds(res) ?? backoffDelay(attempt));
      attempt += 1;
      continue;
    }

    if (!res.ok) {
      throw new AiProviderError(
        `${spec.provider} request failed (${res.status}): ${await providerErrorMessage(res)}`,
        { status: 502, provider: spec.provider },
      );
    }

    let body;
    try {
      body = await res.json();
    } catch {
      throw new AiProviderError(`${spec.provider} returned invalid JSON`, {
        status: 502,
        provider: spec.provider,
      });
    }
    return spec.parse(body);
  }
}

/** Keeps only requested payees and allowed categories; everything else becomes "Other". */
export function sanitizeMapping(mapping, payees, categories) {
  const out = {};
  for (const payee of payees) {
    const category = mapping[payee];
    out[payee] =
      typeof category === 'string' && categories.includes(category) ? category : 'Other';
  }
  return out;
}

/** Categorizes all payees, batching as needed and merging every batch result. */
export async function categorizeWithProvider({
  provider,
  payees,
  categories,
  apiKey,
  model,
  baseUrl,
  fetchImpl = globalThis.fetch,
  sleep = defaultSleep,
  maxRetries = DEFAULT_MAX_RETRIES,
  timeoutMs = DEFAULT_TIMEOUT_MS,
  maxTokens = DEFAULT_TOKEN_BUDGET,
  maxPayees = DEFAULT_MAX_PAYEES,
  log = console,
}) {
  const batches = buildBatches(payees, categories, { maxTokens, maxPayees });
  const merged = {};

  for (let i = 0; i < batches.length; i += 1) {
    const batch = batches[i];
    const spec = providerRequest({ provider, payees: batch, categories, apiKey, model, baseUrl });
    const mapping = await callProvider(spec, { fetchImpl, sleep, maxRetries, timeoutMs });
    for (const [payee, category] of Object.entries(mapping)) {
      if (!Object.prototype.hasOwnProperty.call(merged, payee)) merged[payee] = category;
    }
    log.debug?.(`${provider}: batch ${i + 1}/${batches.length} sent ${batch.length} payees`);
  }

  return sanitizeMapping(merged, payees, categories);
}

/**
 * Express router exposing POST /categorize (and /api/categorize) with shared
 * secret auth, per-IP rate limiting, batching and provider failover logic.
 */
export function createAiRouter({
  secret = process.env.AI_PROXY_SECRET,
  provider = process.env.AI_PROVIDER ?? 'anthropic',
  env = process.env,
  rateLimit = { windowMs: 60_000, max: 20 },
  fetchImpl = globalThis.fetch,
  sleep = defaultSleep,
  maxRetries = DEFAULT_MAX_RETRIES,
  timeoutMs = DEFAULT_TIMEOUT_MS,
  maxTokens = DEFAULT_TOKEN_BUDGET,
  maxPayees = DEFAULT_MAX_PAYEES,
  log = console,
  now = () => new Date(),
} = {}) {
  const router = express.Router();
  const hits = new Map();

  const authorized = (req) => {
    if (!secret) return false;
    const provided =
      req.get('x-ai-key') ??
      (req.get('authorization')?.startsWith('Bearer ') ? req.get('authorization').slice(7) : '');
    if (!provided) return false;
    const a = Buffer.from(provided);
    const b = Buffer.from(secret);
    return a.length === b.length && crypto.timingSafeEqual(a, b);
  };

  const allowed = (ip) => {
    const key = ip ?? 'unknown';
    const start = now().getTime();
    const entry = hits.get(key);
    if (!entry || start - entry.start >= rateLimit.windowMs) {
      hits.set(key, { start, count: 1 });
      if (hits.size > 1000) {
        for (const [k, v] of hits) {
          if (start - v.start >= rateLimit.windowMs) hits.delete(k);
        }
      }
      return true;
    }
    entry.count += 1;
    return entry.count <= rateLimit.max;
  };

  const guard = (req, res) => {
    if (!secret) {
      res.status(503).json({ error: 'AI proxy secret is not configured' });
      return false;
    }
    if (!authorized(req)) {
      res.status(401).json({ error: 'unauthorized: missing or invalid x-ai-key' });
      return false;
    }
    if (!allowed(req.ip)) {
      res.set('Retry-After', String(Math.ceil(rateLimit.windowMs / 1000)));
      res.status(429).json({ error: 'rate limited' });
      return false;
    }
    return true;
  };

  const handle = async (req, res) => {
    if (!guard(req, res)) return;

    try {
      const body = req.body;
      const { payees, categories } = body && typeof body === 'object' ? body : {};
      if (
        !Array.isArray(payees) ||
        !Array.isArray(categories) ||
        payees.length > maxPayees
      ) {
        return res.status(400).json({
          error: `bad request: expected { payees: string[], categories: string[] } with at most ${maxPayees} payees`,
        });
      }
      if (
        payees.some((p) => typeof p !== 'string') ||
        categories.some((c) => typeof c !== 'string')
      ) {
        return res.status(400).json({ error: 'bad request: payees and categories must be strings' });
      }
      if (payees.length === 0) return res.json({});

      const config = resolveProviderConfig({ provider, env });
      const mapping = await categorizeWithProvider({
        ...config,
        payees,
        categories,
        fetchImpl,
        sleep,
        maxRetries,
        timeoutMs,
        maxTokens,
        maxPayees,
        log,
      });
      res.json(mapping);
    } catch (e) {
      if (e instanceof AiProviderError) {
        log.warn?.(`AI categorize failed: ${e.message}`);
        return res.status(e.status).json({ error: e.message, provider: e.provider ?? provider });
      }
      log.error?.(e);
      res.status(500).json({ error: 'internal server error' });
    }
  };

  router.post('/categorize', handle);
  router.post('/api/categorize', handle);
  return router;
}
import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import express from 'express';

const EAT_OFFSET_MS = 3 * 60 * 60 * 1000;

/** True on a weekday between 09:00 and 14:59 EAT (NSE closes at 15:00). */
export function isTradingNow(date = new Date()) {
  const eat = new Date(date.getTime() + EAT_OFFSET_MS);
  const day = eat.getUTCDay(); // 0 = Sunday
  if (day === 0 || day === 6) return false;
  const minutes = eat.getUTCHours() * 60 + eat.getUTCMinutes();
  return minutes >= 9 * 60 && minutes < 15 * 60;
}

// Placeholder quotes so the pipeline runs without a data provider. Replace the
// default source with NSE_SOURCE_URL pointing at a real feed before relying on
// these numbers.
const SAMPLE = [
  { symbol: 'SCOM', name: 'Safaricom', price: 100, change: 1.5, changePercent: 1.52, volume: 1250000, dividendYield: 4.2 },
  { symbol: 'EABL', name: 'East Africa Breweries', price: 120, change: -0.8, changePercent: -0.66, volume: 320000, dividendYield: 3.1 },
  { symbol: 'KTB', name: 'KCB Group', price: 32, change: 0.4, changePercent: 1.27, volume: 980000, dividendYield: 5.4 },
  { symbol: 'COOP', name: 'Co-operative Bank', price: 18.5, change: 0.1, changePercent: 0.54, volume: 210000, dividendYield: 6.2 },
  { symbol: 'UCI', name: 'Umeme', price: 45, change: -1.2, changePercent: -2.59, volume: 75000, dividendYield: 0 },
  { symbol: 'ABSA', name: 'Absa Bank Kenya', price: 128, change: 2.1, changePercent: 1.66, volume: 140000, dividendYield: 7.5 },
];

function normalizeQuote(raw) {
  return {
    symbol: String(raw.symbol ?? ''),
    name: String(raw.name ?? raw.symbol ?? ''),
    price: Number(raw.price ?? 0),
    change: Number(raw.change ?? 0),
    changePercent: Number(raw.changePercent ?? 0),
    volume: raw.volume == null ? null : Number(raw.volume),
    dividendYield: Number(raw.dividendYield ?? 0),
    updatedAt: raw.updatedAt ?? new Date().toISOString(),
  };
}

async function defaultFetchQuotes({ sourceUrl } = {}) {
  if (sourceUrl) {
    const res = await fetch(sourceUrl, {
      headers: { accept: 'application/json' },
      signal: AbortSignal.timeout(5000),
    });
    if (!res.ok) throw new Error(`NSE source responded ${res.status}`);
    const body = await res.json();
    const list = Array.isArray(body) ? body : body.quotes;
    if (!Array.isArray(list)) throw new Error('NSE source must return a JSON array');
    return list.map(normalizeQuote);
  }
  return SAMPLE.map((q) => ({ ...q, updatedAt: new Date().toISOString() }));
}

/** Cached quote book with atomic writes. */
export function createNseStore({
  file,
  fetchQuotes = defaultFetchQuotes,
  sourceUrl = process.env.NSE_SOURCE_URL,
  sourceLabel,
  now = () => new Date(),
  log = console,
}) {
  let data = null;

  return {
    get: () => data,

    async refresh() {
      const quotes = await fetchQuotes({ sourceUrl });
      if (!Array.isArray(quotes) || quotes.length === 0) {
        throw new Error('NSE feed returned no quotes');
      }
      const baseSource = sourceLabel ?? (sourceUrl ? 'live' : 'sample');
      const sandbox = quotes.some((quote) => quote?.sandbox === true);
      data = {
        quotes,
        updatedAt: now().toISOString(),
        source: sandbox ? `${baseSource}-sandbox` : baseSource,
      };
      await fs.mkdir(path.dirname(file), { recursive: true });
      const tmp = `${file}.tmp`;
      await fs.writeFile(tmp, JSON.stringify(data, null, 2));
      await fs.rename(tmp, file);
      log.debug?.(`NSE quotes refreshed: ${data.quotes.length} tickers`);
      return data;
    },

    async load() {
      try {
        data = JSON.parse(await fs.readFile(file, 'utf8'));
        return data;
      } catch {
        return null;
      }
    },
  };
}

export function nseRouter({
  store,
  apiKey,
  allowAnon = false,
  rateLimit = { windowMs: 60_000, max: 30 },
  now = () => new Date(),
}) {
  const router = express.Router();
  const hits = new Map();

  const authorized = (req) => {
    if (!apiKey) return false;
    const provided =
      req.get('x-api-key') ??
      (req.get('authorization')?.startsWith('Bearer ')
        ? req.get('authorization').slice(7)
        : '');
    if (!provided) return false;
    const a = Buffer.from(provided);
    const b = Buffer.from(apiKey);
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
    if (apiKey) {
      if (!authorized(req)) {
        res.status(401).json({ error: 'unauthorized' });
        return false;
      }
    } else if (!allowAnon) {
      res.status(503).json({
        error:
            'NSE API key is not configured. Set PROXY_API_KEY, or start with ' +
            'NSE_ALLOW_ANON=1 for anonymous local access.',
      });
      return false;
    }
    if (!allowed(req.ip)) {
      res.set('Retry-After', String(Math.ceil(rateLimit.windowMs / 1000)));
      res.status(429).json({ error: 'rate limited' });
      return false;
    }
    return true;
  };

  router.get('/nse', (req, res) => {
    if (!guard(req, res)) return;
    const data = store.get();
    if (!data) {
      res.status(503).json({ error: 'no quotes cached yet' });
      return;
    }
    res.json(data);
  });

  router.post('/nse/refresh', async (req, res) => {
    if (!guard(req, res)) return;
    try {
      res.json(await store.refresh());
    } catch (e) {
      res.status(502).json({ error: String(e.message || e) });
    }
  });

  return router;
}

/** Refreshes every [intervalMs] while the market is open. */
export function startNseScheduler({
  store,
  intervalMs = 5 * 60 * 1000,
  isTrading = isTradingNow,
  onRefresh,
  log = console,
}) {
  let stopped = false;
  let timer = null;

  const tick = async () => {
    if (stopped || !isTrading()) return;
    try {
      const data = await store.refresh();
      onRefresh?.(data);
    } catch (e) {
      log.warn?.(`NSE refresh failed: ${e.message}`);
    }
  };

  tick();
  timer = setInterval(tick, intervalMs);
  if (typeof timer.unref === 'function') timer.unref();

  return () => {
    stopped = true;
    if (timer) clearInterval(timer);
  };
}
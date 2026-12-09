#!/usr/bin/env node
/**
 * Scheduled NSE quote fetcher for the Pesa Planner GitHub Actions workflow.
 *
 * Behaviour:
 *  - Runs only on weekdays 09:00-15:00 EAT (UTC+3). The cron is expressed in
 *    UTC; this guard is authoritative, so early/late or retried runs never
 *    overwrite a good file with an empty one.
 *  - Fetches quotes from NSE_SOURCE_URL when configured, otherwise writes the
 *    built-in placeholder quotes with "source": "sample" plus a warning. The
 *    sample is not real market data.
 *  - Writes nse.json atomically. The workflow commits that file to the `data`
 *    branch, which the app can poll as a static JSON URL.
 *  - Requires `npm install` in proxy/ (nse.js imports Express); the workflow
 *    installs it with `npm ci`.
 *
 * Use a source that permits automated access (check its robots.txt and terms).
 * The User-Agent identifies this job; it does not impersonate a browser.
 *
 * Usage:
 *   node proxy/nse_fetch.js [--output nse.json] [--source-url URL]
 *                          [--now ISO8601] [--force] [--require-live]
 *
 * Exit codes: 0 ok or outside market hours, 1 fetch/write failure,
 *             2 bad arguments or --require-live without a source.
 */
import fs from 'node:fs/promises';
import path from 'node:path';

import { loadEnv } from './env.js';
import { createMystocksFetcher } from './mystocks.js';
import { createNseStore, isTradingNow } from './nse.js';

loadEnv();

const USER_AGENT =
  'PesaPlannerNseData/1.0 (+https://github.com/; scheduled quote refresh)';

const DISCLAIMER =
  'Delayed, informational data. Not real-time and not investment advice.';

const HELP = `Usage: node proxy/nse_fetch.js [options]

  --output <path>     JSON file to write (default: nse.json)
  --source-url <url>  JSON feed of quotes; enables live data. When omitted the
                      bundled placeholders are written and marked "sample".
  --now <iso8601>     Override the current time (mainly for testing the guard)
  --force             Refresh even outside market hours
  --require-live      Fail instead of writing placeholders when no source is set
  --help              Show this message
`;

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i += 1) {
    const token = argv[i];
    if (!token.startsWith('--')) continue;
    const eq = token.indexOf('=');
    if (eq !== -1) {
      args[token.slice(2, eq)] = token.slice(eq + 1);
      continue;
    }
    const key = token.slice(2);
    const next = argv[i + 1];
    if (next !== undefined && !next.startsWith('--')) {
      args[key] = next;
      i += 1;
    } else {
      args[key] = true;
    }
  }
  return args;
}

/** Fetch a quote list with an identifying User-Agent and a hard timeout. */
async function fetchSourceQuotes({ sourceUrl }) {
  const res = await fetch(sourceUrl, {
    headers: { accept: 'application/json', 'user-agent': USER_AGENT },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) throw new Error(`NSE source responded ${res.status}`);
  const body = await res.json();
  const list = Array.isArray(body) ? body : body.quotes;
  if (!Array.isArray(list)) throw new Error('NSE source must return a JSON array');

  const usable = list.filter(
    (raw) =>
      raw &&
      typeof raw === 'object' &&
      String(raw.symbol ?? raw.ticker ?? '').trim() !== '' &&
      raw.price != null &&
      Number.isFinite(Number(raw.price)),
  );
  if (usable.length === 0) {
    throw new Error('NSE source returned no valid quotes');
  }

  return usable.map((raw) => ({
    symbol: String(raw.symbol ?? raw.ticker ?? ''),
    name: String(raw.name ?? raw.symbol ?? ''),
    price: Number(raw.price),
    change: Number(raw.change ?? 0),
    changePercent: Number(raw.changePercent ?? 0),
    volume: raw.volume == null ? null : Number(raw.volume),
    dividendYield: Number(raw.dividendYield ?? 0),
    updatedAt: raw.updatedAt ?? new Date().toISOString(),
  }));
}

async function writeJson(file, payload) {
  const target = path.resolve(file);
  await fs.mkdir(path.dirname(target), { recursive: true });
  const tmp = `${target}.tmp`;
  await fs.writeFile(tmp, `${JSON.stringify(payload, null, 2)}\n`, 'utf8');
  await fs.rename(tmp, target);
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    process.stdout.write(HELP);
    return;
  }

  const output = args.output ?? 'nse.json';
  const sourceUrl = args['source-url'] ?? process.env.NSE_SOURCE_URL ?? '';
  const mystocks = process.env.MYSTOCKS_API_KEY
    ? createMystocksFetcher()
    : null;
  const usingMystocks = Boolean(mystocks) && !args['source-url'];
  const force = Boolean(args.force);
  const requireLive = Boolean(args['require-live']);
  const now = args.now ? new Date(args.now) : new Date();
  if (Number.isNaN(now.getTime())) {
    console.error('[nse-fetch] --now is not a valid ISO-8601 date');
    process.exitCode = 2;
    return;
  }

  if (!force && !isTradingNow(now)) {
    console.log(
      `[nse-fetch] outside market hours (${now.toISOString()}); leaving ${output} untouched`,
    );
    return;
  }
  if (requireLive && !sourceUrl && !usingMystocks) {
    console.error(
      '[nse-fetch] --require-live but neither NSE_SOURCE_URL nor MYSTOCKS_API_KEY is set; refusing to write sample quotes',
    );
    process.exitCode = 2;
    return;
  }
  if (!sourceUrl && !usingMystocks) {
    console.warn(
      '[nse-fetch] No NSE_SOURCE_URL or MYSTOCKS_API_KEY: writing placeholder quotes (source=sample).\n' +
        '          Point it at a feed that allows automated access (robots.txt/terms) before relying on this.',
    );
  }

  const store = createNseStore({
    file: output,
    fetchQuotes: usingMystocks ? mystocks : sourceUrl ? fetchSourceQuotes : undefined,
    sourceUrl: sourceUrl || undefined,
    sourceLabel: usingMystocks ? 'mystocks' : undefined,
    now: () => now,
    log: console,
  });

  try {
    const data = await store.refresh();
    const stamped = {
      ...data,
      generatedAt: now.toISOString(),
      disclaimer: DISCLAIMER,
    };
    await writeJson(output, stamped);
    console.log(
      `[nse-fetch] ${stamped.quotes.length} quotes (${stamped.source}) -> ${path.resolve(output)}`,
    );
  } catch (error) {
    console.error(`[nse-fetch] refresh failed: ${error.message}`);
    process.exitCode = 1;
  }
}

main();
# pesalens proxy

Local Express proxy for the app: LLM categorization and spending summaries, plus cached NSE quotes.

## Run

```bash
npm install
```

PowerShell:
```powershell
$env:AI_PROVIDER="groq"
$env:AI_PROXY_SECRET="pick-a-long-random-secret"
$env:GROQ_API_KEY="your-key"
node server.js
```

macOS/Linux:
```bash
AI_PROVIDER=github AI_PROXY_SECRET=pick-a-long-random-secret GITHUB_TOKEN=your-token node server.js
```

## Environment variables

| Variable | Purpose |
|---|---|
| `AI_PROVIDER` | `anthropic`, `github`, `groq` or `openai` (default `anthropic`) |
| `AI_PROXY_SECRET` | Shared secret the app sends as `x-ai-key`; `/categorize` and `/insights` require it (503 when unset, 401 on missing/wrong secret) |
| `AI_MODEL` | Model override (Groq default: `openai/gpt-oss-120b`) |
| `AI_BASE_URL` / `GROQ_BASE_URL` | OpenAI-compatible base URL (e.g. Groq) |
| `ANTHROPIC_API_KEY`, `GITHUB_TOKEN`, `GROQ_API_KEY`, `OPENAI_API_KEY` | Provider credentials (env only) |
| `AI_RATE_LIMIT_MAX` | AI requests/minute per IP (default 20); `429` with `Retry-After` |
| `PROXY_API_KEY` | API key for NSE routes (`x-api-key`); unset means fail closed (503) |
| `NSE_SOURCE_URL` | Quote JSON feed used by `/api/nse/refresh` and `nse_fetch.js` when no MyStocks key is set |
| `MYSTOCKS_API_KEY` | MyStocks Africa partner key. When set, `/api/nse/refresh` and `nse_fetch.js` use MyStocks instead of `NSE_SOURCE_URL`. Sandbox keys (`sk_sandbox_`) automatically use the sandbox base; other keys use production. |
| `MYSTOCKS_BASE_URL` | Optional MyStocks base URL override (default: sandbox base for `sk_sandbox_`, production otherwise) |
| `MYSTOCKS_SYMBOLS` | Comma-separated MyStocks symbols (default `SCOM.KE,EQTY.KE,KCB.KE,COOP.KE,EABL.KE,CARB.KE`) |

For categorization the app sends **payee names only** — never amounts, phone numbers or full messages. The proxy batches to an ~8K-token budget, sanitizes model output, retries 429 with backoff (honouring `Retry-After`) and returns clear JSON errors.

## Endpoints

- `POST /categorize` and `POST /api/categorize` — payee → category batch. Requires `x-ai-key`; rate limited. Same request/response contract as before.
- `POST /insights` and `POST /api/insights` — written summary for a month or period. Requires `x-ai-key`; rate limited. Takes `{ totals, transactions, insights, ... }` and returns `{ summary, wording: { insightId: text } }`. Unlike categorization, this sends **dates, amounts, fees and payee names** to the AI provider. Only listed fields are forwarded, at most 80 transactions.
- `GET /api/nse` — cached quote book (`{ quotes, updatedAt, source }`), or `503` if nothing is cached or `PROXY_API_KEY` is unset. `source` is `sample`, `live`, `mystocks` or `mystocks-sandbox`.
- `POST /api/nse/refresh` — pulls from MyStocks when `MYSTOCKS_API_KEY` is set, otherwise `NSE_SOURCE_URL`, otherwise placeholders; rewrites the cache.

NSE routes require the API key and are rate limited to 30 requests/minute per IP. The in-process scheduler refreshes every 5 minutes while the market is open, weekdays 09:00–15:00 EAT, and never outside those hours. `GET /api/nse` fails closed when `PROXY_API_KEY` is not configured.

MyStocks data is delayed. A sandbox key returns MyStocks-flagged sandbox data; the store labels it `mystocks-sandbox` and the app shows a **Sandbox data** pill rather than presenting it as live. A production key is required for live/delayed quotes.

## Scheduled fetch

`node nse_fetch.js` reuses the NSE store, writes atomic `nse.json` (`quotes`, `updatedAt`, `source`, `generatedAt`, disclaimer) and exits without writing outside market hours. It prefers MyStocks when `MYSTOCKS_API_KEY` is set; `--source-url` overrides that. Use `--now`, `--force`, `--require-live`, `--output` for manual runs. GitHub Actions (`../.github/workflows/nse-data.yml`) runs it during market hours and publishes the file to a data branch or Pages; set `MYSTOCKS_API_KEY` as a repository secret for MyStocks (a sandbox key produces `mystocks-sandbox` data, a production key produces `mystocks` data).

## MyStocks adapter

`proxy/mystocks.js` calls `GET /market/quotes?symbols=...` (batch up to 50) with `x-api-key` (Bearer fallback) against the sandbox base for `sk_sandbox_` keys or production otherwise. It accepts `{data: [...]}` or `{quotes: [...]}`, maps `changePct`/`change_pct` (fractions) to `changePercent` (percent), uses `lastPriceUpdate`/`asOf` for `updatedAt`, and copies the `sandbox` flag. The NSE store labels a feed containing sandbox quotes as `mystocks-sandbox`; the app shows "Sandbox data" rather than live. Defaults are the six NSE symbols above. `mystocks.test.js` covers normalization, `not_found`, 401/429/malformed responses and sandbox labeling.

## Tests

```bash
npm test
```

Covers provider paths (Anthropic, GitHub Models, Groq, OpenAI-compatible), 429 backoff/exhaustion, batch splitting, auth failures, rate limiting, error propagation, the MyStocks adapter (normalization, `not_found`, 401/429/malformed, sandbox labeling), NSE trading hours, cache persistence, feed-failure propagation and the scheduler.
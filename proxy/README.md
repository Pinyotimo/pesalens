# pesalens proxy

Local Express proxy for the app: LLM categorization and cached NSE quotes.

## Run

```bash
npm install
PROXY_API_KEY=your-key NSE_SOURCE_URL=https://example.test/quotes.json node server.js
```

- `PROXY_API_KEY` — required for `GET /api/nse` and `POST /api/nse/refresh`. The app sends it as `x-api-key`.
- `NSE_SOURCE_URL` — optional JSON array of quotes, e.g.
  `[{"symbol":"SCOM","name":"Safaricom","price":100,"change":1.5,"changePercent":1.52,"volume":1250000,"dividendYield":4.2}]`.
  When unset, the proxy serves built-in placeholder quotes and marks them `source: "sample"`.
- Cache: `nse-cache.json` next to `server.js` (atomic writes).

`POST /categorize` is unchanged and still uses `ANTHROPIC_API_KEY`.

## NSE endpoint

- `GET /api/nse` — the cached quote book (`{ quotes, updatedAt, source }`), or `503` if nothing is cached.
- `POST /api/nse/refresh` — pulls from `NSE_SOURCE_URL` (or the placeholders) and rewrites the cache.

Both require the API key and are rate limited to 30 requests/minute per IP (`429` with `Retry-After`).
The scheduler refreshes every 5 minutes while the market is open, weekdays 09:00–15:00 EAT
(NSE closes at 15:00). It never refreshes outside those hours.

`GET /api/nse` returns `503` if `PROXY_API_KEY` is not configured, so the route fails closed.

## Tests

```bash
npm test
```

Covers the trading-hours boundaries, cache persistence, auth (missing/wrong key), the rate limit,
feed-failure propagation, and the scheduler ticking only while trading.

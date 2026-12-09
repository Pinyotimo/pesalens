const LIVE_BASE_URL = 'https://mystocks.africa/api/v1/partner';
const SANDBOX_BASE_URL = 'https://mystocks.africa/api/sandbox/v1/partner';
const DEFAULT_SYMBOLS = 'SCOM.KE,EQTY.KE,KCB.KE,COOP.KE,EABL.KE,CARB.KE';
const USER_AGENT = 'PesaPlannerNseData/1.0 (+https://github.com/; market data)';

/**
 * MyStocks Africa Market Data adapter.
 *
 * GET /market/quotes?symbols=... (up to 50) returns delayed quotes with
 * change_pct as a fraction. This normalizes them to the proxy's feed contract
 * (bare symbols, changePercent in percent, updatedAt, dividendYield default 0).
 */
export function createMystocksFetcher({
  apiKey = process.env.MYSTOCKS_API_KEY,
  baseUrl,
  symbols = (process.env.MYSTOCKS_SYMBOLS ?? DEFAULT_SYMBOLS).split(','),
  fetchImpl = fetch,
  timeoutMs = 10_000,
  log = console,
} = {}) {
  if (!apiKey) throw new Error('MYSTOCKS_API_KEY is required');
  const resolvedBase =
    baseUrl ??
    process.env.MYSTOCKS_BASE_URL ??
    (apiKey.startsWith('sk_sandbox_') ? SANDBOX_BASE_URL : LIVE_BASE_URL);
  const qualified = symbols.map((symbol) => symbol.trim()).filter(Boolean);
  if (qualified.length === 0) {
    throw new Error('At least one MyStocks symbol is required');
  }

  return async ({ sourceUrl: _ignored } = {}) => {
    const url = `${resolvedBase.replace(/\/+$/, '')}/market/quotes?symbols=${encodeURIComponent(
      qualified.join(','),
    )}`;
    const send = (headers) =>
      fetchImpl(url, {
        headers: {
          accept: 'application/json',
          'user-agent': USER_AGENT,
          ...headers,
        },
        signal: AbortSignal.timeout(timeoutMs),
      });

    let response = await send({ 'x-api-key': apiKey });
    if (response.status === 401) {
      // Some doc examples show Bearer instead of x-api-key; retry once.
      response = await send({ authorization: `Bearer ${apiKey}` });
    }
    if (response.status === 401 || response.status === 403) {
      throw new Error('MyStocks rejected the API key (401/403)');
    }
    if (response.status === 429) {
      const retry = response.headers.get('retry-after');
      throw new Error(
        `MyStocks rate limit reached (429)${retry ? `, retry after ${retry}s` : ''}`,
      );
    }
    if (!response.ok) throw new Error(`MyStocks responded ${response.status}`);

    const body = await response.json();
    const list = Array.isArray(body)
      ? body
      : Array.isArray(body.quotes)
        ? body.quotes
        : Array.isArray(body.data)
          ? body.data
          : null;
    if (!list) throw new Error('MyStocks response missing a quotes array');

    const seen = new Set();
    const quotes = [];
    for (const raw of list) {
      if (!raw || typeof raw !== 'object') continue;
      const fullSymbol = String(raw.symbol ?? '');
      const symbol = fullSymbol.endsWith('.KE')
        ? fullSymbol.slice(0, -3)
        : fullSymbol;
      if (!symbol || seen.has(symbol)) continue;
      const price = Number(raw.price);
      if (!Number.isFinite(price)) continue;
      seen.add(symbol);

      const rawFraction =
        raw.changePct != null
          ? raw.changePct
          : raw.change_pct != null
            ? raw.change_pct
            : null;
      const changePercent =
        rawFraction != null ? Number(rawFraction) * 100 : Number(raw.changePercent ?? 0);

      quotes.push({
        symbol,
        name: String(raw.name ?? symbol),
        price,
        change: Number(raw.change ?? 0),
        changePercent,
        volume: raw.volume == null ? null : Number(raw.volume),
        dividendYield: 0,
        sandbox: raw.sandbox === true,
        updatedAt:
          raw.lastPriceUpdate ?? raw.asOf ?? raw.updatedAt ?? new Date().toISOString(),
      });
    }

    if (quotes.length === 0) {
      throw new Error('MyStocks returned no usable quotes');
    }
    log.debug?.(`MyStocks quotes: ${quotes.length}/${qualified.length}`);
    return quotes;
  };
}
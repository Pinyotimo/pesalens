const BASE_URL = 'https://mansaapi.com/api/v1/markets/exchanges/NSE/stocks';

/**
 * Mansa API adapter for NSE (Kenya) quotes, ~30 minute data freshness.
 * Free tier is 100 requests/day, so callers should poll sparingly.
 * Auth: `Authorization: Bearer <MANSA_API_KEY>`.
 */
export function createMansaFetcher({
  apiKey = process.env.MANSA_API_KEY,
  fetchImpl = fetch,
  timeoutMs = 10_000,
} = {}) {
  if (!apiKey) throw new Error('MANSA_API_KEY is required');
  return async () => {
    const res = await fetchImpl(`${BASE_URL}?limit=200`, {
      headers: { accept: 'application/json', authorization: `Bearer ${apiKey}` },
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (!res.ok) throw new Error(`Mansa API responded ${res.status}`);
    const body = await res.json();
    if (!body.success || !Array.isArray(body.data)) {
      throw new Error('Mansa API returned an unexpected response');
    }
    return body.data
      .filter((r) => r?.ticker && Number.isFinite(Number(r.price)))
      .map((r) => ({
        symbol: String(r.ticker),
        name: String(r.name ?? r.ticker),
        price: Number(r.price),
        change: Number(r.change ?? 0),
        changePercent: Number(r.change_pct ?? 0),
        volume: r.volume == null ? null : Number(r.volume),
        dividendYield: 0,
        updatedAt: r.as_of ?? new Date().toISOString(),
      }));
  };
}

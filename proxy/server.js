import express from "express";
import { fileURLToPath } from "node:url";
import { loadEnv } from "./env.js";
import { createMansaFetcher } from "./mansa.js";
import { createMystocksFetcher } from "./mystocks.js";
import { createNseStore, nseRouter, startNseScheduler } from "./nse.js";
import { createAiRouter } from "./ai_providers.js";

loadEnv();

const app = express();
app.use(express.json({ limit: "100kb" }));

// Mansa takes priority when configured; MyStocks is the fallback provider.
const provider = process.env.MANSA_API_KEY
  ? { name: "mansa", fetch: createMansaFetcher() }
  : process.env.MYSTOCKS_API_KEY
    ? { name: "mystocks", fetch: createMystocksFetcher({ apiKey: process.env.MYSTOCKS_API_KEY }) }
    : null;

const nseStore = createNseStore({
  file: fileURLToPath(new URL("./nse-cache.json", import.meta.url)),
  fetchQuotes: provider?.fetch,
  sourceLabel: provider?.name,
});
await nseStore.load();
// A cache from another source (e.g. sample data) must not be served once a provider exists,
// and the scheduler only runs in market hours, so refresh once at startup.
if (provider && nseStore.get()?.source !== provider.name) {
  try {
    await nseStore.refresh();
  } catch (e) {
    console.warn(`NSE startup refresh failed: ${e.message}`);
  }
}

const aiRateLimitMax = Number.parseInt(process.env.AI_RATE_LIMIT_MAX ?? "", 10);
app.use(
  createAiRouter({
    secret: process.env.AI_PROXY_SECRET,
    provider: process.env.AI_PROVIDER ?? "anthropic",
    rateLimit: {
      windowMs: 60_000,
      max:
        Number.isFinite(aiRateLimitMax) && aiRateLimitMax > 0
          ? aiRateLimitMax
          : 20,
    },
  }),
);

if (!process.env.AI_PROXY_SECRET) {
  console.warn("AI_PROXY_SECRET is not set: POST /categorize and /insights will return 503");
}
console.log(`AI proxy ready on :3000 (provider: ${process.env.AI_PROVIDER ?? "anthropic"})`);

app.use("/api", nseRouter({
  store: nseStore,
  apiKey: process.env.PROXY_API_KEY,
  allowAnon: process.env.NSE_ALLOW_ANON === '1',
}));
startNseScheduler({
  store: nseStore,
  intervalMs: 15 * 60 * 1000, // Mansa free tier: 100 requests/day, data ~30 min fresh
  onRefresh: (d) => console.log(`NSE: ${d.quotes.length} tickers (${d.source})`),
});

app.listen(3000, "0.0.0.0", () => console.log("proxy on :3000"));
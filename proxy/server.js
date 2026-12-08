import express from "express";
import Anthropic from "@anthropic-ai/sdk";
import { fileURLToPath } from "node:url";
import { createNseStore, nseRouter, startNseScheduler } from "./nse.js";

const app = express();
app.use(express.json({ limit: "100kb" }));
const nseStore = createNseStore({
  file: fileURLToPath(new URL("./nse-cache.json", import.meta.url)),
});
await nseStore.load();

let anthropic;
function getClient() {
  anthropic ??= new Anthropic(); // reads ANTHROPIC_API_KEY from env
  return anthropic;
}

app.post("/categorize", async (req, res) => {
  try {
    const { payees, categories } = req.body;
    if (!Array.isArray(payees) || !Array.isArray(categories) || payees.length > 60) {
      return res.status(400).json({ error: "bad request" });
    }
    const msg = await getClient().messages.create({
      model: "claude-haiku-5-5",
      max_tokens: 2000,
      system:
        "You categorize Kenyan M-Pesa payee names. Reply with ONLY a JSON object " +
        "mapping each payee string exactly as given to one category from the allowed list. " +
        "Use 'Other' if unsure. Individual people's names -> 'Personal Transfers'. No prose, no code fences.",
      messages: [
        {
          role: "user",
          content: `Allowed categories: ${JSON.stringify(categories)}\nPayees: ${JSON.stringify(payees)}`,
        },
      ],
    });
    const text = msg.content.filter((b) => b.type === "text").map((b) => b.text).join("");
    res.json(JSON.parse(text.replace(/```json|```/g, "").trim()));
  } catch (e) {
    console.error(e);
    res.status(500).json({ error: String(e.message || e) });
  }
});

app.use("/api", nseRouter({ store: nseStore, apiKey: process.env.PROXY_API_KEY }));
startNseScheduler({
  store: nseStore,
  onRefresh: (d) => console.log(`NSE: ${d.quotes.length} tickers (${d.source})`),
});

app.listen(3000, "0.0.0.0", () => console.log("proxy on :3000"));
import express from "express";
import Anthropic from "@anthropic-ai/sdk";

const app = express();
app.use(express.json({ limit: "100kb" }));
const client = new Anthropic(); // reads ANTHROPIC_API_KEY from env

app.post("/categorize", async (req, res) => {
  try {
    const { payees, categories } = req.body;
    if (!Array.isArray(payees) || !Array.isArray(categories) || payees.length > 60) {
      return res.status(400).json({ error: "bad request" });
    }
    const msg = await client.messages.create({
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

app.listen(3000, "0.0.0.0", () => console.log("proxy on :3000"));
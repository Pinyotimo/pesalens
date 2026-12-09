# Pesa Planner

Offline-first M-Pesa and bank expense tracker for Android, built with Flutter and Drift/SQLite. Import M-Pesa and bank SMS, categorize transactions, track budgets, fees, assets and NSE holdings, tag transactions, import CSV statements, and back up or restore the whole database. Optional AI categorization and NSE quotes go through a small Node proxy you run yourself.

> **Status: early development.** The full test suite passes and `flutter analyze` reports no issues. Device verification is partial — see [Known limitations](#known-limitations). Not affiliated with or endorsed by Safaricom. "M-Pesa" is a trademark of its owner.

## Features

### Getting data in
- **M-Pesa SMS import** (received, sent, paybill, till, withdraw, deposit, airtime and Fuliza), with duplicate protection on the M-Pesa transaction code.
- **Bank SMS** for EQUITYBANK, KCB, COOPBANK and NCBA, stored with a `source` so bank and M-Pesa activity can be told apart. Transfers between them are neither income nor spending.
- **Unparsed messages** are stored, not dropped, so parser gaps stay visible; the permissions screen lists them and supports manual inbox re-import.
- **Statement import (CSV)**: pick a statement CSV with receipt no., completion time, details, status, paid in, withdrawn and balance. Non-completed rows are skipped, rows are deduplicated on receipt number, the existing categoriser is reused, unparseable rows go to the unparsed table, and the result shows scanned/added/duplicates/not completed/not recognised counts. **CSV only — PDF statements are not supported yet.**
- **More hub** (the fifth tab) with nine grouped entries: Reports, AI Insights, NSE Market Watch, Manage Categories, Manage Tags, M-Pesa Messages & Permissions, Notifications, Profile and Share with Friends.

### Organising
- Custom categories (rename/delete), saved payee rules, bulk re-categorise, and a transaction details screen that can edit amount, category, payee, description and tags.
- **Tags**: attach/detach in details, compact chips on transaction tiles, filter Activity by a tag (clearable), and bulk-tag selected transactions in selection mode.

### Understanding
- Three-layer categorization: your corrections/learned rules → built-in keyword rules → optional AI fallback for unknown payees.
- Reports for six periods (daily to annual) with charts, top payees, previous-period comparison and a Fees & Fuliza entry.
- Budgets with progress, thresholds and days left; a fees and Fuliza tracker.
- Assets, liabilities and net worth; NSE holdings are valued at cached/latest quotes and included in net worth.
- Notification settings for budget 80%/100% alerts, a weekly spending summary and NSE price/dividend alerts, persisted locally.

### AI and market data (optional, via your own proxy)
- The proxy supports **Anthropic, GitHub Models, Groq and any OpenAI-compatible endpoint** behind one request/response contract. It sends payee names only, batches to an ~8K-token budget, retries HTTP 429 with backoff, and requires a shared secret plus rate limiting.
- **NSE Market Watch** polls a configurable JSON URL, caches quotes in the existing market tables, shows last-updated time, open/closed and offline/stale states, and labels the data "delayed, informational". With MyStocks configured, the proxy fetches live/sandbox quotes and the app labels them **live**, **sandbox** or **sample** accordingly. A GitHub Actions workflow fetches quotes during market hours (weekdays 09:00–15:00 EAT) and publishes `nse.json` to a data branch or Pages.

### Backup
- Export transactions to CSV and a SQLite snapshot through the native share sheet.
- Restore from a chosen DB file with a confirmation step and a schema-version check (incompatible files are rejected); the app prompts a restart because the process must reload the database.

## Reporting rules

- **Income:** received transactions only.
- **Spending:** sent, paybill, till, airtime and withdrawals.
- **Excluded from both:** cash deposits and Fuliza principal.
- **Transfers** (M-Pesa ↔ bank, or bank ↔ M-Pesa) are neither income nor spending, so they don't double-count; their fees still count.
- **NSE holdings:** cached quotes plus share holdings; market value is added to net worth on the Assets screen.
- **Fees:** transaction costs and Fuliza interest, tracked separately.

## Tech stack

| Layer | Choice |
|---|---|
| App | Flutter (Android-first) |
| Database | Drift + SQLite (schema v6, additive migrations) |
| Charts | fl_chart |
| SMS | flutter_sms_inbox, permission_handler |
| Files | file_picker, share_plus, path_provider |
| Preferences | shared_preferences |
| HTTP | http |
| AI proxy | Node.js + Express; Anthropic, GitHub Models, Groq, OpenAI-compatible |

## Project structure

```
lib/
├─ main.dart
├─ core/                 theme, profile, market status, models (NseQuote), shared widgets
├─ data/database.dart    tables + schema v6 migrations (tags, NSE, sources, transfers)
├─ features/
│  ├─ ai/ai_insights_screen.dart
│  ├─ assets/assets_screen.dart
│  ├─ budget/budget_screen.dart + budget_math.dart
│  ├─ categorize/categorizer.dart + llm_categorizer.dart
│  ├─ fees/fees_screen.dart
│  ├─ home/home_screen.dart
│  ├─ import/sms_importer.dart + statement_import.dart
│  ├─ more/more_screen.dart, nse_market_screen.dart, tags_screen.dart, sms_permissions_screen.dart
│  ├─ notifications/notifications_settings_screen.dart
│  ├─ reports/reports_screen.dart + report_service.dart
│  ├─ rules/rules_screen.dart
│  ├─ settings/settings_screen.dart + export_backup.dart
│  ├─ transactions/transactions_screen.dart, transaction_details_screen.dart, tx_tile.dart,
│  │  tag_store.dart, tag_picker.dart
│  └─ shell/app_shell.dart
proxy/
├─ server.js             Express API: /categorize, /api/nse, /api/nse/refresh
├─ ai_providers.js       Anthropic / GitHub Models / Groq / OpenAI-compatible providers
├─ nse.js                NSE store, cache, trading hours, scheduler
├─ nse_fetch.js          scheduled fetcher that writes nse.json
├─ ai.test.js, nse.test.js
test/                    unit, migration, widget and fixture tests
.github/workflows/nse-data.yml
```

## Getting started

### Prerequisites
- Flutter SDK (stable) and Android SDK; a physical phone with USB or wireless debugging (an emulator has no M-Pesa messages).
- Node.js 18+ (only for the optional AI/NSE proxy).

### Run the app
```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # generated *.g.dart is git-ignored
flutter run -d <device-id>
```

### Run the tests
```bash
flutter test          # full suite
cd proxy && npm test  # proxy tests (mocked providers/feed)
```

### Run the proxy
```bash
cd proxy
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

Proxy environment variables:

| Variable | Purpose |
|---|---|
| `AI_PROVIDER` | `anthropic`, `github`, `groq` or `openai` (default `anthropic`) |
| `AI_PROXY_SECRET` | Shared secret the app sends as `x-ai-key`; required (fails closed with 503 if unset) |
| `AI_MODEL` | Model override for the provider |
| `AI_BASE_URL` / `GROQ_BASE_URL` | OpenAI-compatible base URL (e.g. Groq) |
| `ANTHROPIC_API_KEY`, `GITHUB_TOKEN`, `GROQ_API_KEY`, `OPENAI_API_KEY` | Provider credentials (env only, never committed) |
| `AI_RATE_LIMIT_MAX` | AI requests per minute per IP (default 20) |
| `PROXY_API_KEY` | API key for the NSE routes (app sends it as `x-api-key`) |
| `NSE_SOURCE_URL` | JSON feed of quotes used by `/api/nse/refresh` and the scheduled fetcher when no MyStocks key is set |
| `MYSTOCKS_API_KEY` | MyStocks partner key; when set, the proxy/fetcher use MyStocks (sandbox keys use the sandbox base automatically) |
| `MYSTOCKS_BASE_URL` / `MYSTOCKS_SYMBOLS` | Optional MyStocks base URL/symbol overrides |
| `NSE_ALLOW_ANON` | Set to `1` to allow anonymous `/api/nse` reads when `PROXY_API_KEY` is unset (local development only; still rate limited). A configured key always wins. |

Then set in the app's **AI Insights** screen: the endpoint (e.g. `http://192.168.1.10:3000/categorize`; `http://10.0.2.2:3000` from an emulator) and the same shared secret. Only payee names are sent to the proxy — never amounts, phone numbers or full messages. Without a running proxy or provider key, the app shows a clear 401/429/503 hint instead of failing silently.

### NSE data workflow (optional)
`.github/workflows/nse-data.yml` runs on a schedule during market hours (weekdays 09:00–15:00 EAT) plus manual dispatch. `proxy/nse_fetch.js` prefers MyStocks when `MYSTOCKS_API_KEY` is set, otherwise `NSE_SOURCE_URL`, writes `nse.json` (with `source`, `updatedAt`, `generatedAt` and a "delayed, informational" disclaimer) and commits it to a `data` branch or publishes it to Pages. Set `MYSTOCKS_API_KEY` (and/or `NSE_SOURCE_URL`) as repository secrets/variables; the workflow respects robots/terms and writes clearly labelled **sandbox**, **sample** or live/delayed quotes depending on the source. A sandbox key produces `mystocks-sandbox` data; a production key is required for live quotes.

In the app, NSE Market Watch has a configurable feed URL and optional API key (default `http://10.0.2.2:3000/api/nse` when using the local proxy; on a physical phone use the PC LAN IP, e.g. `http://192.168.1.10:3000/api/nse`). The app's key is the **proxy** key (`PROXY_API_KEY`), not the MyStocks key. Point it at the proxy for cached MyStocks quotes, or at the published JSON (raw/data branch or Pages) for a static feed. The app shows a **Sandbox data** pill when the proxy source is `mystocks-sandbox`.

## Android permissions and restrictions

`android/app/src/main/AndroidManifest.xml` declares `READ_SMS` and `INTERNET`.

- **Android 14+ (including the SM-A155F):** for sideloaded apps, `READ_SMS` may be blocked by "restricted settings"; enable it in App settings → Allowed apps → Pesa Planner, then re-request permission. The app's M-Pesa Messages screen shows the current state and a link to app settings.
- `READ_SMS` only works for the **default SMS handler**; otherwise live inbox import will not see messages. Statement import does not need it.
- **Google Play restricts `READ_SMS`** and personal finance apps usually do not qualify for an exception, so a Play Store release is unlikely without another import method. Sideloading works.

## Known limitations

- **PDF statements are not supported** — statement import is CSV only.
- **iOS cannot read SMS**; Google Play restricts `READ_SMS`, so Android is the real target.
- **Live inbox import was not verified on a physical device in this pass.** It requires the default SMS handler and (on Android 14+) unrestricted `READ_SMS`; parsing and import logic are covered by tests instead. Do not assume live SMS works until verified on a device.
- **Restore requires an app restart** (the process must reload the database); backups are manual — there is no scheduled backup yet.
- **MyStocks is wired, but the supplied key is sandbox.** A sandbox key returns MyStocks-flagged data; the proxy labels it `mystocks-sandbox` and the app shows **Sandbox data**, not live. A production key (`pk_live_`) is needed for live/delayed quotes; without a key the workflow uses samples, which are labelled. Data is delayed and informational only. The proxy's `/api/nse` fails closed (503) when `PROXY_API_KEY` is unset, so configure the app's proxy key or point it at a published JSON URL.
- **AI needs a running proxy and a provider key**; otherwise the app surfaces 401/429/503 guidance.
- **Tag chips are not shown on Home's recent tiles** (Activity and transaction details show them) — a known gap.
- Parser patterns are based on known message formats and may miss variants; there is no PDF/CSV statement backfill beyond the new CSV importer, no scheduled notifications, no report export, and no automatic backups.

## Remaining gaps / roadmap

- [ ] Verify on a physical SM-A155F: restricted settings, live inbox import, unparsed view, CSV statement picker, export/restore and AI Insights against a running proxy.
- [ ] PDF statement parsing (only if a pure-Dart extractor handles the file; otherwise keep CSV-only).
- [ ] Scheduled notifications and automatic/periodic backups.
- [ ] Report export (PDF/CSV).
- [ ] Use a production MyStocks key (or another licensed feed) for live data; keep the sandbox/sample provenance labels and remove the sample fallback before publishing.
- [ ] Show tag chips on Home's recent tiles.
- [ ] Remove the unused `@anthropic-ai/sdk` dependency from the proxy once the provider module is confirmed independent (or keep it if a future provider needs it).
- [ ] Tune parsers against real messages and add more bank formats.

## Privacy

Transactions stay on your device. Do not commit real SMS, statements or screenshots of them; redact names and phone numbers in tests and fixtures.

## License

Choose a license (e.g. MIT) and add a `LICENSE` file.
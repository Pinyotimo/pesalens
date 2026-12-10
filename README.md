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

## Building a release

Android builds use Gradle. A release build signs with the release keystore when `android/key.properties` exists; otherwise it falls back to the debug key so local builds still work. Never distribute a debug-signed build.

### Create a release keystore (once)

```bash
cd android
keytool -genkeypair -v -keystore my-release-key.keystore -alias my-release-key \
  -keyalg RSA -keysize 2048 -validity 10000
```

Back up the keystore and both passwords somewhere safe. If they are lost, the application ID cannot be updated with a new signed build.

### Configure signing

```bash
cp android/key.properties.example android/key.properties
```

Edit `android/key.properties` and set `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. `storeFile` is relative to `android/` (absolute paths also work). `key.properties` is git-ignored, as are `*.keystore` and `*.jks`; only `key.properties.example` (placeholders) is committed.

Without `key.properties`, a release build falls back to the debug key so `flutter build` still works. Supply the file (or have CI write it from secrets) before any build you intend to distribute, and check the signing config in the build output.

### Build

```bash
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk

flutter build appbundle --release
# build/app/outputs/bundle/release/app-release.aab
```

Or directly with Gradle:

```bash
cd android
./gradlew clean assembleRelease bundleRelease
```

The application ID is still the placeholder `com.example.mpesa_planner`. Set the real ID in `android/app/build.gradle.kts` before publishing; changing it produces a different app that cannot update an existing install.

This project is MIT licensed; see `LICENSE`.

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
- Parser patterns are based on known message formats and may miss variants; there is no PDF/CSV statement backfill beyond the new CSV importer, no scheduled notifications and no automatic backups.

## Roadmap

### Done
- [x] M-Pesa and bank SMS parsing, duplicate protection, unparsed-message storage
- [x] CSV statement import with preview screen and undo
- [x] Categories, payee rules, bulk re-categorise, tags (details, Activity filter, bulk tag)
- [x] Budgets, fees and Fuliza tracker, assets and net worth, NSE holdings valuation
- [x] Reports with charts; filtered CSV and PDF export; full JSON backup with overwrite/merge restore
- [x] AI insights (local-first, optional proxy wording/categorisation, dismiss and thumbs up/down)
- [x] Proxy with Anthropic, GitHub Models, Groq and OpenAI-compatible providers
- [x] Theming (light/dark/system, colour themes, dynamic colour), motion, reduce-motion support
- [x] Navigation shell, deep-linkable routes, quick add, search
- [x] App lock (biometric + hashed PIN, secure storage, hidden in app switcher)
- [x] Onboarding flow and "Why Pesa Planner" section
- [x] Chart set: donut, income/expense bars, spend trend, merchants, net worth, holdings

### Undone
- [ ] 1. Verify on a physical SM-A155F: restricted settings, live inbox import, unparsed view, CSV picker, export/restore, AI Insights against a running proxy
- [ ] 2. Tag chips on Home's recent tiles
- [ ] 3. Scheduled notifications (budget alerts, weekly summary, NSE alerts) and automatic backups
- [ ] 4. PDF statement import (only if a pure-Dart extractor copes; otherwise stay CSV-only)
- [ ] 5. Production MyStocks key for live data; remove the sample fallback before publishing
- [ ] 6. Remove the unused `@anthropic-ai/sdk` dependency from the proxy
- [ ] 7. Tune parsers on real (redacted) messages; add more bank formats
- [ ] 8. Swahili copy option
- [ ] 9. Release setup: real application ID, release signing config, LICENSE file

<details>
<summary>Prompts for each undone item</summary>

Common preamble for every prompt: *"Read the existing code first and extend it; do not rewrite working features. Add tests for any logic, run `flutter analyze` and `flutter test`, and tell me what you could not verify. Ask before adding a dependency larger than a few hundred KB."*

1. **Device verification** (manual, you run it): "Give me a step-by-step checklist to verify Pesa Planner on a physical Android 14 phone: enable restricted settings, grant READ_SMS, set the default SMS app, run inbox import, check the unparsed list, import a CSV statement, export then restore a backup, and run AI Insights against the local proxy. For each step state the expected result and what to report back if it fails. Then fix any bugs I report."
2. **Home tag chips**: "Show tag chips on the recent transaction tiles on the Home screen, reusing the TagChip and tag_store logic that Activity already uses. Load tags for the visible transactions in one query, not one per tile. Add a widget test with tagged and untagged transactions."
3. **Scheduled notifications and backups**: "Make the notification settings functional: schedule local notifications for budget 80%/100% alerts, a weekly spending summary and NSE price/dividend alerts, honouring the saved preferences and Android 13+ notification permission. Add optional automatic periodic backups (daily/weekly) to a user-chosen location, keeping the last N. Propose the package (e.g. flutter_local_notifications, workmanager) and its size before adding it. Test the scheduling logic with a fake clock."
4. **PDF statement import**: "Evaluate whether a pure-Dart PDF text extractor can parse an M-Pesa statement PDF into the same rows the CSV importer uses. If it works on the redacted fixture, add it behind the existing preview screen, with duplicate skipping and undo; otherwise keep CSV-only and show a clear message when a PDF is picked. Never commit real statements."
5. **Live NSE data**: "Switch the proxy and GitHub workflow to use a production MyStocks key when `MYSTOCKS_API_KEY` starts with `pk_live_`. Remove the sample fallback so missing data shows an empty or offline state, while keeping the live/sandbox provenance labels in the app. Update proxy tests and the README."
6. **Proxy dependency**: "Confirm nothing in `proxy/` imports `@anthropic-ai/sdk`. If so, remove it from package.json and the lockfile, and run `npm test`."
7. **Parsers**: "Add parser fixtures for message variants I paste (redacted: no names or phone numbers), fix any parser misses, and add formats for further banks I name. Keep unknown messages stored as unparsed."
8. **Swahili**: "Add a Swahili copy option: set up localisation with an English/Swahili ARB setup, add a language selector in Settings that persists and applies without a restart, and translate onboarding, Home, navigation and the Settings screens first. Keep KES formatting and EAT times. Add a widget test that switches language."
9. **Release setup**: "Set a real application ID and namespace in `android/app/build.gradle.kts` (I will tell you the ID), add a release signing config that reads from `key.properties` (git-ignored), add an MIT `LICENSE` file, and document building a release APK in the README."

</details>

## Privacy

Transactions stay on your device. Do not commit real SMS, statements or screenshots of them; redact names and phone numbers in tests and fixtures.

## License

This project is MIT licensed. See `LICENSE`.
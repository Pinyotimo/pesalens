# Pesa Planner

Offline-first M-Pesa and bank expense tracker for Android, built with Flutter and Drift/SQLite. Import M-Pesa and bank SMS, categorize transactions, track budgets, fees, assets and NSE holdings, tag transactions, import CSV statements, and back up or restore the whole database. Optional AI categorization and NSE quotes go through a small Node proxy you run yourself.

> **Status: early development.** The full test suite passes and `flutter analyze` reports no issues. Device verification is partial — see [Known limitations](#known-limitations). Not affiliated with or endorsed by Safaricom. "M-Pesa" is a trademark of its owner.

## Features

### Getting data in
- **M-Pesa SMS import** (received, sent, paybill, till, withdraw, deposit, airtime and Fuliza), with duplicate protection on the M-Pesa transaction code. Only messages from the `MPESA` sender are imported (and banks by their exact sender name), so a copied or fake confirmation sent from a phone number is ignored.
- **Bank SMS** for EQUITYBANK, KCB, COOPBANK, NCBA, Stanbic, ABSA, Family Bank, Standard Chartered, DTB and I&M (the newer senders use the same generic debit/credit parser and have not been checked against real messages), stored with a `source` so bank and M-Pesa activity can be told apart. Transfers between them are neither income nor spending.
- **Unparsed messages** are stored, not dropped, so parser gaps stay visible; the permissions screen lists them, supports manual inbox re-import, and has a **Report this message** action that masks names, phone numbers and account numbers (you review the text before sharing it).
- **Statement import (CSV)**: pick a statement CSV with receipt no., completion time, details, status, paid in, withdrawn and balance. Non-completed rows are skipped, rows are deduplicated on receipt number, the existing categoriser is reused, unparseable rows go to the unparsed table, and the result shows scanned/added/duplicates/not completed/not recognised counts. **CSV only — PDF statements are not supported yet.**
- **More hub** (the fifth tab) grouping Assets, Savings Goals, Reports, AI Insights, NSE Market Watch, Manage Categories, Manage Tags, M-Pesa Messages & Permissions, Notifications, Profile, About and Share with Friends.

### Organising
- **Search** by text with optional amount-range, date-range and category filters.
- Custom categories (rename/delete), saved payee rules, bulk re-categorise, and a transaction details screen that can edit amount, category, payee, description and tags.
- **Tags**: attach/detach in details, compact chips on transaction tiles, filter Activity by a tag (clearable), and bulk-tag selected transactions in selection mode.

### Understanding
- Three-layer categorization: your corrections/learned rules → built-in keyword rules → optional AI fallback for unknown payees.
- Reports for six periods (daily to annual) with charts, top payees, previous-period comparison and a Fees & Fuliza entry.
- Budgets with progress, thresholds and days left; a fees and Fuliza tracker.
- **Savings goals** with a target, progress, optional deadline and the monthly amount needed; included in JSON backups.
- **Recurring payments**: payees paid on a regular weekly, fortnightly, monthly or quarterly schedule are detected from your history, and a **Bills due soon** card on Home shows what is due in the next week.
- Assets, liabilities and net worth; NSE holdings are valued at cached/latest quotes and included in net worth.
- Scheduled notifications for budget 80%/100% alerts, a weekly spending summary and NSE price/dividend alerts, honouring locally saved preferences.

### AI and market data (optional, via your own proxy)
- The proxy supports **Anthropic, GitHub Models, Groq and any OpenAI-compatible endpoint** behind one request/response contract. It sends payee names only, batches to an ~8K-token budget, retries HTTP 429 with backoff, and requires a shared secret plus rate limiting.
- **NSE Market Watch** polls a configurable JSON URL, caches quotes in the existing market tables, shows last-updated time, open/closed and offline/stale states, and labels the data "delayed, informational". With MyStocks configured, the proxy fetches live/sandbox quotes and the app labels them **live**, **sandbox** or **sample** accordingly. A GitHub Actions workflow fetches quotes during market hours (weekdays 09:00–15:00 EAT) and publishes `nse.json` to a data branch or Pages.

### Backup
- Export transactions to CSV and a SQLite snapshot through the native share sheet; export reports as filtered CSV or PDF.
- **Full JSON backup** with overwrite or merge restore.
- **Automatic periodic backups** (daily/weekly) to a folder you choose, keeping the last N, configured under Notifications.
- Restore from a chosen DB file with a confirmation step and a schema-version check (incompatible files are rejected); the app prompts a restart because the process must reload the database.

### Privacy, security and personalisation
- **App lock**: biometric plus hashed PIN, stored in secure storage; the window is hidden in the app switcher.
- **Encrypted JSON backups**: exporting a JSON backup offers an optional passphrase (AES-256-GCM, key from PBKDF2-HMAC-SHA256 with a random salt, 200,000 iterations; wrong passphrases and tampering are detected). Restore asks for the passphrase. A forgotten passphrase cannot be recovered. Encrypted files use the `.pesabak` extension.
- **No cloud backup**: Android Auto Backup and phone-to-phone transfer are disabled (`allowBackup=false` plus data-extraction rules), so your data is never copied to a Google account automatically.
- **Network policy**: plain `http://` is accepted only for your own computer or local network (loopback, `10.x`, `172.16-31.x`, `192.168.x`, `.local`); remote servers must use `https://`. This is enforced when you save an address and again at request time.
- **Privacy screen** (More → Privacy): says what stays on the phone, what is never sent, and shows which optional features are on and where they would send data.
- **Notifications**: budget 80%/100% alerts, weekly spending summary and NSE alerts are scheduled locally (Android 13+ permission handled in the app).
- **Language**: English or Swahili, switchable in Settings without a restart (onboarding, Home, navigation and Settings first).
- **Theming**: light/dark/system, colour themes, Material dynamic colour and reduced-motion support.
- **Navigation**: five-tab shell, deep-linkable routes, global search and quick add.
- **Charts**: donut, income/expense bars, spend trend, merchants, net worth and holdings.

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
| Database | Drift + SQLite (schema v7, additive migrations) |
| Charts | fl_chart |
| SMS | flutter_sms_inbox, permission_handler |
| Files | file_picker, share_plus, path_provider |
| Preferences | shared_preferences |
| HTTP | http |
| Security | local_auth, flutter_secure_storage, crypto, cryptography (AES-GCM, PBKDF2) |
| Notifications | flutter_local_notifications, timezone |
| Export | pdf |
| Theming | dynamic_color |
| AI proxy | Node.js + Express; Anthropic, GitHub Models, Groq, OpenAI-compatible |

## Project structure

```
lib/
├─ main.dart
├─ core/                 theme, localization (+ strings/ English and Swahili tables), profile, market status, parsers (M-Pesa, bank),
│                        security (app lock), notifications, periodic backup, shared widgets
├─ data/database.dart    tables + schema v7 migrations (tags, NSE, sources, transfers, savings goals)
├─ features/
│  ├─ ai/                insight engine, AI wording, insights screen
│  ├─ charts/            donut, bars, trend, merchants, net worth, holdings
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
│  ├─ security/          app lock settings
│  ├─ settings/          settings_screen.dart; backups split by layer:
│  │                     backup_csv / backup_service / export_files / export_backup_screen,
│  │                     json_backup_format / _codec / _restore / _screen
│  │                     (export_backup.dart and json_backup.dart re-export them)
│  ├─ transactions/transactions_screen.dart, transaction_details_screen.dart, tx_tile.dart,
│  │  tag_store.dart, tag_picker.dart
│  ├─ shell/             app shell, router, search, quick add
│  └─ welcome/           onboarding
proxy/
├─ server.js             Express API: /categorize, /api/nse, /api/nse/refresh
├─ ai_providers.js       Anthropic / GitHub Models / Groq / OpenAI-compatible providers
├─ nse.js                NSE store, cache, trading hours, scheduler
├─ nse_fetch.js          scheduled fetcher that writes nse.json
├─ mystocks.js, mansa.js MyStocks and Mansa quote sources
├─ *.test.js             proxy tests (node --test)
test/                    unit, migration, widget and fixture tests
.github/workflows/       ci.yml (analyze, test), nse-data.yml (NSE refresh)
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

CI (`.github/workflows/ci.yml`) runs `build_runner`, `flutter analyze`, `flutter test` and the proxy tests on every push to `main` and every pull request.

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

Then set in the app's **AI Insights** screen: the endpoint (e.g. `http://192.168.1.10:3000/categorize`; `http://10.0.2.2:3000` from an emulator) and the same shared secret. Categorisation sends payee names only (no amounts, phone numbers or SMS text). AI wording for insights is separate, off until you opt in, and sends the month's or a chosen period's transactions (date, type, amount, fee, payee, category; at most 80) to your proxy and AI provider after you review an exact preview; it never sends codes, balances, raw SMS or notes. Without a running proxy or provider key, the app shows a clear 401/429/503 hint instead of failing silently.

### NSE data workflow (optional)
`.github/workflows/nse-data.yml` runs on a schedule during market hours (weekdays 09:00–15:00 EAT) plus manual dispatch. `proxy/nse_fetch.js` prefers MyStocks when `MYSTOCKS_API_KEY` is set, otherwise `NSE_SOURCE_URL`, writes `nse.json` (with `source`, `updatedAt`, `generatedAt` and a "delayed, informational" disclaimer) and commits it to a `data` branch or publishes it to Pages. Set `MYSTOCKS_API_KEY` (and/or `NSE_SOURCE_URL`) as repository secrets/variables; the workflow respects robots/terms and writes clearly labelled **sandbox**, **sample** or live/delayed quotes depending on the source. A sandbox key produces `mystocks-sandbox` data; a production key is required for live quotes.

In the app, NSE Market Watch has a configurable feed URL and optional API key (default `http://10.0.2.2:3000/api/nse` when using the local proxy; on a physical phone use the PC LAN IP, e.g. `http://192.168.1.10:3000/api/nse`). The app's key is the **proxy** key (`PROXY_API_KEY`), not the MyStocks key. Point it at the proxy for cached MyStocks quotes, or at the published JSON (raw/data branch or Pages) for a static feed. The app shows a **Sandbox data** pill when the proxy source is `mystocks-sandbox`.

## Building a release

Android builds use Gradle. A release build signs with the release keystore when `android/key.properties` exists; otherwise the release build is refused. For a local-only build add `-PallowDebugSigning=true` (it signs with the debug key). Never distribute a debug-signed build.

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

Without `key.properties`, a release build fails with an explanatory error (for local testing only, override with `cd android && ./gradlew assembleRelease -PallowDebugSigning=true`). Supply the file (or have CI write it from secrets) before any build you intend to distribute, and check the signing config in the build output.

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

The application ID is `com.pesaplanner.app` (the Kotlin `namespace` stays `com.example.mpesa_planner`; it is internal and independent). Confirm or change the ID in `android/app/build.gradle.kts` before the first release; changing it afterwards produces a different app that cannot update an existing install. Installs of earlier builds under `com.example.mpesa_planner` are separate apps and do not carry over their data (use backup/restore).

This project is MIT licensed; see `LICENSE`.

## Android permissions and restrictions

`android/app/src/main/AndroidManifest.xml` declares `READ_SMS` and `INTERNET`.

- **Android 14+ (including the SM-A155F):** for sideloaded apps, `READ_SMS` may be blocked by "restricted settings"; enable it in App settings → Allowed apps → Pesa Planner, then re-request permission. The app's M-Pesa Messages screen shows the current state and a link to app settings.
- `READ_SMS` only works for the **default SMS handler**; otherwise live inbox import will not see messages. Statement import does not need it.
- **Google Play restricts `READ_SMS`** and personal finance apps usually do not qualify for an exception, so a Play Store release is unlikely without another import method. Sideloading works.

## Known limitations

- **PDF statements are not supported**; statement import is CSV only (a PDF pick shows an explanation).
- **iOS cannot read SMS**; Google Play restricts `READ_SMS`, so Android is the real target.
- **Live inbox import was not verified on a physical device in this pass.** It requires the default SMS handler and (on Android 14+) unrestricted `READ_SMS`; parsing and import logic are covered by tests instead. Do not assume live SMS works until verified on a device.
- **Restore requires an app restart** (the process must reload the database).
- **Periodic backups run when the app is opened**, not from a background service, so a backup is only taken if the app has been used since it became due.
- **MyStocks is wired, but the supplied key is sandbox.** A sandbox key returns MyStocks-flagged data; the proxy labels it `mystocks-sandbox` and the app shows **Sandbox data**, not live. A production key (`pk_live_`) is needed for live/delayed quotes; without a key the workflow uses samples, which are labelled. Data is delayed and informational only. The proxy's `/api/nse` fails closed (503) when `PROXY_API_KEY` is unset, so configure the app's proxy key or point it at a published JSON URL.
- **AI needs a running proxy and a provider key**; otherwise the app surfaces 401/429/503 guidance.
- **Swahili covers the main surfaces only** (onboarding, Home, navigation, Settings and more); the remaining screens fall back to English.
- Parser patterns are based on known message formats and may miss variants; unrecognised messages are stored as unparsed rather than dropped.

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
- [x] Scheduled notifications (budget alerts, weekly summary, NSE alerts) and automatic periodic backups
- [x] Tag chips on Home's recent tiles
- [x] Swahili copy option
- [x] Release setup: application ID, release signing guard, LICENSE, CI
- [x] Search filters, recurring-payment detection with a Bills due soon card, savings goals

### Undone
- [ ] 1. Verify on a physical SM-A155F: restricted settings, live inbox import, unparsed view, CSV picker, export/restore, AI Insights against a running proxy
- [ ] 2. Tune parsers on real (redacted) messages from the reported unparsed list, and add bank-specific formats for the newer senders
- [ ] 3. PDF statement import (only if a pure-Dart extractor copes; otherwise stay CSV-only)
- [ ] 3b. Home-screen widget (today's spend and budget left); needs native Android widget code
- [ ] 4. Production MyStocks key for live data; remove the sample fallback before publishing
- [ ] 5. Confirm or change the application ID (`com.pesaplanner.app`) before the first release
- [ ] 6. Encrypt the SQLite snapshot and periodic backups too (JSON backups are already covered); move secrets (proxy secret, NSE key) from SharedPreferences into secure storage
- [ ] 7. Move UI strings to ARB files and extend Swahili coverage to every screen

## Privacy

Transactions stay on your device, and nothing is backed up to the cloud automatically (see **Privacy** in the app for the full list). Encryption covers JSON backups only: the SQLite snapshot and the automatic periodic backups are plain files, so keep them in a folder you trust. Notification text (budget amounts, share prices) is marked private so a secure lock screen hides it, but it is visible once the phone is unlocked. Do not commit real SMS, statements or screenshots of them; redact names and phone numbers in tests and fixtures.

## License

This project is MIT licensed. See `LICENSE`.
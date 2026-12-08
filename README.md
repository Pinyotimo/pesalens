# Pesa Planner

Offline-first M-Pesa expense tracker for Android. Imports M-Pesa SMS, parses each transaction, auto-categorizes it (rules, learned corrections, optional AI fallback), and produces daily, weekly, monthly, quarterly, semi-annual and annual reports.

> **Status: early development.** The parser has been tested against sample messages only, and the app has not yet been verified on a physical device with real SMS. Expect rough edges.
>
> Not affiliated with or endorsed by Safaricom. "M-Pesa" is a trademark of its owner.

## Features

- Import M-Pesa SMS directly from the inbox (Android only)
- Import bank SMS too (Equity, KCB, Co-op Bank, NCBA), tagged with a source column so the two can be told apart
- Parser for received, sent, paybill, till, withdraw, deposit, airtime and Fuliza messages
- Duplicate protection using the M-Pesa transaction code
- Unrecognised messages are stored, not dropped, so parser gaps stay visible
- Categorization in three layers:
  1. Your corrections (learned per payee, always win)
  2. Built-in keyword rules (KPLC, Naivas, Uber, etc.)
  3. Optional AI fallback for unknown payees
- Reports for 6 periods with period navigation, category pie chart, top payees and comparison with the previous period
- Searchable transaction list with tap-to-recategorize
- All data stored on-device (SQLite via Drift)

## Reporting rules

- **Income:** received transactions only
- **Spending:** sent, paybill, till, airtime, withdrawals
- **Excluded from both:** cash deposits and Fuliza principal
- **Transfers** (M-Pesa <-> bank, or bank to M-Pesa) are neither income nor spending, so they don't double-count; their fees still count
- **NSE holdings:** cached quotes plus your share holdings; market value is added to net worth on the Assets screen
- **Fees:** transaction costs and Fuliza interest, tracked separately

## Tech stack

| Layer | Choice |
|---|---|
| App | Flutter (Android-first) |
| Database | Drift + SQLite |
| Charts | fl_chart |
| SMS | flutter_sms_inbox, permission_handler |
| AI proxy | Node.js + Express + Anthropic SDK |

## Project structure

```
lib/
├─ main.dart
├─ core/
│  ├─ categories.dart
│  ├─ models/mpesa_transaction.dart
│  └─ parser/mpesa_parser.dart
├─ data/database.dart
└─ features/
   ├─ import/sms_importer.dart
   ├─ categorize/categorizer.dart
   ├─ categorize/llm_categorizer.dart
   ├─ reports/report_service.dart
   ├─ reports/reports_screen.dart
   └─ transactions/transactions_screen.dart
proxy/            # Node proxy for AI categorization
test/             # parser tests
```

## Getting started

### Prerequisites

- Flutter SDK (stable) and Android SDK
- A real Android phone with USB or wireless debugging (an emulator has no M-Pesa messages)
- Node.js 18+ (only if using the AI fallback)

### Run the app

```bash
flutter pub get
flutter pub run build_runner build
flutter run -d <device-id>
```

Generated files (`*.g.dart`) are git-ignored, so run build_runner after cloning.

### Run the tests

```bash
flutter test
```

### AI categorization (optional)

The app never holds an API key. It calls a small proxy that you run yourself.

```bash
cd proxy
npm install
```

PowerShell:

```powershell
$env:ANTHROPIC_API_KEY="your-key"
node server.js
```

macOS/Linux:

```bash
ANTHROPIC_API_KEY="your-key" node server.js
```

Then set `kProxyUrl` in `lib/features/categorize/llm_categorizer.dart`:

- Android emulator: `http://10.0.2.2:3000/categorize`
- Real phone: `http://<your-pc-lan-ip>:3000/categorize` (same Wi-Fi)

Only payee names are sent to the proxy, never amounts, phone numbers or full messages.

The proxy has no authentication or rate limiting. Add both before exposing it beyond your own network.

## Android permissions

`android/app/src/main/AndroidManifest.xml` needs:

```xml
<uses-permission android:name="android.permission.READ_SMS"/>
<uses-permission android:name="android.permission.INTERNET"/>
```

## Known limitations

- **iOS cannot read SMS.** Import there would need statement upload or paste, which is not built yet.
- **Google Play restricts `READ_SMS`.** Personal finance apps generally do not qualify for an exception, so a Play Store release is unlikely without another import method. Sideloading works.
- Parser patterns are based on known M-Pesa message formats and may miss variants.
- No PDF statement import, notifications or report export yet.

## Roadmap

- [ ] Verify on a real device and tune parser against real messages
- [ ] M-Pesa statement (PDF/CSV) import
- [ ] Scheduled daily/weekly summary notifications
- [ ] Export reports (PDF/CSV)
- [ ] Budgets and spending alerts
- [ ] Proxy authentication and rate limiting

## Privacy

Transactions stay on your device. Do not commit real SMS, statements or screenshots of them to this repository; redact names and phone numbers in tests.

## License

Choose a license (e.g. MIT) and add a `LICENSE` file.

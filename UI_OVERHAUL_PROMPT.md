# UI overhaul: status and next work

Last checked by reading the code and running `flutter analyze` (no issues) and `flutter test` (331 passing). Part of the progress below is uncommitted in the working tree. Nothing has been verified on a physical device.

## Progress

| Area | State | Notes |
|---|---|---|
| 1. Theming | Done | Light/dark/system, colour themes, Dynamic Color, theme picker, `theme_test.dart` |
| 2. Styling and motion | Done | SoftCard, FadeSlideIn, counters, shimmer, pull-to-refresh, reduce-motion; error-state tests in `screen_error_test.dart`, `reports_error_test.dart` |
| 3. Navigation | Done | NavigationBar/Rail, custom `AppRouter` (no go_router), quick add, search |
| 4. Authorization and privacy | Done | App lock, secure PIN storage, SMS permission flow, AI opt-in and preview |
| 5. Onboarding and Home hero | Done | Welcome flow, replay from About, "Why Pesa Planner" |
| 6. Charts | Done | Six charts, custom range picker, table alternative and empty-state test for each chart |
| 7. AI insights | Done | Local engine, dismiss, thumbs up/down. Styling still to polish (see below) |
| 8. Import/export | Mostly done | CSV and bank CSV import, preview, undo, isolates, filtered CSV/PDF export, JSON backup. PDF statement import not done |
| 9. Differentiators | Mostly done | Swahili selector exists (`lib/core/localization.dart`, uncommitted); only one file references the language flag, so coverage is probably thin |
| 10. Quality bar | Partly done | `touch_targets_test.dart` and `large_text_layout_test.dart` added; tablet/wide checks and device runs unverified |

## Done since the first status check (uncommitted)
- Home tag chips (`home_tags_test.dart`)
- Notification scheduling and periodic backups (`lib/core/notifications/`, `lib/core/backup/`, `backup_notification_test.dart`)
- `LICENSE`, `android/key.properties.example`, `@anthropic-ai/sdk` removed from the proxy
- Parser fixtures, Swahili selector, touch-target, large-text and error-state tests

## Undone

**Existing app**
- [ ] Device verification on a physical phone (live SMS, restricted settings, CSV picker, export/restore, AI against the proxy)
- [ ] PDF statement import (only if a pure-Dart extractor copes; otherwise CSV only with a clear message)
- [ ] Swahili coverage for the remaining screens, plus review of the translations
- [ ] Styling pass on the AI Insights screens
- [ ] Styling pass on NSE Market Watch
- [ ] Production MyStocks key; remove the sample fallback
- [ ] Parser tuning on redacted real messages (fixtures exist in `test/fixtures/parsers/`; more variants needed)
- [ ] Application ID is still `com.example.mpesa_planner`
- [ ] Verify scheduled notifications and periodic backups on a device (code and tests exist)

**New scope**
- [ ] Sign up, sign in, password reset (optional account)
- [ ] Profile view and edit profile (the local name-only profile exists in `lib/core/profile.dart`)
- [ ] Usage analytics (opt-in, privacy-preserving)
- [ ] Admin panel for the app owners
- [ ] Public landing page for the app
- [ ] New-user directives (first-run guide and in-app tips)

## Decisions to settle first

The README promises "private by default, no account required, on-device database". Accounts, analytics and an admin panel pull against that, so the prompts below assume these rules. Change them here before running anything:
1. **Accounts are optional.** The app stays fully usable without one.
2. **Transactions never leave the device**, with or without an account. The server holds only account identity, profile and opt-in usage events.
3. **Analytics are opt-in**, off by default, aggregate and anonymous: no amounts, payees, phone numbers or message text.
4. **Backend:** not chosen. The first subagent proposes options (for example Supabase, Firebase, or extending the existing Node proxy with a database) with cost and trade-offs, and waits for approval before adding anything.
5. **Admin panel is a separate web app**, not part of the Android app, with owner-only roles.

## Prompts

Use these in order. Preamble for every prompt: *"Read `UI_OVERHAUL_PROMPT.md` and the relevant code first; extend it, do not rewrite working features. Run `flutter analyze` and `flutter test` (and `npm test` in `proxy/` where relevant) after each step, add tests for logic and widgets, ask before adding a dependency larger than a few hundred KB, and report what you could not verify. Do not commit secrets or real SMS/statements."*

How to use subagents: the lead agent splits the work, launches the subagents in a single message so they run in parallel, gives each a narrow scope and the exact files it owns, and does not let two subagents edit the same file. The lead merges the results, runs the full test suite and reports. Run the review subagent last, with only the diff.

### P1. Finish and verify the existing app (parallel subagents)
> Lead: split this into parallel subagents, each owning separate files, then merge and run the full suite.
> - **Subagent A (Home tags, done):** show tag chips on Home's recent tiles, loading tags for visible rows in one query; widget test with tagged and untagged rows.
> - **Subagent B (Swahili):** extend the English/Swahili strings to every remaining screen, keeping KES formatting and EAT times; tests for language switching on three screens.
> - **Subagent C (notifications and backups, built; needs device check):** make the notification settings functional (budget 80/100%, weekly summary, NSE alerts) and add optional periodic backups keeping the last N. Propose the package and its size before adding it. Test the schedule logic with a fake clock.
> - **Subagent D (PDF statements):** evaluate a pure-Dart extractor against a redacted fixture; implement it behind the existing preview screen only if it works, else show a clear message.
> - **Subagent E (parsers):** add redacted fixtures for the variants I paste and fix misses; keep unknowns as unparsed.
> - **Subagent F (release housekeeping, mostly done):** set the application ID I give you, confirm the git-ignored `key.properties` signing config works, and document building a release APK. The proxy SDK removal and `LICENSE` are done.

### P2. AI Insights styling
> Restyle the AI Insights screens (`lib/features/ai/`) using the existing theme, SoftCard, motion and chart style. Launch three subagents in parallel: (A) the insights list and cards: hierarchy, severity cues that do not rely on colour alone, "AI-generated, not financial advice" label, dismiss and thumbs controls with 48dp targets; (B) the settings, opt-in and preview dialogs: clear explanation of exactly what is sent, graceful offline/error/empty states; (C) tests: light and dark, small phone, tablet and 2x text scale, plus reduce-motion. Lead merges and screenshots nothing it did not run.

### P3. NSE Market Watch styling
> Restyle NSE Market Watch (`lib/features/more/nse_market_screen.dart`) and the holdings and allocation views. Launch three subagents in parallel: (A) the quote list: price, change and percent with arrows and text, not red/green alone, sparkline or range bar if data exists, "delayed, informational" and live/sandbox/sample pills, market open/closed state; (B) the feed settings and proxy key section, plus offline, stale and error states with a clear next action; (C) tests for empty, populated, stale and sandbox states in light/dark and at large text. Keep the existing provenance labels.

### P4. Accounts: sign up, sign in, password reset
> Lead first launches one research subagent to propose the backend (see Decision 4) and stops for my approval. After approval, launch in parallel: (A) backend auth: sign up, sign in, sign out, email verification, password reset, rate limiting, hashed passwords or a managed provider, and secrets only in environment variables; (B) app screens: sign up, sign in, forgot/reset password, validation, loading/error states, tokens in `flutter_secure_storage`, a "Continue without an account" path, themed and in English and Swahili; (C) tests: auth state, form validation, token storage, and the signed-out path; (D) a security review subagent: session handling, brute force, account enumeration, and a check that no transaction data is sent anywhere.

### P5. Profile and edit profile
> Extend the local profile (`lib/core/profile.dart`) into a profile screen and an edit screen: display name, avatar/initials, phone (optional), preferred language, and account email and sign-out when signed in. Keep it working offline and without an account. Launch in parallel: (A) screens and navigation from More and Settings; (B) storage and sync of profile fields for signed-in users, never transactions, with conflict handling; (C) widget and unit tests, including large text and dark mode. Include delete-account and export-my-data actions with confirmation.

### P6. Analytics (opt-in)
> Add privacy-preserving usage analytics per Decision 3. Launch in parallel: (A) an event schema and client: screen views, feature use, app version and error counts, a random install ID, batching and offline queue; (B) an opt-in screen in onboarding and Settings showing exactly what is collected, with an off switch that deletes the queue; (C) a server endpoint with validation, rate limits and retention limit; (D) tests proving no amounts, payees, phone numbers or message text can enter an event, and that nothing is sent without opt-in.

### P7. Admin panel for the app owners
> Build a separate web admin app (suggest `admin/`) for owners only. Launch in parallel: (A) auth and roles: owner and admin roles, MFA if the backend supports it, audit log of admin actions; (B) dashboards from the opt-in analytics: active installs, sign-ups, feature use, versions, error counts, NSE proxy and AI proxy health and rate-limit hits; (C) user management: list, search, disable, delete accounts, and handle data-deletion requests, never showing transaction data because the server does not hold it; (D) tests and a threat-model review subagent covering role checks on every route, CSRF/XSS and secrets. Document how to run and deploy it.

### P8. Public landing page
> Build a public landing page for Pesa Planner (suggest `landing/`, static and fast). Launch in parallel: (A) design and content: hero, features, "Why Pesa Planner" (no competitor names), privacy promise, how it works, screenshots, FAQ, sideload/APK install steps and the Android SMS restrictions explained honestly (no Play Store claim); (B) SEO, accessibility, performance and mobile layout, with English and Swahili; (C) legal pages: privacy policy and terms matching what the app actually collects, plus the "not affiliated with Safaricom" notice. Test with a Lighthouse-style check and report scores.

### P9. Directives for new users
> Add guidance for first-time users beyond the welcome flow. Launch in parallel: (A) a first-run checklist on Home (grant SMS or import a statement, set a budget, pick a theme, optionally set app lock and sign in) that shows progress and can be dismissed; (B) contextual tips and empty-state coaching on each screen, plus a Help screen with FAQ and the Android 14 restricted-settings steps; (C) a replayable coach-mark tour of the main tabs, skippable and reduce-motion aware; (D) tests for checklist state, tour skip/replay and Swahili copy.

### P10. Final review and device pass
> Launch independent subagents with only the diff, not my conclusions: (A) correctness review of every change; (B) security and privacy review (secrets, auth, analytics, admin, data leaving the device); (C) accessibility review at 48dp, large text, contrast and screen readers; (D) a manual device checklist for me to run on the SM-A155F. Then update the status table above and the README roadmap.

---

# Original prompt

You are working on Pesa Planner, a Flutter M-Pesa finance app (Drift DB, SMS import, budgets, assets, NSE market watch, AI categorizer via a local proxy). Read the existing code first (lib/core/theme.dart, lib/core/widgets.dart, lib/features/*) and extend it. Do not rewrite working features. Keep every change behind tests where logic is involved, run `flutter analyze` and `flutter test`, and report what you could not verify.

GOAL: make the app feel like a polished, distinctive product, not a generic expense tracker.

1. THEMING
   - Light, Dark and System modes, with a 3-way selector in Settings that persists (SharedPreferences) and applies instantly without restart.
   - Add 4-5 selectable colour themes (e.g. "Mpesa Green", "Savannah", "Midnight", "Coral", "Mono"), each with a full light and dark ColorScheme. Define them in one place in core/theme.dart. Use semantic colours (income, expense, warning) that stay legible and meet WCAG AA contrast in every theme.
   - Respect system text scaling and Dynamic Color (Material You) where available.
   - Remove hard-coded colours from screens; everything reads from the theme.

2. STYLING AND MOTION
   - Consistent spacing, radii, typography scale and card style (build on SoftCard).
   - Motion: page transitions, staggered list entrances (build on FadeSlideIn), animated number counters for balances, chart draw-in animations, tap feedback, shimmer skeletons while loading, pull-to-refresh. Keep durations 150-400 ms.
   - Honour "reduce motion" (MediaQuery.disableAnimations) by disabling non-essential animation.
   - Empty, loading and error states for every screen, with a clear next action.

3. NAVIGATION
   - Bottom navigation (Home, Transactions, Insights, Budgets, More) using NavigationBar on phones and NavigationRail on wide screens, with state preserved per tab.
   - Deep-linkable routes (go_router or equivalent), a global quick-add action, search, and correct back-button behaviour on Android.

4. AUTHORIZATION AND PRIVACY
   - Optional app lock: biometric (local_auth) with PIN fallback, locks on background after a configurable delay, hides content in the app switcher.
   - Store the PIN hashed with a salt and any secrets in flutter_secure_storage, never in SharedPreferences or in source.
   - SMS permission flow: explain why before asking, handle "denied" and "permanently denied", and keep the app useful without SMS (manual entry or statement import).
   - Never send transaction data to the AI proxy without an explicit opt-in toggle, and show exactly what is sent.

5. LANDING / ONBOARDING
   - First-run welcome flow of 3-4 screens: what the app does, privacy promise (data stays on device), SMS permission, choose theme, optionally set app lock and a monthly budget. Skippable, shown once, re-openable from Settings.
   - A home dashboard "hero": balance, this-month spend vs budget, top category, one AI insight.

6. CHARTS (fl_chart or equivalent, themed, accessible)
   - Spending by category (donut), monthly income vs expense (grouped bars), daily spend trend (line with budget line), top merchants (horizontal bars), net worth/assets over time (area), NSE holdings allocation and gain/loss.
   - Time range selector (week/month/3 months/year/custom), tap-to-inspect tooltips, legends, and a text/table alternative for screen readers. Colours must not rely on red/green alone.

7. AI INSIGHTS
   - Insight cards: overspending alerts, unusual transactions, subscriptions detected, fee-saving tips (M-Pesa charges), budget forecasts, plain-language monthly summary.
   - Compute everything possible locally first; use the LLM only for wording or categorisation, and degrade gracefully offline. Label AI content as AI-generated and "not financial advice". Let users dismiss or give thumbs up/down on each insight.

8. IMPORT AND EXPORT
   - Import: M-Pesa statement PDF/CSV and bank CSV via file picker, with a preview screen (rows found, duplicates skipped, errors) before committing, and an undo.
   - Export: CSV and PDF reports and a full JSON backup, filtered by date range and category, shared via the system share sheet. Backup restore with validation and a clear overwrite-vs-merge choice.
   - Large files must not freeze the UI (use isolates), and errors must be human-readable.

9. WHAT MAKES THIS DIFFERENT (keep and surface these in the UI)
   - Built for M-Pesa: understands paybill/till/send/withdraw formats and the exact transaction fees, and shows "fees paid this month".
   - Private by default: on-device database, no account required, optional AI.
   - Works offline, with NSE market watch and holdings in the same place as day-to-day money.
   - Kenya-specific: KES formatting, EAT market hours, Swahili-friendly copy option.
   Add a short "Why Pesa Planner" comparison section (on the welcome flow and in About), without naming or disparaging specific competitors.

10. QUALITY BAR
   - Accessibility: 48dp touch targets, semantic labels, contrast checks, large-text layouts that do not overflow.
   - Test on a small phone, a large phone and a tablet/wide window, in both light and dark.
   - Add widget tests for theme switching, onboarding, and each new chart's empty and populated states.
   - Work in small steps: propose the order, finish one area, run the tests, then continue. Ask before adding any dependency larger than a few hundred KB.

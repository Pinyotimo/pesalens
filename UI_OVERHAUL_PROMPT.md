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

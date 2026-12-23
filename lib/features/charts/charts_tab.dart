import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import 'budget_progress.dart';
import 'candle_chart.dart';
import 'chart_data.dart';
import 'chart_range.dart';
import 'chart_range_selector.dart';
import 'heatmap_calendar.dart';
import 'holdings_chart.dart';
import 'income_expense_bars.dart';
import 'merchants_chart.dart';
import 'net_worth_chart.dart';
import 'price_history_chart.dart';
import 'spend_trend_chart.dart';
import 'waterfall_chart.dart';

/// Narrows an "All" window to start at the month of the first transaction.
ChartRangeWindow fitToData(
    ChartRangeWindow window, Iterable<TxRow> rows, DateTime now) {
  if (window.kind != ChartRange.all) return window;
  var first = now;
  for (final t in rows) {
    if (t.timestamp.isBefore(first)) first = t.timestamp;
  }
  return ChartRangeWindow(
      kind: window.kind,
      start: DateTime(first.year, first.month),
      end: window.end);
}

class _Loaded {
  const _Loaded(this.rows, this.budgets, this.prices, this.held, this.wealth,
      this.window);

  final List<TxRow> rows;
  final Map<String, double> budgets;
  final Map<String, List<PricePoint>> prices;
  final Set<String> held;
  final WealthData wealth;
  final ChartRangeWindow window;
}

/// The visual half of the analysis screen. The range selector drives the net
/// worth, price, income and cash-flow charts; the calendar, candles and budget
/// bars have their own fixed periods.
class ChartsTab extends StatefulWidget {
  const ChartsTab({super.key, required this.db, this.now});

  final AppDb db;
  final DateTime? now;

  @override
  State<ChartsTab> createState() => _ChartsTabState();
}

class _ChartsTabState extends State<ChartsTab>
    with AutomaticKeepAliveClientMixin {
  ChartRange _range = ChartRange.threeMonths;
  late ChartRangeWindow _window =
      windowFor(_range, widget.now ?? DateTime.now());
  late Future<_Loaded> _future = _load();

  @override
  bool get wantKeepAlive => true;

  Future<_Loaded> _load() async {
    final db = widget.db;
    final rows = await db.all();
    final budgets = await db.budgetMap();
    final window = fitToData(_window, rows, widget.now ?? DateTime.now());
    final holdings = await db.holdings();
    return _Loaded(
      rows,
      budgets,
      await db.priceHistory(),
      {for (final h in holdings) h.symbol},
      await WealthRepository(db).load(window, budgets),
      window,
    );
  }

  List<TxRow> _within(List<TxRow> rows, ChartRangeWindow w) => [
        for (final t in rows)
          if (!t.timestamp.isBefore(w.start) && t.timestamp.isBefore(w.end)) t
      ];

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = AppStrings.of(context);
    return FutureBuilder<_Loaded>(
      future: _future,
      builder: (context, snap) {
        // Keep the previous charts up while a new range loads, so the range
        // bar and scroll position survive.
        if (snap.hasError) {
          return ScreenError(
            message: s.t('chart.loadError'),
            onRetry: () => setState(() => _future = _load()),
          );
        }
        final d = snap.data;
        if (d == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final now = widget.now ?? DateTime.now();
        final data = buildChartData(
          window: d.window,
          rows: _within(d.rows, d.window),
          previousRows: _within(d.rows, d.window.previous),
          monthlyBudget: d.budgets.values.fold<double>(0, (a, b) => a + b),
        );
        final month = _within(d.rows, windowFor(ChartRange.month, now));
        final spentThisMonth = buildChartData(
          window: windowFor(ChartRange.month, now),
          rows: month,
          previousRows: const [],
        ).categories;
        const gap = SizedBox(height: AppSpacing.lg);
        // Not a lazy list: the calendar month and selections must survive
        // scrolling out of view.
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ChartRangeBar(
              value: _range,
              onChanged: (w) => setState(() {
                _range = w.kind;
                _window = w;
                _future = _load();
              }),
            ),
            gap,
            NetWorthChartCard(points: d.wealth.history),
            gap,
            IncomeExpenseBarsCard(buckets: data.buckets),
            gap,
            WaterfallChartCard(
              income: data.income,
              expenses: data.expenses,
              fees: data.fees,
            ),
            gap,
            SpendTrendChartCard(
              buckets: data.buckets,
              hasBudget: data.monthlyBudget > 0,
            ),
            gap,
            MerchantsChartCard(
              merchants: data.merchants,
              total: data.expenses,
            ),
            gap,
            PriceHistoryCard(history: d.prices, window: d.window, held: d.held),
            gap,
            if (d.held.isNotEmpty) ...[
              HoldingsChartCard(
                holdings: d.wealth.holdings,
                unpricedCount: d.wealth.unpricedHoldings,
              ),
              gap,
            ],
            BudgetProgressCard(
              budgets: d.budgets,
              spent: {for (final c in spentThisMonth) c.name: c.value},
              now: now,
            ),
            gap,
            HeatmapCalendarCard(spend: dailySpend(d.rows), now: now),
            gap,
            CandleChartCard(candles: monthCandles(d.rows)),
          ]),
        );
      },
    );
  }
}

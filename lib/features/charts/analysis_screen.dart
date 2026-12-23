import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import 'analysis_data.dart';
import 'category_detail_screen.dart';
import 'chart_card.dart';
import 'charts_tab.dart';
import 'sparkline.dart';

/// Loads rows for the analysis window.
class AnalysisRepository {
  const AnalysisRepository(this.db);

  final AppDb db;

  Future<AnalysisData> load({DateTime? now, int monthCount = 6}) async {
    final at = now ?? DateTime.now();
    final from = analysisWindowStart(at, monthCount: monthCount);
    final to = DateTime(at.year, at.month + 1)
        .subtract(const Duration(milliseconds: 1));
    final rows = await db.between(from, to);
    final budgets = await db.budgetMap();
    return buildAnalysis(
      rows: rows,
      now: at,
      monthCount: monthCount,
      monthlyBudget: budgets.values.fold<double>(0, (a, b) => a + b),
    );
  }
}

/// Full-screen analysis: month-over-month, trends, savings, projection, fees,
/// category-by-month breakdown with drill-down.
///
/// Entry point for navigation: `AnalysisScreen(db: db)`.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, required this.db, this.now});

  final AppDb db;

  /// Clock override for tests.
  final DateTime? now;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  late Future<AnalysisData> _future;

  @override
  void initState() {
    super.initState();
    _future = AnalysisRepository(widget.db).load(now: widget.now);
  }

  void _retry() => setState(() {
        _future = AnalysisRepository(widget.db).load(now: widget.now);
      });

  void _drill(String category) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CategoryDetailScreen(
              db: widget.db, category: category, now: widget.now),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('analysis.title')),
          bottom: TabBar(tabs: [
            Tab(text: s.t('analysis.tabCharts')),
            Tab(text: s.t('analysis.tabInsights')),
          ]),
        ),
        body: ContentWidth(
          child: TabBarView(children: [
            ChartsTab(db: widget.db, now: widget.now),
            _insights(context),
          ]),
        ),
      ),
    );
  }

  Widget _insights(BuildContext context) {
    final s = AppStrings.of(context);
    return FutureBuilder<AnalysisData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ScreenError(
            message: s.t('analysis.loadError'),
            onRetry: _retry,
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            AnalysisView(data: snap.data!, onCategoryTap: _drill),
          ],
        );
      },
    );
  }
}

/// The analysis sections for already-built [data]. Embeddable in any scroll
/// view (it is a plain column).
class AnalysisView extends StatelessWidget {
  const AnalysisView({super.key, required this.data, this.onCategoryTap});

  final AnalysisData data;

  /// Opens a category drill-down; rows are not tappable when null.
  final ValueChanged<String>? onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (data.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: EmptyState(
          icon: Icons.insights_rounded,
          title: s.t('analysis.empty'),
          message: s.t('analysis.emptyHint'),
        ),
      );
    }
    const gap = SizedBox(height: AppSpacing.lg);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SavingsTile(data: data),
        gap,
        _AverageTile(data: data),
        gap,
        _ProjectionTile(projection: data.projection),
        gap,
        _MoversCard(data: data, onTap: onCategoryTap),
        gap,
        _ComparisonCard(data: data, onTap: onCategoryTap),
        gap,
        _TrendsCard(data: data),
        gap,
        _MatrixCard(data: data, onTap: onCategoryTap),
        gap,
        _FeesCard(data: data),
      ],
    );
  }
}

String _pct(double v) => v.abs().toStringAsFixed(0);

/// Arrow + text change indicator. Meaning never depends on colour alone.
class TrendBadge extends StatelessWidget {
  const TrendBadge({super.key, required this.delta, this.upIsGood = false});

  final CategoryDelta delta;

  /// True for income, where an increase is the positive outcome.
  final bool upIsGood;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final trend = delta.trend;
    final pct = delta.percent;
    final text = switch (trend) {
      Trend.fresh => s.t('analysis.fresh'),
      Trend.flat => s.t('analysis.flat'),
      Trend.up => pct == null
          ? s.f('analysis.upAmount', {'amount': ksh(delta.delta.abs())})
          : s.f('analysis.up', {'pct': _pct(pct)}),
      Trend.down => pct == null
          ? s.f('analysis.downAmount', {'amount': ksh(delta.delta.abs())})
          : s.f('analysis.down', {'pct': _pct(pct)}),
    };
    final icon = switch (trend) {
      Trend.up => Icons.arrow_upward_rounded,
      Trend.down => Icons.arrow_downward_rounded,
      Trend.flat => Icons.remove_rounded,
      Trend.fresh => Icons.fiber_new_rounded,
    };
    final bool? good = switch (trend) {
      Trend.up || Trend.fresh => upIsGood,
      Trend.down => !upIsGood,
      Trend.flat => null,
    };
    final color = good == null
        ? theme.colorScheme.onSurfaceVariant
        : good
            ? AppColors.income(context)
            : AppColors.expense(context);
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.lines,
  });

  final IconData icon;
  final String title;
  final String value;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SoftCard(
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            ]),
            const SizedBox(height: AppSpacing.sm),
            Text(value,
                style: AppText.of(theme, AppTextRole.headline)
                    .copyWith(color: theme.colorScheme.onSurface)),
            for (final l in lines) ...[
              const SizedBox(height: AppSpacing.xs),
              l,
            ],
          ],
        ),
      ),
    );
  }
}

Widget _note(BuildContext context, String text) => Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
    );

class _SavingsTile extends StatelessWidget {
  const _SavingsTile({required this.data});
  final AnalysisData data;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final rate = data.savingsRate;
    final last = data.previousSavingsRate;
    return _MetricTile(
      icon: Icons.savings_rounded,
      title: s.t('analysis.savingsRate'),
      value: rate == null ? '-' : '${rate.toStringAsFixed(0)}%',
      lines: [
        _note(
            context,
            rate == null
                ? s.t('analysis.savingsNoIncome')
                : s.f('analysis.savingsRateValue',
                    {'pct': rate.toStringAsFixed(0)})),
        if (last != null)
          _note(context,
              s.f('analysis.savingsLast', {'pct': last.toStringAsFixed(0)})),
      ],
    );
  }
}

class _AverageTile extends StatelessWidget {
  const _AverageTile({required this.data});
  final AnalysisData data;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = data.projection;
    return _MetricTile(
      icon: Icons.calendar_today_rounded,
      title: s.t('analysis.avgDaily'),
      value: ksh(p.averageDaily),
      lines: [
        _note(context, s.f('analysis.avgDailyNote', {'n': '${p.daysElapsed}'})),
      ],
    );
  }
}

class _ProjectionTile extends StatelessWidget {
  const _ProjectionTile({required this.projection});
  final SpendProjection projection;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = projection;
    final String verdict;
    if (!p.hasBudget) {
      verdict = s.t('analysis.projectedNoBudget');
    } else {
      verdict = s.f(
        p.overBudget ? 'analysis.projectedOver' : 'analysis.projectedUnder',
        {'amount': ksh(p.overBy.abs()), 'budget': ksh(p.budget)},
      );
    }
    final ratio = p.hasBudget ? p.projected / p.budget : 0.0;
    return _MetricTile(
      icon: p.overBudget
          ? Icons.warning_amber_rounded
          : Icons.trending_flat_rounded,
      title: s.t('analysis.projected'),
      value: ksh(p.projected),
      lines: [
        if (p.hasBudget)
          BarMeter(
            value: ratio.clamp(0.0, 1.0) * 100,
            max: 100,
            color: p.overBudget
                ? AppColors.warning(context)
                : AppColors.income(context),
          ),
        _note(context, verdict),
        _note(context, s.f('analysis.daysLeft', {'n': '${p.daysLeft}'})),
      ],
    );
  }
}

class _MoversCard extends StatelessWidget {
  const _MoversCard({required this.data, this.onTap});
  final AnalysisData data;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('analysis.moversTitle'), style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          if (data.movers.isEmpty)
            _note(context, s.t('analysis.moversEmpty'))
          else
            for (final m in data.movers)
              _DeltaRow(delta: m, showAmounts: true, onTap: onTap),
        ],
      ),
    );
  }
}

class _DeltaRow extends StatelessWidget {
  const _DeltaRow({
    required this.delta,
    this.upIsGood = false,
    this.showAmounts = false,
    this.isTotal = false,
    this.onTap,
  });

  final CategoryDelta delta;
  final bool upIsGood;
  final bool showAmounts;
  final bool isTotal;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = AppStrings.of(context);
    final name = isTotal ? s.t('analysis.total') : delta.name;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isTotal) ...[
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(categoryIcon(delta.name),
                  size: 18, color: categoryColor(delta.name)),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isTotal ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                Text(
                  showAmounts
                      ? '${ksh(delta.previous)} → ${ksh(delta.current)}'
                      : ksh(delta.current),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: TrendBadge(delta: delta, upIsGood: upIsGood),
            ),
          ),
        ],
      ),
    );
    if (onTap == null || isTotal) return row;
    return InkWell(
      onTap: () => onTap!(delta.name),
      borderRadius: AppRadius.small,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTouch.minimum),
        child: row,
      ),
    );
  }
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.data, this.onTap});
  final AnalysisData data;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);

    List<String> tableRow(CategoryDelta d, String name) => [
          name,
          ksh(d.current),
          ksh(d.previous),
          d.percent == null
              ? (d.trend == Trend.fresh ? s.t('analysis.fresh') : ksh(d.delta))
              : '${d.delta >= 0 ? '+' : '-'}${_pct(d.percent!)}%',
        ];

    final spendLabel = s.t('analysis.spendByCategory');
    final incomeLabel = s.t('analysis.incomeByCategory');
    final rows = [
      tableRow(data.totalSpend, '$spendLabel · ${s.t('analysis.total')}'),
      for (final d in data.spendDeltas) tableRow(d, '$spendLabel · ${d.name}'),
      tableRow(data.totalIncome, '$incomeLabel · ${s.t('analysis.total')}'),
      for (final d in data.incomeDeltas)
        tableRow(d, '$incomeLabel · ${d.name}'),
    ];

    Widget section(String title, CategoryDelta total, List<CategoryDelta> items,
        bool upIsGood, ValueChanged<String>? tap) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(title,
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: theme.colorScheme.primary)),
          ),
          _DeltaRow(
              delta: total,
              upIsGood: upIsGood,
              showAmounts: true,
              isTotal: true),
          for (final d in items)
            _DeltaRow(
                delta: d, upIsGood: upIsGood, showAmounts: true, onTap: tap),
        ],
      );
    }

    return ChartCard(
      title: s.t('analysis.mom'),
      subtitle: s.t('analysis.momSubtitle'),
      columns: [
        s.t('analysis.colCategory'),
        s.t('analysis.colThis'),
        s.t('analysis.colLast'),
        s.t('analysis.colChange'),
      ],
      rows: rows,
      semanticsLabel: s.t('analysis.mom'),
      chart: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          section(spendLabel, data.totalSpend, data.spendDeltas, false, onTap),
          if (data.incomeDeltas.isNotEmpty || data.totalIncome.current > 0)
            section(
                incomeLabel, data.totalIncome, data.incomeDeltas, true, null),
        ],
      ),
    );
  }
}

/// Line styles so series differ by shape and dash, not only by colour.
const _dashes = <List<int>?>[
  null,
  [8, 4],
  [2, 4],
  [10, 3, 2, 3],
  [4, 4],
];

FlDotPainter _dotFor(int series, Color color, Color stroke) {
  switch (series % 4) {
    case 1:
      return FlDotSquarePainter(
          size: 8, color: color, strokeWidth: 1.5, strokeColor: stroke);
    case 2:
      return FlDotCrossPainter(size: 9, color: color, width: 2);
    case 3:
      return FlDotCirclePainter(
          radius: 4, color: stroke, strokeWidth: 2, strokeColor: color);
    default:
      return FlDotCirclePainter(
          radius: 4, color: color, strokeWidth: 1.5, strokeColor: stroke);
  }
}

class _TrendsCard extends StatelessWidget {
  const _TrendsCard({required this.data});
  final AnalysisData data;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final trends = data.trends;
    final months = data.months;
    final labels = [
      for (final m in months) s.monthName(m.month).substring(0, 3),
    ];
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final skip = textScale > 1.3 ? 2 : 1;
    var maxY = 0.0;
    for (final t in trends) {
      for (final v in t.values) {
        if (v > maxY) maxY = v;
      }
    }
    final hasData = maxY > 0;
    maxY = hasData ? maxY * 1.15 : 1;

    final Widget chart;
    if (trends.isEmpty || !hasData) {
      chart = ChartEmpty(label: s.t('analysis.trendsEmpty'));
    } else {
      chart = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 220 + (textScale - 1) * 40,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY,
                minX: 0,
                maxX: (months.length - 1).toDouble(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                    strokeWidth: 1,
                    dashArray: const [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    axisNameWidget: Text('KES',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                    axisNameSize: 16,
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40 + (textScale - 1) * 6,
                      interval: maxY / 4,
                      getTitlesWidget: (v, meta) => v == 0 || v >= maxY
                          ? const SizedBox.shrink()
                          : Text(compact(v),
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24 + (textScale - 1) * 8,
                      interval: 1,
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        if (i < 0 || i >= labels.length || i % skip != 0) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(labels[i],
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant)),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.inverseSurface,
                    getTooltipItems: (spots) => [
                      for (final spot in spots)
                        LineTooltipItem(
                          s.f('analysis.trendTooltip', {
                            'category': trends[spot.barIndex].name,
                            'amount': ksh(spot.y),
                          }),
                          TextStyle(
                            color: scheme.onInverseSurface,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  for (var i = 0; i < trends.length; i++)
                    LineChartBarData(
                      spots: [
                        for (var j = 0; j < months.length; j++)
                          FlSpot(j.toDouble(), trends[i].values[j]),
                      ],
                      isCurved: false,
                      barWidth: 2.5,
                      color: AppColors.series(context, i),
                      dashArray: _dashes[i % _dashes.length],
                      dotData: FlDotData(
                        getDotPainter: (spot, p, bar, idx) => _dotFor(
                            i, AppColors.series(context, i), scheme.surface),
                      ),
                    ),
                ],
              ),
              duration: AppMotion.duration(context, AppMotion.slow),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ChartLegend(items: [
            for (var i = 0; i < trends.length; i++)
              (trends[i].name, AppColors.series(context, i)),
          ]),
        ],
      );
    }

    return ChartCard(
      title: s.t('analysis.trendsTitle'),
      subtitle: s.f('analysis.trendsSubtitle', {'n': '${months.length}'}),
      columns: [s.t('analysis.colCategory'), ...labels],
      rows: [
        for (final t in trends) [t.name, for (final v in t.values) ksh(v)],
      ],
      semanticsLabel: trends.isEmpty
          ? s.t('analysis.trendsEmpty')
          : '${s.t('analysis.trendsTitle')}: ${[
              for (final t in trends) '${t.name} ${ksh(t.values.last)}',
            ].join(', ')}',
      chart: chart,
    );
  }
}

/// Every category by month, with a totals row that reconciles to spend.
class _MatrixCard extends StatelessWidget {
  const _MatrixCard({required this.data, this.onTap});
  final AnalysisData data;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final matrix = data.categoryMatrix;
    final labels = [
      for (final m in data.months) s.monthName(m.month).substring(0, 3),
    ];
    final totals = [for (final m in data.months) m.expenses];

    final rows = [
      for (final c in matrix) [c.name, for (final v in c.values) ksh(v)],
      [s.t('analysis.total'), for (final v in totals) ksh(v)],
    ];

    return ChartCard(
      title: s.t('analysis.matrixTitle'),
      subtitle: s.t('analysis.matrixSubtitle'),
      columns: [s.t('analysis.colCategory'), ...labels],
      rows: rows,
      semanticsLabel: s.t('analysis.matrixTitle'),
      chart: Column(
        children: [
          for (final c in matrix)
            InkWell(
              onTap: onTap == null ? null : () => onTap!(c.name),
              borderRadius: AppRadius.small,
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(minHeight: AppTouch.minimum - 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Icon(categoryIcon(c.name),
                        size: 18, color: categoryColor(c.name)),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                        child: Text(c.name, style: theme.textTheme.bodyMedium)),
                    Sparkline(
                        values: c.values, color: AppColors.series(context, 0)),
                    const SizedBox(width: AppSpacing.sm),
                    Text(ksh(c.values.last),
                        style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFamily: AppColors.numberFont(context))),
                    if (onTap != null)
                      Icon(Icons.chevron_right_rounded,
                          size: 18, color: theme.colorScheme.onSurfaceVariant),
                  ]),
                ),
              ),
            ),
          const Divider(),
          Row(children: [
            Expanded(
                child: Text(s.t('analysis.total'),
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w800))),
            Text(ksh(totals.last),
                style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFamily: AppColors.numberFont(context))),
          ]),
        ],
      ),
    );
  }
}

class _FeesCard extends StatelessWidget {
  const _FeesCard({required this.data});
  final AnalysisData data;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final f = data.fees;
    final args = {'amount': ksh(f.hintAmount), 'count': '${f.hintCount}'};
    final hint = switch (f.hint) {
      FeeHintKind.none => s.t('analysis.hintNone'),
      FeeHintKind.fuliza => s.f('analysis.hintFuliza', args),
      FeeHintKind.withdrawals => s.f('analysis.hintWithdrawals', args),
      FeeHintKind.smallTransfers => s.f('analysis.hintSmall', args),
      FeeHintKind.general => s.t('analysis.hintGeneral'),
    };
    return SoftCard(
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              IconBadge(
                  icon: Icons.receipt_long_rounded,
                  color: AppColors.fees(context),
                  size: 36),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                  child: Text(s.t('analysis.feesTitle'),
                      style: theme.textTheme.titleMedium)),
            ]),
            const SizedBox(height: AppSpacing.md),
            Text(s.t('analysis.feesPaid'), style: theme.textTheme.bodySmall),
            Text(ksh(f.fees),
                style: AppText.of(theme, AppTextRole.headline).copyWith(
                    color: theme.colorScheme.onSurface,
                    fontFamily: AppColors.numberFont(context))),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.md,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                    s.f('analysis.feesPercent',
                        {'pct': f.percentOfSpend.toStringAsFixed(1)}),
                    style: theme.textTheme.bodyMedium),
                TrendBadge(delta: f.change),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_outline_rounded,
                    size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(hint, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

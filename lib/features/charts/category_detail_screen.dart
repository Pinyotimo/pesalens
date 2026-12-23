import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../transactions/tx_tile.dart';
import 'analysis_data.dart';
import 'analysis_screen.dart' show TrendBadge;
import 'chart_card.dart';

/// Drill-down for one spending category: monthly bars, change vs last month
/// and the transactions behind the numbers.
///
/// Constructor: `CategoryDetailScreen(db: db, category: 'Groceries')`.
class CategoryDetailScreen extends StatefulWidget {
  const CategoryDetailScreen({
    super.key,
    required this.db,
    required this.category,
    this.now,
    this.monthCount = 6,
  });

  final AppDb db;
  final String category;
  final DateTime? now;
  final int monthCount;

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  late Future<CategoryDrill> _future;

  Future<CategoryDrill> _load() async {
    final at = widget.now ?? DateTime.now();
    final rows = await widget.db.between(
      analysisWindowStart(at, monthCount: widget.monthCount),
      DateTime(at.year, at.month + 1).subtract(const Duration(milliseconds: 1)),
    );
    return buildCategoryDrill(
      rows: rows,
      category: widget.category,
      now: at,
      monthCount: widget.monthCount,
    );
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.category)),
      body: ContentWidth(
        child: FutureBuilder<CategoryDrill>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ScreenError(
                message: s.t('analysis.loadError'),
                onRetry: () => setState(() => _future = _load()),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [CategoryDrillView(drill: snap.data!)],
            );
          },
        ),
      ),
    );
  }
}

/// Body of the drill-down for an already-built [CategoryDrill].
class CategoryDrillView extends StatelessWidget {
  const CategoryDrillView({super.key, required this.drill});

  final CategoryDrill drill;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = AppColors.series(context, 0);
    final labels = [
      for (final m in drill.months) s.monthName(m).substring(0, 3),
    ];
    final fees = drill.fees.last;
    final maxY = drill.spend.fold<double>(0, (a, b) => b > a ? b : a);
    final top = maxY <= 0 ? 1.0 : maxY * 1.2;
    final textScale = MediaQuery.textScalerOf(context).scale(1);

    final Widget chart = drill.total <= 0
        ? ChartEmpty(
            label: s.f('analysis.detailNoTransactions',
                {'n': '${drill.months.length}'}))
        : SizedBox(
            height: 200 + (textScale - 1) * 40,
            child: BarChart(
              BarChartData(
                maxY: top,
                alignment: BarChartAlignment.spaceAround,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: top / 4,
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
                      interval: top / 4,
                      getTitlesWidget: (v, meta) => v == 0 || v >= top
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
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        if (i < 0 || i >= labels.length) {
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
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.inverseSurface,
                    getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                      s.f('analysis.detailMonthTooltip', {
                        'month': labels[group.x],
                        'amount': ksh(rod.toY),
                      }),
                      TextStyle(
                        color: scheme.onInverseSurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < drill.spend.length; i++)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                        toY: drill.spend[i],
                        color: i == drill.spend.length - 1
                            ? color
                            : color.withValues(alpha: 0.55),
                        width: 18,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4)),
                      ),
                    ]),
                ],
              ),
              duration: AppMotion.duration(
                  context, const Duration(milliseconds: 300)),
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                IconBadge(
                    icon: categoryIcon(drill.category), color: color, size: 36),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                    child: Text(s.t('analysis.detailThisMonth'),
                        style: theme.textTheme.titleSmall)),
              ]),
              const SizedBox(height: AppSpacing.sm),
              Text(ksh(drill.currentSpend),
                  style: AppText.of(theme, AppTextRole.headline).copyWith(
                      color: scheme.onSurface,
                      fontFamily: AppColors.numberFont(context))),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(s.t('analysis.detailVsLast'),
                      style: theme.textTheme.bodySmall),
                  TrendBadge(delta: drill.change),
                ],
              ),
              if (fees > 0) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(s.f('analysis.detailFees', {'amount': ksh(fees)}),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ChartCard(
          title: s.t('analysis.detailTrend'),
          subtitle: s.f('analysis.detailTotal', {
            'amount': ksh(drill.total),
            'n': '${drill.months.length}',
          }),
          columns: [s.t('analysis.colThis'), s.t('chart.amount')],
          rows: [
            for (var i = 0; i < drill.months.length; i++)
              [labels[i], ksh(drill.spend[i])],
          ],
          semanticsLabel: '${drill.category}: ${[
            for (var i = 0; i < labels.length; i++)
              '${labels[i]} ${ksh(drill.spend[i])}',
          ].join(', ')}',
          chart: chart,
        ),
        const SizedBox(height: AppSpacing.sm),
        SectionHeader(s.t('analysis.detailTransactions')),
        if (drill.transactions.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(s.f('analysis.detailNoTransactions',
                {'n': '${drill.months.length}'})),
          )
        else
          for (final t in drill.transactions.take(50))
            TxTile(row: t, showDate: true),
      ],
    );
  }
}

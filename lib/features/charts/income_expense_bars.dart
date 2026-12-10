import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import 'chart_card.dart';
import 'chart_data.dart';

/// Grouped income vs spending bars, one group per bucket.
class IncomeExpenseBars extends StatelessWidget {
  const IncomeExpenseBars({
    super.key,
    required this.buckets,
    this.height = 230,
  });

  final List<ChartBucket> buckets;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = AppStrings.of(context);
    final scheme = theme.colorScheme;
    if (buckets.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(s.t('chart.emptyNoData')),
        ),
      );
    }

    final values = <double>[
      for (final b in buckets) ...[b.income, b.expenses],
    ];
    final peak = values.fold<double>(0, (m, v) => v > m ? v : m);
    if (peak <= 0) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            s.t('chart.emptyNoIncomeSpending'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final maxY = peak * 1.2;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final step = buckets.length > 12 ? 2 : 1;
    final effectiveStep = textScale > 1.4 ? step + 1 : step;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _LegendDot(
                      color: AppColors.income(context),
                      label: s.t('chart.legendIncome')),
                  _LegendDot(
                      color: AppColors.expense(context),
                      label: s.t('chart.legendSpent')),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                s.f('chart.netLine', {
                  'value': ksh(buckets.fold<double>(0, (sum, b) => sum + b.net))
                }),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, c) {
            // Very narrow cards (large text on a small screen) keep the bars
            // but drop the axis labels; the card's data table carries the
            // exact numbers.
            final narrow = c.maxWidth < 300;
            return SizedBox(
              width: c.maxWidth,
              height: height,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  alignment: BarChartAlignment.spaceAround,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                      strokeWidth: 1,
                      dashArray: const [4, 4],
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: !narrow,
                        reservedSize: narrow ? 0 : 40 + (textScale - 1) * 6,
                        interval: maxY / 4,
                        getTitlesWidget: (value, meta) {
                          if (value == 0 || value >= maxY) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            compact(value),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 10 + (textScale - 1) * 2,
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: !narrow,
                        reservedSize: narrow ? 0 : 24 + (textScale - 1) * 10,
                        interval: step.toDouble(),
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          if (i < 0 ||
                              i >= buckets.length ||
                              i % effectiveStep != 0) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: EdgeInsets.only(
                              top: 4 + (textScale - 1) * 4,
                            ),
                            child: Text(
                              buckets[i].label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontSize: 10 + (textScale - 1) * 2,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => scheme.inverseSurface,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final b = buckets[groupIndex];
                        final label = rodIndex == 0
                            ? s.t('chart.income')
                            : s.t('chart.spent');
                        return BarTooltipItem(
                          '${b.label}\n$label ${ksh(rod.toY)}',
                          TextStyle(
                            color: scheme.onInverseSurface,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < buckets.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 4,
                        barRods: [
                          BarChartRodData(
                            toY: buckets[i].income,
                            width: 8,
                            color: AppColors.income(context),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          BarChartRodData(
                            toY: buckets[i].expenses,
                            width: 8,
                            color: AppColors.expense(context),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ],
                      ),
                  ],
                ),
                duration: AppMotion.duration(
                    context, const Duration(milliseconds: 500)),
                curve: Curves.easeOutCubic,
              ),
            );
          },
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Income vs spending card with a per-period table.
class IncomeExpenseBarsCard extends StatelessWidget {
  const IncomeExpenseBarsCard({
    super.key,
    required this.buckets,
    this.subtitle,
  });

  final List<ChartBucket> buckets;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final rows = [
      for (final b in buckets)
        [
          b.label,
          ksh(b.income),
          ksh(b.expenses),
          ksh(b.fees),
          ksh(b.net),
        ],
    ];
    final income = buckets.fold<double>(0, (sum, b) => sum + b.income);
    final expenses = buckets.fold<double>(0, (sum, b) => sum + b.expenses);
    final summary = s.f('chart.incomeVsSpendingSummary', {
      'income': ksh(income),
      'expenses': ksh(expenses),
      'net': ksh(income - expenses),
    });

    return ChartCard(
      title: s.t('chart.incomeVsSpending'),
      subtitle: subtitle ?? s.t('chart.incomeExpensesPerPeriod'),
      semanticsLabel: summary,
      chart: buckets.isEmpty
          ? ChartEmpty(label: s.t('chart.emptyNoData'))
          : IncomeExpenseBars(buckets: buckets),
      columns: [
        s.t('chart.period'),
        s.t('chart.income'),
        s.t('chart.spent'),
        s.t('chart.fees'),
        s.t('chart.net'),
      ],
      rows: rows,
    );
  }
}

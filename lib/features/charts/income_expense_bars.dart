import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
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
    final scheme = theme.colorScheme;
    if (buckets.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No data in this period'),
        ),
      );
    }

    final values = <double>[
      for (final b in buckets) ...[b.income, b.expenses],
    ];
    final peak = values.fold<double>(0, (m, v) => v > m ? v : m);
    if (peak <= 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No income or spending in this period',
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
          child: Row(
            children: [
              _LegendDot(color: AppColors.income(context), label: 'Income'),
              const SizedBox(width: 16),
              _LegendDot(color: AppColors.expense(context), label: 'Spent'),
              const Spacer(),
              Text(
                'Net ${ksh(buckets.fold<double>(0, (s, b) => s + b.net))}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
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
                    showTitles: true,
                    reservedSize: 40 + (textScale - 1) * 6,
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
                    showTitles: true,
                    reservedSize: 24 + (textScale - 1) * 10,
                    interval: step.toDouble(),
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 ||
                          i >= buckets.length ||
                          i % effectiveStep != 0) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: EdgeInsets.only(top: 4 + (textScale - 1) * 4),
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
                    final label = rodIndex == 0 ? 'Income' : 'Spent';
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
            duration:
                AppMotion.duration(context, const Duration(milliseconds: 500)),
            curve: Curves.easeOutCubic,
          ),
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
    final income = buckets.fold<double>(0, (s, b) => s + b.income);
    final expenses = buckets.fold<double>(0, (s, b) => s + b.expenses);
    final summary = 'Income versus spending. Income ${ksh(income)}, '
        'spending ${ksh(expenses)}, net ${ksh(income - expenses)}.';

    return ChartCard(
      title: 'Income vs spending',
      subtitle: subtitle ?? 'Income and expenses per period',
      semanticsLabel: summary,
      chart: buckets.isEmpty
          ? const ChartEmpty(label: 'No data in this period')
          : IncomeExpenseBars(buckets: buckets),
      columns: const ['Period', 'Income', 'Spent', 'Fees', 'Net'],
      rows: rows,
    );
  }
}

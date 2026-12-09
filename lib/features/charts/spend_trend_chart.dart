import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import 'chart_card.dart';
import 'chart_data.dart';

/// Daily/weekly spend line with a dashed budget line.
///
/// The budget is prorated per bucket by [ChartBucket.budget], so a daily
/// bucket gets roughly a thirtieth of the monthly budget and a monthly bucket
/// gets the full amount. When no budgets exist the dashed line is omitted and
/// the card says so.
class SpendTrendChart extends StatelessWidget {
  const SpendTrendChart({
    super.key,
    required this.buckets,
    this.height = 220,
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

    final spent = buckets.map((b) => b.expenses).toList();
    final budgets = buckets.map((b) => b.budget).toList();
    final maxSpent = spent.fold<double>(0, (m, v) => v > m ? v : m);
    final maxBudget = budgets.fold<double>(0, (m, v) => v > m ? v : m);
    if (maxSpent <= 0 && maxBudget <= 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No spending in this period',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final hasBudget = maxBudget > 0;
    final peak = [maxSpent, maxBudget].reduce((a, b) => a > b ? a : b);
    final maxY = peak <= 0 ? 1.0 : peak * 1.2;

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final step = buckets.length > 24
        ? 3
        : buckets.length > 12
            ? 2
            : 1;
    final effectiveStep = textScale > 1.4 ? step + 1 : step;
    final reserved = 24 + (textScale - 1) * 10;

    final spendColor = AppColors.expense(context);
    final budgetColor = AppColors.warning(context);

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY,
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: scheme.outlineVariant.withValues(alpha: 0.45),
              strokeWidth: 1,
              dashArray: const [4, 4],
            ),
          ),
          borderData: FlBorderData(show: false),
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
                reservedSize: reserved,
                interval: step.toDouble(),
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (i < 0 || i >= buckets.length || i % effectiveStep != 0) {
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
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => scheme.inverseSurface,
              getTooltipItems: (spots) {
                if (spots.isEmpty) return const [];
                final i = spots.first.x.round().clamp(0, buckets.length - 1);
                final b = buckets[i];
                return [
                  LineTooltipItem(
                    hasBudget
                        ? '${b.label}\nSpent ${ksh(b.expenses)}\nBudget ${ksh(b.budget)}'
                        : '${b.label}\nSpent ${ksh(b.expenses)}',
                    TextStyle(
                      color: scheme.onInverseSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ];
              },
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (var i = 0; i < buckets.length; i++)
                  FlSpot(i.toDouble(), buckets[i].expenses),
              ],
              isCurved: buckets.length > 2,
              barWidth: 2.5,
              color: spendColor,
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    spendColor.withValues(alpha: 0.28),
                    spendColor.withValues(alpha: 0.02),
                  ],
                ),
              ),
              dotData: FlDotData(show: buckets.length <= 12),
            ),
            if (hasBudget)
              LineChartBarData(
                spots: [
                  for (var i = 0; i < buckets.length; i++)
                    FlSpot(i.toDouble(), buckets[i].budget),
                ],
                isCurved: false,
                barWidth: 1.5,
                color: budgetColor,
                dashArray: const [6, 6],
                belowBarData: BarAreaData(show: false),
                dotData: FlDotData(show: false),
              ),
          ],
        ),
        duration: AppMotion.duration(context, const Duration(milliseconds: 500)),
        curve: Curves.easeOutCubic,
      ),
    );
  }
}

/// Spending trend card with a full data table.
class SpendTrendChartCard extends StatelessWidget {
  const SpendTrendChartCard({
    super.key,
    required this.buckets,
    this.hasBudget = false,
  });

  final List<ChartBucket> buckets;
  final bool hasBudget;

  @override
  Widget build(BuildContext context) {
    final totalSpent = buckets.fold<double>(0, (s, b) => s + b.expenses);
    final totalBudget = buckets.fold<double>(0, (s, b) => s + b.budget);
    final rows = [
      for (final b in buckets) [b.label, ksh(b.expenses), ksh(b.budget)],
    ];
    final summary = hasBudget
        ? 'Spending trend. Total spent ${ksh(totalSpent)} against a budget of ${ksh(totalBudget)}.'
        : 'Spending trend. Total spent ${ksh(totalSpent)}. No monthly budget is set.';

    return ChartCard(
      title: 'Spending trend',
      subtitle: hasBudget
          ? 'Daily spend against your budget'
          : 'No monthly budget set — add one in Budgets',
      semanticsLabel: summary,
      chart: buckets.isEmpty
          ? const ChartEmpty(label: 'No data in this period')
          : SpendTrendChart(buckets: buckets),
      columns: const ['Period', 'Spent', 'Budget'],
      rows: rows,
    );
  }
}
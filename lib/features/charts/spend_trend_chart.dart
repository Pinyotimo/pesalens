import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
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

    final spent = buckets.map((b) => b.expenses).toList();
    final budgets = buckets.map((b) => b.budget).toList();
    final maxSpent = spent.fold<double>(0, (m, v) => v > m ? v : m);
    final maxBudget = budgets.fold<double>(0, (m, v) => v > m ? v : m);
    if (maxSpent <= 0 && maxBudget <= 0) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            s.t('chart.emptyNoSpending'),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _LegendLine(spendColor, s.t('chart.legendDailySpend')),
              _LegendLine(budgetColor, s.t('chart.legendBudgetLimit'),
                  dashed: true),
            ],
          ),
        ),
        SizedBox(
          height: height > 18 ? height - 18 : height,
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
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => scheme.inverseSurface,
                  getTooltipItems: (spots) {
                    if (spots.isEmpty) return const [];
                    final i =
                        spots.first.x.round().clamp(0, buckets.length - 1);
                    final b = buckets[i];
                    return [
                      LineTooltipItem(
                        hasBudget
                            ? '${b.label}\n'
                                '${s.f('chart.tooltipSpent', {
                                    'amount': ksh(b.expenses)
                                  })}\n'
                                '${s.f('chart.tooltipBudget', {
                                    'amount': ksh(b.budget)
                                  })}'
                            : '${b.label}\n'
                                '${s.f('chart.tooltipSpent', {
                                    'amount': ksh(b.expenses)
                                  })}',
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
            duration:
                AppMotion.duration(context, const Duration(milliseconds: 500)),
            curve: Curves.easeOutCubic,
          ),
        ),
      ],
    );
  }
}

class _LegendLine extends StatelessWidget {
  const _LegendLine(this.color, this.label, {this.dashed = false});

  final Color color;
  final String label;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 18,
          height: 12,
          child: dashed
              ? CustomPaint(painter: _DashedLinePainter(color))
              : CustomPaint(
                  painter: _SolidLinePainter(color),
                ),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _SolidLinePainter extends CustomPainter {
  final Color color;

  const _SolidLinePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, size.height / 2 - 1, size.width, 2),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SolidLinePainter old) => old.color != color;
}

class _DashedLinePainter extends CustomPainter {
  final Color color;

  const _DashedLinePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dash = 4.0;
    const gap = 4.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(math.min(x + dash, size.width), size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter old) => old.color != color;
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
    final s = AppStrings.of(context);
    final totalSpent = buckets.fold<double>(0, (sum, b) => sum + b.expenses);
    final totalBudget = buckets.fold<double>(0, (sum, b) => sum + b.budget);
    final rows = [
      for (final b in buckets) [b.label, ksh(b.expenses), ksh(b.budget)],
    ];
    final summary = hasBudget
        ? s.f('chart.trendSummaryBudget',
            {'spent': ksh(totalSpent), 'budget': ksh(totalBudget)})
        : s.f('chart.trendSummaryNoBudget', {'spent': ksh(totalSpent)});

    return ChartCard(
      title: s.t('chart.spendingTrend'),
      subtitle:
          hasBudget ? s.t('chart.dailySpendBudget') : s.t('chart.noBudgetSet'),
      semanticsLabel: summary,
      chart: buckets.isEmpty
          ? ChartEmpty(label: s.t('chart.emptyNoData'))
          : SpendTrendChart(buckets: buckets),
      columns: [
        s.t('chart.period'),
        s.t('chart.spent'),
        s.t('chart.budget'),
      ],
      rows: rows,
    );
  }
}

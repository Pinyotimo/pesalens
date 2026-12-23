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
    // Net savings shares the bars' axis, so a shortfall extends it below zero.
    final lowest = buckets.fold<double>(0, (m, b) => b.net < m ? b.net : m);
    final minY = lowest * 1.2;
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
                  _LegendDot(
                      color: scheme.onSurface, label: s.t('chart.netSavings')),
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
            final leftSize = narrow ? 0.0 : 40 + (textScale - 1) * 6;
            final bottomSize = narrow ? 0.0 : 24 + (textScale - 1) * 10;
            // Thin bars down for long ranges so a month of days still fits.
            final barWidth = ((c.maxWidth - leftSize) / buckets.length / 2.8)
                .clamp(1.5, 8.0);
            final chart = SizedBox(
              width: c.maxWidth,
              height: height,
              child: BarChart(
                BarChartData(
                  minY: minY,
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
                        reservedSize: leftSize,
                        interval: (maxY - minY) / 4,
                        getTitlesWidget: (value, meta) {
                          if (value == meta.min || value == meta.max) {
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
                        reservedSize: bottomSize,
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
                          '${b.label}\n$label ${ksh(rod.toY)}\n'
                          '${s.t('chart.netSavings')} ${ksh(b.net)}',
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
                        barsSpace: 2,
                        barRods: [
                          BarChartRodData(
                            toY: buckets[i].income,
                            width: barWidth,
                            color: AppColors.income(context),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          BarChartRodData(
                            toY: buckets[i].expenses,
                            width: barWidth,
                            color: AppColors.expense(context),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ],
                      ),
                  ],
                ),
                duration: AppMotion.duration(context, AppMotion.slow),
                curve: Curves.easeOutCubic,
              ),
            );
            return Stack(children: [
              chart,
              Positioned(
                left: leftSize,
                right: 0,
                top: 0,
                bottom: bottomSize,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _NetLinePainter(
                      values: [for (final b in buckets) b.net],
                      minY: minY,
                      maxY: maxY,
                      color: scheme.onSurface,
                      ring: scheme.surfaceContainer,
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      ],
    );
  }
}

/// The net-savings line, drawn over the bar groups. Group centres follow
/// [BarChartAlignment.spaceAround]: the middle of equal-width slots.
class _NetLinePainter extends CustomPainter {
  _NetLinePainter({
    required this.values,
    required this.minY,
    required this.maxY,
    required this.color,
    required this.ring,
  });

  final List<double> values;
  final double minY;
  final double maxY;
  final Color color;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / values.length;
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(slot * (i + 0.5),
            size.height * (1 - (values[i] - minY) / (maxY - minY))),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    if (values.length > 14) return;
    for (final p in points) {
      canvas.drawCircle(p, 5, Paint()..color = ring);
      canvas.drawCircle(p, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _NetLinePainter old) =>
      old.values != values ||
      old.minY != minY ||
      old.maxY != maxY ||
      old.color != color;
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
      'net': ksh(buckets.fold<double>(0, (sum, b) => sum + b.net)),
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

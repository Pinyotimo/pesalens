import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import 'chart_card.dart';
import 'chart_data.dart';

/// Net worth area: wallet balance plus today's asset/holdings value, less
/// liabilities, plotted over the window's balance history.
class NetWorthArea extends StatelessWidget {
  const NetWorthArea({
    super.key,
    required this.points,
    this.height = 230,
  });

  final List<NetWorthPoint> points;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = AppStrings.of(context);
    final scheme = theme.colorScheme;
    if (points.isEmpty) {
      return ChartEmpty(label: s.t('chart.emptyNoNetWorth'));
    }

    final values = points.map((p) => p.netWorth).toList();
    final minV = values.reduce((a, b) => a < b ? a : b);
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final minY = minV < 0 ? minV * 1.15 : 0;
    final maxY = maxV > 0 ? maxV * 1.15 : 1;
    final bottom = minY;
    final top = maxY > bottom ? maxY : bottom + 1;

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final step = points.length > 12 ? 2 : 1;
    final effectiveStep = textScale > 1.4 ? step + 1 : step;
    final primary = Theme.of(context).colorScheme.primary;

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: bottom.toDouble(),
          maxY: top.toDouble(),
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
                reservedSize: 44 + (textScale - 1) * 6,
                interval: (top - bottom) / 4,
                getTitlesWidget: (value, meta) {
                  if (value == bottom || value >= top) {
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
                  if (i < 0 || i >= points.length || i % effectiveStep != 0) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: EdgeInsets.only(top: 4 + (textScale - 1) * 4),
                    child: Text(
                      points[i].label,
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
                final i = spots.first.x.round().clamp(0, points.length - 1);
                final p = points[i];
                return [
                  LineTooltipItem(
                    '${p.label}\n'
                    '${s.t('chart.netWorth')} ${ksh(p.netWorth)}\n'
                    '${s.t('chart.wallet')} ${ksh(p.wallet)}\n'
                    '${s.t('chart.assets')} ${ksh(p.assets)}\n'
                    '${s.t('chart.liabilities')} ${ksh(p.liabilities)}',
                    TextStyle(
                      color: scheme.onInverseSurface,
                      fontSize: 11,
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
                for (var i = 0; i < points.length; i++)
                  FlSpot(i.toDouble(), points[i].netWorth),
              ],
              isCurved: points.length > 2,
              barWidth: 2.5,
              color: primary,
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    primary.withValues(alpha: 0.28),
                    primary.withValues(alpha: 0.02),
                  ],
                ),
              ),
              dotData: FlDotData(show: points.length <= 12),
            ),
          ],
        ),
        duration:
            AppMotion.duration(context, const Duration(milliseconds: 500)),
        curve: Curves.easeOutCubic,
      ),
    );
  }
}

/// Net worth card with a per-date table.
class NetWorthChartCard extends StatelessWidget {
  const NetWorthChartCard({super.key, required this.points});

  final List<NetWorthPoint> points;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final rows = [
      for (final p in points)
        [
          p.label,
          ksh(p.wallet),
          ksh(p.assets),
          ksh(p.liabilities),
          ksh(p.netWorth),
        ],
    ];
    final latest = points.isEmpty ? null : points.last;
    final summary = latest == null
        ? '${s.t('chart.emptyNoNetWorth')}.'
        : s.f('chart.netWorthSummary',
            {'value': ksh(latest.netWorth), 'label': latest.label});

    return ChartCard(
      title: s.t('chart.netWorthOverTime'),
      subtitle: s.t('chart.netWorthSubtitle'),
      semanticsLabel: summary,
      chart: points.isEmpty
          ? ChartEmpty(label: s.t('chart.emptyNoNetWorth'))
          : NetWorthArea(points: points),
      columns: [
        s.t('chart.date'),
        s.t('chart.wallet'),
        s.t('chart.assets'),
        s.t('chart.liabilities'),
        s.t('chart.netWorth'),
      ],
      rows: rows,
    );
  }
}

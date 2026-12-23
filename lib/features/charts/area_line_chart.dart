import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';

/// Smooth line with a gradient fill and a crosshair that follows the finger.
class AreaLineChart extends StatefulWidget {
  const AreaLineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.tooltip,
    this.height = 230,
  }) : assert(values.length == labels.length);

  final List<double> values;
  final List<String> labels;

  /// Tooltip text for the point at an index.
  final String Function(int index) tooltip;
  final double height;

  @override
  State<AreaLineChart> createState() => _AreaLineChartState();
}

class _AreaLineChartState extends State<AreaLineChart> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final values = widget.values;
    final color = AppColors.series(context, 0);

    var low = values.first, high = values.first;
    for (final v in values) {
      if (v < low) low = v;
      if (v > high) high = v;
    }
    // A line chart need not start at zero: pad around the data so the
    // movement is visible.
    final pad = high == low
        ? (high == 0 ? 1.0 : high.abs() * 0.1)
        : (high - low) * 0.15;
    final minY = low - pad;
    final maxY = high + pad;

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final every = (values.length / (textScale > 1.4 ? 3 : 5)).ceil();
    final axisStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontSize: 10 + (textScale - 1) * 2,
    );
    final guide = FlLine(
      color: scheme.onSurfaceVariant,
      strokeWidth: 1,
      dashArray: const [4, 3],
    );
    final touched =
        _touched != null && _touched! < values.length ? _touched : null;

    return SizedBox(
      height: widget.height,
      child: LineChart(
        LineChartData(
          minY: minY,
          maxY: maxY,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: scheme.outlineVariant.withValues(alpha: 0.45),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          extraLinesData: ExtraLinesData(horizontalLines: [
            if (touched != null)
              HorizontalLine(
                y: values[touched],
                color: guide.color,
                strokeWidth: guide.strokeWidth,
                dashArray: guide.dashArray,
              ),
          ]),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44 + (textScale - 1) * 6,
                getTitlesWidget: (value, meta) =>
                    value == meta.min || value == meta.max
                        ? const SizedBox.shrink()
                        : Text(compact(value), style: axisStyle),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24 + (textScale - 1) * 10,
                interval: 1,
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (value != i ||
                      i < 0 ||
                      i >= values.length ||
                      i % every != 0) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(widget.labels[i], style: axisStyle),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchCallback: (event, response) {
              final spots = response?.lineBarSpots;
              final next = event.isInterestedForInteractions &&
                      spots != null &&
                      spots.isNotEmpty
                  ? spots.first.spotIndex
                  : null;
              if (next != _touched) setState(() => _touched = next);
            },
            getTouchLineStart: (_, __) => minY,
            getTouchLineEnd: (_, __) => maxY,
            getTouchedSpotIndicator: (bar, indexes) => [
              for (final _ in indexes)
                TouchedSpotIndicatorData(guide, const FlDotData(show: true)),
            ],
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => scheme.inverseSurface,
              getTooltipItems: (spots) => [
                for (final spot in spots)
                  LineTooltipItem(
                    widget.tooltip(spot.spotIndex),
                    TextStyle(
                      color: scheme.onInverseSurface,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (var i = 0; i < values.length; i++)
                  FlSpot(i.toDouble(), values[i]),
              ],
              isCurved: values.length > 2,
              preventCurveOverShooting: true,
              barWidth: 2,
              color: color,
              dotData: FlDotData(show: values.length == 1),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: 0.30),
                    color.withValues(alpha: 0.02),
                  ],
                ),
              ),
            ),
          ],
        ),
        duration: AppMotion.duration(context, AppMotion.slow),
        curve: Curves.easeOutCubic,
      ),
    );
  }
}

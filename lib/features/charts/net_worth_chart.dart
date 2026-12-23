import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import 'area_line_chart.dart';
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
    final s = AppStrings.of(context);
    if (points.isEmpty) {
      return ChartEmpty(label: s.t('chart.emptyNoNetWorth'));
    }

    return AreaLineChart(
      height: height,
      values: [for (final p in points) p.netWorth],
      labels: [for (final p in points) p.label],
      tooltip: (i) {
        final p = points[i];
        return '${p.label}\n'
            '${s.t('chart.netWorth')} ${ksh(p.netWorth)}\n'
            '${s.t('chart.wallet')} ${ksh(p.wallet)}\n'
            '${s.t('chart.assets')} ${ksh(p.assets)}\n'
            '${s.t('chart.liabilities')} ${ksh(p.liabilities)}';
      },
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

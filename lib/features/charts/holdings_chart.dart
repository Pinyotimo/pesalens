import 'package:flutter/material.dart';

import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import 'chart_card.dart';
import 'chart_data.dart';
import 'donut_chart.dart';

/// NSE allocation donut plus a compact gain/loss list. Prices come from the
/// cached ticker book; holdings without a price are excluded by the repository
/// and reported through [unpricedCount].
class HoldingsChart extends StatelessWidget {
  const HoldingsChart({
    super.key,
    required this.holdings,
    this.size = 210,
  });

  final List<HoldingRow> holdings;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = AppStrings.of(context);
    final scheme = theme.colorScheme;
    if (holdings.isEmpty) {
      return ChartEmpty(label: s.t('chart.emptyNoNse'));
    }

    final slices = [
      for (final h in holdings) ChartCategory(h.symbol, h.value),
    ];
    final total = holdings.fold<double>(0, (s, h) => s + h.value);
    final pl = holdings.fold<double>(0, (s, h) => s + h.pl);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: SizedBox(
            width: size + 16,
            height: size + 16,
            child: Center(
              child: CategoryDonut(
                slices: slices,
                centerTitle: s.t('chart.nsePortfolio'),
                size: size,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          s.f('chart.totalSincePurchase', {
            'value': ksh(total),
            'pl': '${pl >= 0 ? '+' : '−'}${ksh(pl.abs())}'
          }),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < holdings.length; i++) ...[
          _HoldingRow(holdings[i], total),
          if (i < holdings.length - 1) const Divider(height: 1),
        ],
      ],
    );
  }
}

class _HoldingRow extends StatelessWidget {
  const _HoldingRow(this.holding, this.total);

  final HoldingRow holding;
  final double total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gain = holding.pl >= 0;
    final color = gain ? AppColors.income(context) : scheme.error;
    final share = total <= 0 ? 0.0 : holding.value / total * 100;
    final showName = holding.name.isNotEmpty && holding.name != holding.symbol;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            holding.symbol,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (showName) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              holding.name,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  ksh(holding.value),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: BarMeter(
                  value: holding.value,
                  max: total,
                  color: categoryColor(holding.symbol),
                  height: 6,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${share.toStringAsFixed(0)}%',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                gain
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  '${holding.pl >= 0 ? '+' : '−'}${ksh(holding.pl.abs())}'
                  ' (${_signed(holding.gainPercent)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _signed(double value) {
    final pct = value.toStringAsFixed(1);
    return value > 0
        ? '+$pct%'
        : value < 0
            ? '-$pct%'
            : '$pct%';
  }
}

/// NSE holdings card: allocation donut, gain/loss list and a detailed table.
class HoldingsChartCard extends StatelessWidget {
  const HoldingsChartCard({
    super.key,
    required this.holdings,
    this.unpricedCount = 0,
  });

  final List<HoldingRow> holdings;
  final int unpricedCount;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final totalValue = holdings.fold<double>(0, (sum, h) => sum + h.value);
    final totalCost = holdings.fold<double>(0, (sum, h) => sum + h.cost);
    final totalPl = holdings.fold<double>(0, (sum, h) => sum + h.pl);
    final rows = [
      for (final h in holdings)
        [
          h.symbol,
          h.name,
          _shares(h.shares),
          ksh(h.price),
          ksh(h.value),
          ksh(h.cost),
          '${h.pl >= 0 ? '+' : '−'}${ksh(h.pl.abs())}',
          _signed(h.gainPercent),
        ],
    ];
    final summary = holdings.isEmpty
        ? s.t('chart.holdingsSummary')
        : s.f('chart.holdingsSummaryData', {
            'value': ksh(totalValue),
            'pl': _signedPl(totalPl),
            'pct': (totalCost == 0 ? 0 : totalPl / totalCost * 100)
                .toStringAsFixed(1),
          });

    return ChartCard(
      title: s.t('chart.holdings'),
      subtitle: unpricedCount > 0
          ? s.f('chart.unpricedHoldings', {'n': '$unpricedCount'})
          : s.t('chart.holdingsSubtitle'),
      semanticsLabel: summary,
      chart: holdings.isEmpty
          ? ChartEmpty(label: s.t('chart.emptyNoNse'))
          : HoldingsChart(holdings: holdings),
      columns: [
        s.t('chart.symbol'),
        s.t('chart.name'),
        s.t('chart.shares'),
        s.t('chart.price'),
        s.t('chart.value'),
        s.t('chart.cost'),
        s.t('chart.gainLoss'),
        s.t('chart.gainLossPercent'),
      ],
      rows: rows,
    );
  }

  static String _shares(double value) => value == value.toInt()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);

  static String _signedPl(double value) =>
      '${value >= 0 ? '+' : '−'}${ksh(value.abs())}';

  static String _signed(double value) {
    final pct = value.toStringAsFixed(1);
    return value > 0
        ? '+$pct%'
        : value < 0
            ? '-$pct%'
            : '$pct%';
  }
}

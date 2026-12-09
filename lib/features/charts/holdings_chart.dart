import 'package:flutter/material.dart';

import '../../core/format.dart';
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
    final scheme = theme.colorScheme;
    if (holdings.isEmpty) {
      return const ChartEmpty(label: 'No NSE holdings yet');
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
                centerTitle: 'NSE portfolio',
                size: size,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Total ${ksh(total)} · '
          '${pl >= 0 ? '+' : '−'}${ksh(pl.abs())} since purchase',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < holdings.length; i++) ...[
          _HoldingRow(holdings[i]),
          if (i < holdings.length - 1) const Divider(height: 1),
        ],
      ],
    );
  }
}

class _HoldingRow extends StatelessWidget {
  const _HoldingRow(this.holding);

  final HoldingRow holding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gain = holding.pl >= 0;
    final color = gain ? AppColors.income(context) : scheme.error;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  holding.symbol,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  holding.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(ksh(holding.value), style: theme.textTheme.bodySmall),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${holding.pl >= 0 ? '+' : '−'}${ksh(holding.pl.abs())}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                _signed(holding.gainPercent),
                style: theme.textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _signed(double value) {
    final pct = value.toStringAsFixed(1);
    return value > 0 ? '+$pct%' : value < 0 ? '-$pct%' : '$pct%';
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
    final totalValue = holdings.fold<double>(0, (s, h) => s + h.value);
    final totalCost = holdings.fold<double>(0, (s, h) => s + h.cost);
    final totalPl = holdings.fold<double>(0, (s, h) => s + h.pl);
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
        ? 'No NSE holdings yet.'
        : 'NSE holdings. Total value ${ksh(totalValue)}, '
            'total gain/loss ${_signedPl(totalPl)} '
            '(${(totalCost == 0 ? 0 : totalPl / totalCost * 100).toStringAsFixed(1)}%).';

    return ChartCard(
      title: 'NSE holdings',
      subtitle: unpricedCount > 0
          ? '$unpricedCount holding(s) have no market price yet and are excluded'
          : 'Allocation and gain/loss at the latest market prices',
      semanticsLabel: summary,
      chart: holdings.isEmpty
          ? const ChartEmpty(label: 'No NSE holdings yet')
          : HoldingsChart(holdings: holdings),
      columns: const [
        'Symbol',
        'Name',
        'Shares',
        'Price',
        'Value',
        'Cost',
        'Gain/loss',
        'Gain/loss %',
      ],
      rows: rows,
    );
  }

  static String _shares(double value) =>
      value == value.toInt() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

  static String _signedPl(double value) =>
      '${value >= 0 ? '+' : '−'}${ksh(value.abs())}';

  static String _signed(double value) {
    final pct = value.toStringAsFixed(1);
    return value > 0 ? '+$pct%' : value < 0 ? '-$pct%' : '$pct%';
  }
}
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import 'chart_card.dart';
import 'chart_data.dart';

/// Top merchants as horizontal bars. Tapping a row inspects its share of
/// spending; colour is decorative because the label and amount are always
/// shown.
class MerchantsBars extends StatefulWidget {
  const MerchantsBars({
    super.key,
    required this.merchants,
    this.total,
    this.heightPerRow = 62,
  });

  final List<ChartMerchant> merchants;

  /// Total spending used for shares; defaults to the sum of the bars.
  final double? total;

  final double heightPerRow;

  @override
  State<MerchantsBars> createState() => _MerchantsBarsState();
}

class _MerchantsBarsState extends State<MerchantsBars> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (widget.merchants.isEmpty) {
      return const ChartEmpty(label: 'No spending in this period');
    }
    final total = widget.total ??
        widget.merchants.fold<double>(0, (sum, m) => sum + m.value);
    final max = widget.merchants.first.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < widget.merchants.length; i++)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _selected = i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${i + 1}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.merchants[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: _selected == i
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              ksh(widget.merchants[i].value),
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        BarMeter(
                          value: widget.merchants[i].value,
                          max: max,
                          color: AppColors.chart[i % AppColors.chart.length],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_selected != null && _selected! < widget.merchants.length) ...[
          const SizedBox(height: 4),
          Text(
            _inspector(widget.merchants[_selected!], total),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  String _inspector(ChartMerchant merchant, double total) {
    final share = total <= 0 ? 0 : merchant.value / total * 100;
    return '${merchant.name} is ${share.toStringAsFixed(1)}% of spending '
        'in this period (${ksh(merchant.value)}).';
  }
}

/// Top merchants card with tap-to-inspect and a complete table.
class MerchantsChartCard extends StatelessWidget {
  const MerchantsChartCard({
    super.key,
    required this.merchants,
    this.total,
  });

  final List<ChartMerchant> merchants;
  final double? total;

  @override
  Widget build(BuildContext context) {
    final sum = merchants.fold<double>(0, (s, m) => s + m.value);
    final grand = total ?? sum;
    final rows = [
      for (final m in merchants)
        [
          '${m.rank}',
          m.name,
          ksh(m.value),
          '${grand <= 0 ? 0 : (m.value / grand * 100).toStringAsFixed(1)}%',
        ],
    ];
    final summary = merchants.isEmpty
        ? 'No spending in this period.'
        : 'Top merchants. '
            '${merchants.map((m) => '${m.name} ${ksh(m.value)}').join('. ')}.';

    return ChartCard(
      title: 'Top payees',
      subtitle: 'Tap a bar to inspect its share',
      semanticsLabel: summary,
      chart: MerchantsBars(merchants: merchants, total: grand),
      columns: const ['#', 'Payee', 'Amount', 'Share'],
      rows: rows,
    );
  }
}

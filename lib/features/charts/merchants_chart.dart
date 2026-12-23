import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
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
    final s = AppStrings.of(context);
    final scheme = theme.colorScheme;
    if (widget.merchants.isEmpty) {
      return ChartEmpty(label: s.t('chart.emptyNoSpending'));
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
                              style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFamily: AppColors.numberFont(context)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        BarMeter(
                          value: widget.merchants[i].value,
                          max: max,
                          color: AppColors.series(context, 0),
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
            _inspector(widget.merchants[_selected!], total, s),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  String _inspector(
    ChartMerchant merchant,
    double total,
    AppStrings s,
  ) {
    final share = total <= 0 ? 0 : merchant.value / total * 100;
    return s.f('chart.merchantInspector', {
      'name': merchant.name,
      'share': share.toStringAsFixed(1),
      'amount': ksh(merchant.value),
    });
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
    final s = AppStrings.of(context);
    final sum = merchants.fold<double>(0, (sum, m) => sum + m.value);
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
        ? '${s.t('chart.emptyNoSpending')}.'
        : s.f('chart.merchantsSummary', {
            'items':
                merchants.map((m) => '${m.name} ${ksh(m.value)}').join('. '),
          });

    return ChartCard(
      title: s.t('chart.topPayees'),
      subtitle: s.t('chart.topPayeesSubtitle'),
      semanticsLabel: summary,
      chart: MerchantsBars(merchants: merchants, total: grand),
      columns: [
        s.t('chart.rank'),
        s.t('chart.payee'),
        s.t('chart.amount'),
        s.t('chart.share'),
      ],
      rows: rows,
    );
  }
}

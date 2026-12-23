import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import 'chart_card.dart';

/// Income, then what spending and fees take away, leaving savings. Drawn as
/// horizontal steps so every label and amount stays readable on a phone.
class WaterfallChartCard extends StatelessWidget {
  const WaterfallChartCard({
    super.key,
    required this.income,
    required this.expenses,
    required this.fees,
  });

  final double income;
  final double expenses;
  final double fees;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final savings = income - expenses - fees;
    final green = AppColors.income(context);
    final red = AppColors.expense(context);

    // (label, from, to, amount shown, colour)
    final steps = [
      (s.t('chart.income'), 0.0, income, income, green),
      (s.t('chart.spent'), income - expenses, income, -expenses, red),
      (
        s.t('chart.fees'),
        savings,
        income - expenses,
        -fees,
        AppColors.warning(context)
      ),
      (
        s.t(savings >= 0 ? 'chart.savings' : 'chart.shortfall'),
        savings < 0 ? savings : 0.0,
        savings < 0 ? 0.0 : savings,
        savings,
        savings >= 0 ? green : red
      ),
    ];
    final low = savings < 0 ? savings : 0.0;
    final span = income - low;
    final empty = income == 0 && expenses == 0 && fees == 0;
    String money(double v) => v < 0 ? '−${ksh(-v)}' : ksh(v);

    return ChartCard(
      title: s.t('chart.waterfall'),
      subtitle: s.t('chart.waterfallSubtitle'),
      semanticsLabel: steps.map((e) => '${e.$1} ${money(e.$4)}').join(', '),
      chart: empty
          ? ChartEmpty(label: s.t('chart.emptyNoData'))
          : Column(children: [
              for (final (label, from, to, amount, color) in steps) ...[
                Row(children: [
                  Expanded(
                      child: Text(label, style: theme.textTheme.bodySmall)),
                  // Compact on the chart; the data table has full amounts.
                  Text('${amount < 0 ? '−' : ''}KSh ${compact(amount.abs())}',
                      style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFamily: AppColors.numberFont(context))),
                ]),
                const SizedBox(height: 4),
                LayoutBuilder(builder: (context, c) {
                  final scale = span <= 0 ? 0.0 : c.maxWidth / span;
                  final width = ((to - from) * scale).clamp(2.0, c.maxWidth);
                  return Container(
                    height: 14,
                    alignment: Alignment.centerLeft,
                    padding: EdgeInsets.only(
                        left: ((from - low) * scale)
                            .clamp(0.0, c.maxWidth - width)),
                    child: Container(
                      width: width,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 10),
              ],
            ]),
      columns: [s.t('chart.period'), s.t('chart.net')],
      rows: empty
          ? const []
          : [
              for (final e in steps) [e.$1, money(e.$4)],
            ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// This month's spending against each category budget, with a tick showing how
/// far through the month today is.
class BudgetProgressCard extends StatelessWidget {
  const BudgetProgressCard({
    super.key,
    required this.budgets,
    required this.spent,
    this.now,
  });

  final Map<String, double> budgets;

  /// Spending by category for the current month.
  final Map<String, double> spent;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final at = now ?? DateTime.now();
    final elapsed = at.day / DateUtils.getDaysInMonth(at.year, at.month);
    final entries = budgets.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => ((spent[b.key] ?? 0) / b.value)
          .compareTo((spent[a.key] ?? 0) / a.value));

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('chart.budgetPace'), style: theme.textTheme.titleMedium),
          Text(
              s.t(entries.isEmpty
                  ? 'chart.budgetEmpty'
                  : 'chart.budgetPaceSubtitle'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          for (final e in entries) ...[
            const SizedBox(height: 14),
            _row(context, e.key, spent[e.key] ?? 0, e.value, elapsed),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String name, double used, double limit,
      double elapsed) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final ratio = used / limit;
    final over = used > limit;
    final color = over
        ? AppColors.expense(context)
        : ratio > elapsed
            ? AppColors.warning(context)
            : theme.colorScheme.primary;
    final status = over
        ? s.f('chart.budgetOver', {'amount': ksh(used - limit)})
        : s.f('chart.budgetLeft', {'amount': ksh(limit - used)});
    return Semantics(
      label: '$name: ${(ratio * 100).round()}%. $status',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (over) ...[
              Icon(Icons.warning_amber_rounded, size: 16, color: color),
              const SizedBox(width: 4),
            ],
            Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
            Text('${(ratio * 100).round()}%',
                style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFamily: AppColors.numberFont(context))),
          ]),
          const SizedBox(height: 4),
          Stack(children: [
            AnimatedBar(
                value: ratio.clamp(0.0, 1.0),
                color: color,
                height: 10,
                duration: AppMotion.slow),
            Positioned.fill(
              child: Align(
                alignment: Alignment(elapsed * 2 - 1, 0),
                child: Container(width: 2, color: theme.colorScheme.onSurface),
              ),
            ),
          ]),
          const SizedBox(height: 2),
          Text(status,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

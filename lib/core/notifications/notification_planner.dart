/// Pure scheduling/decision rules for notifications.
///
/// Nothing here touches the platform: the service turns these rules into
/// [NotificationRequest]s, and tests can call them with a fake clock.
library;

import 'notification_models.dart';

/// Thresholds, deliberately explicit rather than hidden in magic numbers.
abstract final class NotificationRules {
  /// Spend this share of a monthly limit before warning (80%).
  static const double budgetWarningRatio = 0.8;

  /// Alert when a quoted stock has moved this much percent in a day.
  static const double nseMovePercent = 5.0;

  /// NSE quotes older than this are not "current" and should not alert.
  static const Duration nseMaxAge = Duration(hours: 26);

  /// Time of day used for the scheduled weekly reminder and NSE nudge.
  static const Duration dailyReminderTime = Duration(hours: 9, minutes: 0);
}

abstract final class NotificationPlanner {
  /// Budget alerts for [usages], filtered by the enabled switches and sorted
  /// so the most severe (and then the largest overspend) comes first.
  static List<BudgetAlert> budgetAlerts(
    List<BudgetUsage> usages, {
    required bool budget80,
    required bool budget100,
    required DateTime now,
  }) {
    final alerts = <BudgetAlert>[];
    for (final usage in usages) {
      if (usage.limit <= 0) continue;
      final ratio = usage.spent / usage.limit;

      if (ratio >= 1.0) {
        // Over budget: one clear alert, not an 80% and a 100% pair.
        if (budget100) {
          alerts.add(BudgetAlert(usage: usage, thresholdPercent: 100));
        }
        continue;
      }
      if (ratio >= NotificationRules.budgetWarningRatio && budget80) {
        alerts.add(BudgetAlert(usage: usage, thresholdPercent: 80));
      }
    }

    alerts.sort((a, b) {
      final severity = b.thresholdPercent.compareTo(a.thresholdPercent);
      if (severity != 0) return severity;
      final byUsage = b.usage.fraction.compareTo(a.usage.fraction);
      if (byUsage != 0) return byUsage;
      return a.usage.category.compareTo(b.usage.category);
    });
    return alerts;
  }

  /// NSE alerts for stale-safe quotes: a move of at least [movePercent]
  /// percent, or any positive dividend yield. One alert per stock per day is
  /// enforced by [NseAlert.dedupeKey], not here.
  static List<NseAlert> nseAlerts(
    List<NseWatchItem> items, {
    required DateTime now,
    double movePercent = NotificationRules.nseMovePercent,
  }) {
    final alerts = <NseAlert>[];
    for (final item in items) {
      if (now.difference(item.updatedAt) > NotificationRules.nseMaxAge) {
        continue;
      }
      final move = item.changePercent.abs();
      final hasMove = move >= movePercent;
      final hasDividend = item.dividendYield > 0;
      if (!hasMove && !hasDividend) continue;

      final moveText = '${item.changePercent >= 0 ? '+' : ''}'
          '${item.changePercent.toStringAsFixed(2)}%';
      final parts = <String>[];
      if (hasMove) parts.add('price $moveText');
      if (hasDividend) {
        parts.add('dividend yield ${item.dividendYield.toStringAsFixed(2)}%');
      }
      alerts.add(NseAlert(
        symbol: item.symbol,
        title: 'NSE ${item.symbol}: ${hasMove ? 'move' : 'dividend'}',
        body: '${item.name} is KSh ${item.price.toStringAsFixed(2)} '
            '(${parts.join('; ')}).',
      ));
    }

    alerts.sort((a, b) {
      final bySymbol = a.symbol.compareTo(b.symbol);
      return bySymbol;
    });
    return alerts;
  }

  /// Totals for a week-to-date slice. Transfers and drains are excluded: they
  /// are not spending or income.
  static SpendingSummary summarize(List<SpendingEntry> entries) {
    var income = 0.0;
    var expenses = 0.0;
    var count = 0;
    final byCategory = <String, double>{};
    for (final entry in entries) {
      switch (entry.bucket) {
        case 'Income':
          income += entry.amount;
          count++;
        case 'Expense':
          expenses += entry.amount;
          count++;
          byCategory[entry.category] =
              (byCategory[entry.category] ?? 0) + entry.amount;
        default:
          break;
      }
    }
    final top = byCategory.entries.isEmpty
        ? null
        : byCategory.entries
            .reduce(
              (a, b) => a.value >= b.value ? a : b,
            )
            .key;
    return SpendingSummary(
      income: income,
      expenses: expenses,
      count: count,
      topCategory: top,
    );
  }

  static String weeklyBody(SpendingSummary summary) {
    final parts = <String>['Spent ${_money(summary.expenses)}'];
    if (summary.income != 0) parts.add('earned ${_money(summary.income)}');
    if (summary.topCategory != null) {
      parts.add('top category ${summary.topCategory}');
    }
    parts.add('${summary.count} transaction'
        '${summary.count == 1 ? '' : 's'}');
    return parts.join(' · ');
  }

  static String weeklyTitle() => 'Weekly spending summary';
}

String _money(double value) {
  final rounded = value.round();
  final digits = rounded.abs().toString().padLeft(3, '0');
  final groups = <String>[];
  var rest = digits;
  while (rest.length > 3) {
    groups.insert(0, rest.substring(rest.length - 3));
    rest = rest.substring(0, rest.length - 3);
  }
  groups.insert(0, rest);
  return 'KSh ${value < 0 ? '-' : ''}${groups.join(',')}';
}

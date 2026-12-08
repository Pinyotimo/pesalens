// Budget arithmetic, kept free of widgets so the thresholds and the
// "days left" figure can be unit-tested.

/// Share of a monthly limit that has been spent. A missing or non-positive
/// limit reports 0 instead of dividing by zero.
double budgetRatio(double spent, double limit) =>
    limit <= 0 ? 0.0 : spent / limit;

/// True once the limit is reached or exceeded.
bool isOverBudget(double ratio) => ratio >= 1.0;

/// True in the warning band just below the limit (80% by default).
bool isNearBudgetLimit(double ratio, {double threshold = 0.8}) =>
    ratio >= threshold && ratio < 1.0;

/// Days left in [month] including today, or 0 when [month] is not the current
/// month (so past/future months never suggest a daily allowance).
int daysLeftInMonth(DateTime month, {DateTime? now}) {
  final n = now ?? DateTime.now();
  if (month.year != n.year || month.month != n.month) return 0;
  final lastDay = DateTime(n.year, n.month + 1, 0).day;
  return lastDay - n.day + 1;
}

/// Totals for a set of category limits and spending. Returns
/// [unbudgeted] spending separately so callers can list what has no limit.
({double limit, double spent, double left, double unbudgeted}) budgetTotals(
  Map<String, double> limits,
  Map<String, double> spent,
) {
  var limitTotal = 0.0;
  var spentTotal = 0.0;
  for (final entry in limits.entries) {
    limitTotal += entry.value;
    spentTotal += spent[entry.key] ?? 0;
  }
  var unbudgeted = 0.0;
  for (final entry in spent.entries) {
    if (!limits.containsKey(entry.key)) unbudgeted += entry.value;
  }
  return (
    limit: limitTotal,
    spent: spentTotal,
    left: limitTotal - spentTotal,
    unbudgeted: unbudgeted,
  );
}

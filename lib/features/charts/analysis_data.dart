import 'package:flutter/foundation.dart';

import '../../core/bucket.dart';
import '../../data/database.dart';

/// Direction of a change between two periods. Shown as an arrow AND text so
/// the meaning never depends on colour alone.
enum Trend { up, down, flat, fresh }

/// Change in one category (or total) between the previous and current month.
@immutable
class CategoryDelta {
  const CategoryDelta(this.name, this.current, this.previous);

  final String name;
  final double current;
  final double previous;

  double get delta => current - previous;

  /// Percentage change, or null when there was nothing last month.
  double? get percent => previous <= 0 ? null : delta / previous * 100;

  Trend get trend {
    if (previous <= 0 && current > 0) return Trend.fresh;
    if (delta.abs() < 0.5) return Trend.flat;
    return delta > 0 ? Trend.up : Trend.down;
  }
}

/// One calendar month's totals.
@immutable
class MonthSummary {
  const MonthSummary({
    required this.month,
    required this.income,
    required this.expenses,
    required this.fees,
    required this.spendByCategory,
    required this.incomeByCategory,
    required this.feeByType,
    required this.feeCountByType,
  });

  /// First day of the month.
  final DateTime month;
  final double income;
  final double expenses;
  final double fees;
  final Map<String, double> spendByCategory;
  final Map<String, double> incomeByCategory;

  /// Fees grouped by stored transaction type ('sent', 'withdraw', ...).
  final Map<String, double> feeByType;
  final Map<String, int> feeCountByType;

  double get net => income - expenses - fees;
}

/// Per-month series for one category, oldest first.
@immutable
class CategorySeries {
  const CategorySeries(this.name, this.values);

  final String name;
  final List<double> values;

  double get total => values.fold<double>(0, (a, b) => a + b);
}

/// What kind of M-Pesa fee-saving hint applies.
enum FeeHintKind { none, fuliza, withdrawals, smallTransfers, general }

@immutable
class FeeAnalysis {
  const FeeAnalysis({
    required this.fees,
    required this.spend,
    required this.previousFees,
    required this.hint,
    required this.hintCount,
    required this.hintAmount,
  });

  final double fees;
  final double spend;
  final double previousFees;
  final FeeHintKind hint;

  /// Transactions behind the hint (e.g. number of withdrawals with fees).
  final int hintCount;

  /// Fees attributable to the hint's transaction type.
  final double hintAmount;

  /// Fees as a percentage of spending (0 when nothing was spent).
  double get percentOfSpend => spend <= 0 ? 0 : fees / spend * 100;

  CategoryDelta get change => CategoryDelta('fees', fees, previousFees);
}

/// Month-end forecast for the current month.
@immutable
class SpendProjection {
  const SpendProjection({
    required this.daysElapsed,
    required this.daysInMonth,
    required this.spentSoFar,
    required this.averageDaily,
    required this.projected,
    required this.budget,
  });

  final int daysElapsed;
  final int daysInMonth;
  final double spentSoFar;
  final double averageDaily;
  final double projected;

  /// Sum of monthly category budgets; 0 when none are set.
  final double budget;

  bool get hasBudget => budget > 0;
  double get overBy => hasBudget ? projected - budget : 0;
  bool get overBudget => hasBudget && projected > budget;
  int get daysLeft => daysInMonth - daysElapsed;
}

@immutable
class AnalysisData {
  const AnalysisData({
    required this.months,
    required this.spendDeltas,
    required this.incomeDeltas,
    required this.totalSpend,
    required this.totalIncome,
    required this.trends,
    required this.savingsRate,
    required this.previousSavingsRate,
    required this.projection,
    required this.movers,
    required this.fees,
  });

  /// Oldest first; the last entry is the current month.
  final List<MonthSummary> months;

  /// Sorted by current spend, largest first (includes categories that dropped
  /// to zero this month).
  final List<CategoryDelta> spendDeltas;
  final List<CategoryDelta> incomeDeltas;
  final CategoryDelta totalSpend;
  final CategoryDelta totalIncome;

  /// Top categories by spend over the window, one value per month.
  final List<CategorySeries> trends;

  /// (income - expenses - fees) / income as a percentage; null without income.
  final double? savingsRate;
  final double? previousSavingsRate;
  final SpendProjection projection;

  /// Spending categories with the biggest absolute change, largest first.
  final List<CategoryDelta> movers;
  final FeeAnalysis fees;

  /// Every spending category with its per-month spend, largest total first.
  /// Column sums equal each month's [MonthSummary.expenses].
  List<CategorySeries> get categoryMatrix {
    final names = <String, double>{};
    for (final m in months) {
      m.spendByCategory.forEach((k, v) => names[k] = (names[k] ?? 0) + v);
    }
    final order = names.keys.toList()
      ..sort((a, b) => names[b]!.compareTo(names[a]!));
    return [
      for (final n in order)
        CategorySeries(n, [for (final m in months) m.spendByCategory[n] ?? 0]),
    ];
  }

  MonthSummary get current => months.last;
  MonthSummary get previous => months[months.length - 2];

  bool get isEmpty => months.every((m) => m.income == 0 && m.expenses == 0);
}

DateTime _monthStart(DateTime d) => DateTime(d.year, d.month);

int daysInMonthOf(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

/// First day of the oldest month needed for [monthCount] months ending [now].
DateTime analysisWindowStart(DateTime now, {int monthCount = 6}) =>
    DateTime(now.year, now.month - (monthCount - 1));

/// Builds the analysis from raw rows. Pure: no database, clock or widgets.
///
/// Counting rules (same as reports and charts): only the Expense bucket is
/// spending and only the Income bucket is income; Transfer (own-account moves,
/// cash deposits) and Drain (Fuliza principal) are excluded from both. Fees,
/// including Fuliza interest, are never part of spending or category totals:
/// they are always reported separately (and subtracted for net/savings rate).
///
/// [rows] may span more than the window; anything outside it is ignored.
AnalysisData buildAnalysis({
  required List<TxRow> rows,
  required DateTime now,
  int monthCount = 6,
  double monthlyBudget = 0,
  int trendCategories = 4,
  int moverCount = 3,
}) {
  final count = monthCount < 2 ? 2 : monthCount;
  final starts = [
    for (var i = count - 1; i >= 0; i--) DateTime(now.year, now.month - i),
  ];
  final spend = [for (var _ in starts) <String, double>{}];
  final inc = [for (var _ in starts) <String, double>{}];
  final feeByType = [for (var _ in starts) <String, double>{}];
  final feeCount = [for (var _ in starts) <String, int>{}];
  final fees = List<double>.filled(count, 0);

  for (final r in rows) {
    final m = _monthStart(r.timestamp);
    final i = starts.indexWhere((s) => s == m);
    if (i < 0) continue;
    fees[i] += r.fee;
    if (r.fee > 0) {
      feeByType[i][r.type] = (feeByType[i][r.type] ?? 0) + r.fee;
      feeCount[i][r.type] = (feeCount[i][r.type] ?? 0) + 1;
    }
    final isExpense = r.bucket.toLowerCase() == Bucket.expense.toLowerCase();
    final isIncome = r.bucket.toLowerCase() == Bucket.income.toLowerCase();
    if (isExpense) {
      spend[i][r.category] = (spend[i][r.category] ?? 0) + r.amount;
    } else if (isIncome) {
      inc[i][r.category] = (inc[i][r.category] ?? 0) + r.amount;
    }
  }

  double sum(Map<String, double> m) =>
      m.values.fold<double>(0, (a, b) => a + b);

  final months = [
    for (var i = 0; i < count; i++)
      MonthSummary(
        month: starts[i],
        income: sum(inc[i]),
        expenses: sum(spend[i]),
        fees: fees[i],
        spendByCategory: spend[i],
        incomeByCategory: inc[i],
        feeByType: feeByType[i],
        feeCountByType: feeCount[i],
      ),
  ];
  final cur = months.last;
  final prev = months[count - 2];

  List<CategoryDelta> deltas(Map<String, double> a, Map<String, double> b) {
    final names = {...a.keys, ...b.keys};
    final list = [
      for (final n in names) CategoryDelta(n, a[n] ?? 0, b[n] ?? 0),
    ]..sort((x, y) {
        final c = y.current.compareTo(x.current);
        return c != 0 ? c : y.previous.compareTo(x.previous);
      });
    return list;
  }

  final spendDeltas = deltas(cur.spendByCategory, prev.spendByCategory);
  final incomeDeltas = deltas(cur.incomeByCategory, prev.incomeByCategory);

  // Category trends: top N by total over the window.
  final totals = <String, double>{};
  for (final m in months) {
    m.spendByCategory.forEach((k, v) => totals[k] = (totals[k] ?? 0) + v);
  }
  final topNames = (totals.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value)))
      .take(trendCategories)
      .map((e) => e.key)
      .toList();
  final trends = [
    for (final n in topNames)
      CategorySeries(n, [for (final m in months) m.spendByCategory[n] ?? 0]),
  ];

  double? rate(MonthSummary m) =>
      m.income <= 0 ? null : (m.income - m.expenses - m.fees) / m.income * 100;

  // Projection for the current month.
  final dim = daysInMonthOf(now);
  final elapsed = now.day.clamp(1, dim);
  final avg = cur.expenses / elapsed;
  final projection = SpendProjection(
    daysElapsed: elapsed,
    daysInMonth: dim,
    spentSoFar: cur.expenses,
    averageDaily: avg,
    projected: avg * dim,
    budget: monthlyBudget,
  );

  final movers = (spendDeltas.where((d) => d.delta.abs() >= 0.5).toList()
        ..sort((a, b) => b.delta.abs().compareTo(a.delta.abs())))
      .take(moverCount)
      .toList();

  return AnalysisData(
    months: months,
    spendDeltas: spendDeltas,
    incomeDeltas: incomeDeltas,
    totalSpend: CategoryDelta('spend', cur.expenses, prev.expenses),
    totalIncome: CategoryDelta('income', cur.income, prev.income),
    trends: trends,
    savingsRate: rate(cur),
    previousSavingsRate: rate(prev),
    projection: projection,
    movers: movers,
    fees: _feeAnalysis(cur, prev),
  );
}

FeeAnalysis _feeAnalysis(MonthSummary cur, MonthSummary prev) {
  var kind = FeeHintKind.none;
  var count = 0;
  var amount = 0.0;
  if (cur.fees > 0) {
    final fuliza = cur.feeByType['fuliza'] ?? 0;
    final withdraw = cur.feeByType['withdraw'] ?? 0;
    final sent = cur.feeByType['sent'] ?? 0;
    final sentCount = cur.feeCountByType['sent'] ?? 0;
    if (fuliza >= cur.fees * 0.3) {
      kind = FeeHintKind.fuliza;
      count = cur.feeCountByType['fuliza'] ?? 0;
      amount = fuliza;
    } else if (withdraw >= cur.fees * 0.3) {
      kind = FeeHintKind.withdrawals;
      count = cur.feeCountByType['withdraw'] ?? 0;
      amount = withdraw;
    } else if (sentCount >= 5 && sent >= cur.fees * 0.3) {
      kind = FeeHintKind.smallTransfers;
      count = sentCount;
      amount = sent;
    } else {
      kind = FeeHintKind.general;
    }
  }
  return FeeAnalysis(
    fees: cur.fees,
    spend: cur.expenses,
    previousFees: prev.fees,
    hint: kind,
    hintCount: count,
    hintAmount: amount,
  );
}

/// One category's history for the drill-down screen.
@immutable
class CategoryDrill {
  const CategoryDrill({
    required this.category,
    required this.months,
    required this.spend,
    required this.fees,
    required this.transactions,
  });

  final String category;

  /// First day of each month, oldest first.
  final List<DateTime> months;

  /// Spending per month (expense bucket only).
  final List<double> spend;

  /// Fees charged on this category's spending transactions, per month.
  final List<double> fees;

  /// This category's spending transactions in the window, newest first.
  final List<TxRow> transactions;

  double get total => spend.fold<double>(0, (a, b) => a + b);
  double get currentSpend => spend.last;
  double get previousSpend => spend[spend.length - 2];
  CategoryDelta get change =>
      CategoryDelta(category, currentSpend, previousSpend);
}

/// Pure drill-down for [category] over [monthCount] months ending [now].
/// Uses the same bucket rules as [buildAnalysis], so per-category figures add
/// up to the analysis totals.
CategoryDrill buildCategoryDrill({
  required List<TxRow> rows,
  required String category,
  required DateTime now,
  int monthCount = 6,
}) {
  final count = monthCount < 2 ? 2 : monthCount;
  final starts = [
    for (var i = count - 1; i >= 0; i--) DateTime(now.year, now.month - i),
  ];
  final spend = List<double>.filled(count, 0);
  final fees = List<double>.filled(count, 0);
  final txs = <TxRow>[];
  for (final r in rows) {
    if (r.category != category) continue;
    if (r.bucket.toLowerCase() != Bucket.expense.toLowerCase()) continue;
    final i = starts.indexOf(_monthStart(r.timestamp));
    if (i < 0) continue;
    spend[i] += r.amount;
    fees[i] += r.fee;
    txs.add(r);
  }
  txs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return CategoryDrill(
    category: category,
    months: starts,
    spend: spend,
    fees: fees,
    transactions: txs,
  );
}

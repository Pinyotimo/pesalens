import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../core/bucket.dart';
import '../../data/database.dart';
import 'chart_range.dart';

/// One expense category in a chart.
@immutable
class ChartCategory {
  const ChartCategory(this.name, this.value, {this.grouped = false});

  final String name;
  final double value;

  /// True for the synthetic "Other" slice that merges small categories.
  final bool grouped;
}

/// Caps a category list at [maxSlices] for a readable donut/legend.
///
/// Sorts largest first, drops non-positive values, keeps the top
/// `maxSlices - 1` and merges everything else (plus any real category called
/// 'Other') into one grouped slice labelled [otherLabel]. The sum of the
/// result always equals the sum of the positive inputs, so slices, legend
/// and table reconcile with total spend. The merged slice is always last.
List<ChartCategory> groupSmallCategories(
  List<ChartCategory> categories,
  String otherLabel, {
  int maxSlices = 7,
}) {
  final positive = categories.where((c) => c.value > 0).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final named = positive.where((c) => c.name != 'Other' && !c.grouped).toList();
  final rest = positive.where((c) => c.name == 'Other' || c.grouped).toList();
  final keep = maxSlices - 1;
  final head =
      named.length > maxSlices || rest.isNotEmpty && named.length > keep
          ? named.take(keep).toList()
          : named;
  final merged = [...named.skip(head.length), ...rest]
      .fold<double>(0, (a, c) => a + c.value);
  return [
    ...head,
    if (merged > 0) ChartCategory(otherLabel, merged, grouped: true),
  ];
}

/// One merchant / payee bar.
@immutable
class ChartMerchant {
  const ChartMerchant(this.name, this.value, this.rank);

  final String name;
  final double value;

  /// 1-based rank, useful for accessibility labels and table rows.
  final int rank;
}

/// One point on a period axis (a day, week, month or custom bucket).
@immutable
class ChartBucket {
  const ChartBucket({
    required this.label,
    required this.start,
    required this.end,
    required this.days,
    required this.income,
    required this.expenses,
    required this.fees,
    required this.count,
    required this.budget,
  });

  final String label;
  final DateTime start;
  final DateTime end;
  final int days;

  final double income;
  final double expenses;
  final double fees;

  /// Transactions in the bucket (all types, for count/context only).
  final int count;

  /// Prorated monthly budget allowance for this bucket, or 0 when no budget.
  final double budget;

  double get net => income - expenses - fees;
}

/// Everything the report charts need for one window, including the previous
/// window used for the delta. Built from rows so it is easy to unit-test.
@immutable
class ChartData {
  const ChartData({
    required this.window,
    required this.buckets,
    required this.categories,
    required this.merchants,
    required this.income,
    required this.expenses,
    required this.fees,
    required this.count,
    required this.previousIncome,
    required this.previousExpenses,
    required this.monthlyBudget,
    this.previousFees = 0,
  });

  final ChartRangeWindow window;
  final List<ChartBucket> buckets;
  final List<ChartCategory> categories;
  final List<ChartMerchant> merchants;

  final double income;
  final double expenses;
  final double fees;
  final int count;

  final double previousIncome;
  final double previousExpenses;

  /// Fees in the previous window, so net is comparable like-for-like.
  final double previousFees;

  /// Sum of all monthly category budgets (0 when none are set).
  final double monthlyBudget;

  double get net => income - expenses - fees;
  double get previousNet => previousIncome - previousExpenses - previousFees;
  double get netDelta => net - previousNet;

  bool get hasBudget => monthlyBudget > 0;

  bool get hasSpending => expenses > 0;

  /// Categories sorted largest first, already capped by the caller-free model.
  List<ChartCategory> get topCategories =>
      categories.length <= 8 ? categories : categories.sublist(0, 8);

  @override
  String toString() => 'ChartData(${window.label}, income=$income, '
      'expenses=$expenses, fees=$fees, buckets=${buckets.length})';
}

class _Segment {
  const _Segment(this.start, this.end, this.days);
  final DateTime start;
  final DateTime end;
  final int days;
}

class _BucketAcc {
  _BucketAcc(this.label, this.start, this.end, this.days, this.budget);
  final String label;
  final DateTime start;
  final DateTime end;
  final int days;
  final double budget;
  double income = 0;
  double expenses = 0;
  double fees = 0;
  int count = 0;
}

/// Builds [ChartData] from raw rows, splitting them into buckets for the
/// window's granularity and aggregating categories/merchants.
ChartData buildChartData({
  required ChartRangeWindow window,
  required List<TxRow> rows,
  required List<TxRow> previousRows,
  double monthlyBudget = 0,
}) {
  final segments = _segments(window);
  final buckets = <_BucketAcc>[
    for (final s in segments)
      _BucketAcc(
        _labelFor(s, window),
        s.start,
        s.end,
        s.days,
        monthlyBudget * s.days / _daysInMonth(s.start),
      ),
  ];

  for (final t in rows) {
    final index = _indexFor(t.timestamp, segments);
    if (index < 0) continue;
    final b = buckets[index];
    b.fees += t.fee;
    b.count += 1;
    if (t.bucket == Bucket.income) {
      b.income += t.amount;
    } else if (t.bucket == Bucket.expense) {
      b.expenses += t.amount;
    }
  }

  final income = <double>[];
  final expenses = <double>[];
  final fees = <double>[];
  var count = 0;
  final byCategory = <String, double>{};
  final payeeAmounts = <String, double>{};
  final payeeNames = <String, String>{};

  for (final t in rows) {
    count += 1;
    fees.add(t.fee);
    if (t.bucket == Bucket.income) {
      income.add(t.amount);
    } else if (t.bucket == Bucket.expense) {
      expenses.add(t.amount);
      byCategory[t.category] = (byCategory[t.category] ?? 0) + t.amount;
      final raw = t.counterparty?.trim();
      if (raw != null && raw.isNotEmpty) {
        final key = normalizePayee(raw);
        if (key.isNotEmpty) {
          payeeAmounts[key] = (payeeAmounts[key] ?? 0) + t.amount;
          payeeNames[key] ??= raw;
        }
      }
    }
  }

  final sortedCategories = byCategory.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final sortedPayees = payeeAmounts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  final merchants = [
    for (var i = 0; i < sortedPayees.length && i < 6; i++)
      ChartMerchant(payeeNames[sortedPayees[i].key] ?? sortedPayees[i].key,
          sortedPayees[i].value, i + 1),
  ];

  final (income: prevIncome, expenses: prevExpenses) = _totals(previousRows);
  final prevFees = previousRows.fold<double>(0, (a, t) => a + t.fee);

  return ChartData(
    window: window,
    buckets: [
      for (final b in buckets)
        ChartBucket(
          label: b.label,
          start: b.start,
          end: b.end,
          days: b.days,
          income: b.income,
          expenses: b.expenses,
          fees: b.fees,
          count: b.count,
          budget: b.budget,
        ),
    ],
    categories: [
      for (final e in sortedCategories) ChartCategory(e.key, e.value),
    ],
    merchants: merchants,
    income: income.fold<double>(0, (a, b) => a + b),
    expenses: expenses.fold<double>(0, (a, b) => a + b),
    fees: fees.fold<double>(0, (a, b) => a + b),
    count: count,
    previousIncome: prevIncome,
    previousExpenses: prevExpenses,
    previousFees: prevFees,
    monthlyBudget: monthlyBudget,
  );
}

/// Rows carrying an M-Pesa wallet balance, oldest first.
List<TxRow> walletRows(Iterable<TxRow> rows) =>
    rows.where((t) => t.balance != null && t.source != 'bank').toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

/// Convenience wrapper around the database used by the reports screen.
class ChartRepository {
  const ChartRepository({required this.db, this.budgets = const {}});

  final AppDb db;
  final Map<String, double> budgets;

  double get monthlyBudget => budgets.values.fold<double>(0, (a, b) => a + b);

  Future<ChartData> load(ChartRangeWindow window) async {
    final rows = await db.between(
        window.start, window.end.subtract(const Duration(milliseconds: 1)));
    final previous = window.previous;
    final oldRows = await db.between(
        previous.start, previous.end.subtract(const Duration(milliseconds: 1)));
    return buildChartData(
      window: window,
      rows: rows,
      previousRows: oldRows,
      monthlyBudget: monthlyBudget,
    );
  }
}

/// Assets, holdings and wallet balance, plus net worth derived from the
/// wallet balances inside [window]. Historical points use today's asset and
/// holding values, so the area shows wallet movement with holdings held
/// constant (there is no asset history table by design).
class WealthRepository {
  const WealthRepository(this.db);

  final AppDb db;

  Future<WealthData> load(
      ChartRangeWindow window, Map<String, double> budgets) async {
    final assets = await db.assetList();
    final holdingValues = await db.holdingsWithPrices();
    final tickers = await db.tickers();
    final names = {for (final t in tickers) t.symbol: t.name ?? t.symbol};

    final holdings = <HoldingRow>[];
    var unpriced = 0;
    for (final h in holdingValues) {
      if (h.price <= 0) {
        unpriced += 1;
        continue;
      }
      final value = h.shares * h.price;
      final cost = h.shares * h.avgBuyPrice;
      holdings.add(HoldingRow(
        symbol: h.symbol,
        name: names[h.symbol] ?? h.symbol,
        shares: h.shares,
        price: h.price,
        value: value,
        cost: cost,
        pl: value - cost,
      ));
    }

    final wallet = (await db.latestBalance())?.balance ?? 0;
    final assetValue = assets
        .where((a) => !a.isLiability)
        .fold<double>(0, (s, a) => s + a.value);
    final liabilityValue = assets
        .where((a) => a.isLiability)
        .fold<double>(0, (s, a) => s + a.value);
    final portfolio = holdings.fold<double>(0, (s, h) => s + h.value);

    final rows = await db.between(
        window.start, window.end.subtract(const Duration(milliseconds: 1)));
    final byDay = <DateTime, double>{};
    for (final t in walletRows(rows)) {
      final at = t.timestamp;
      byDay[DateTime(at.year, at.month, at.day)] = t.balance!;
    }
    final history = <NetWorthPoint>[
      for (final e in byDay.entries)
        NetWorthPoint(
          label: DateFormat('d MMM').format(e.key),
          wallet: e.value,
          assets: assetValue + portfolio,
          liabilities: liabilityValue,
        ),
    ];

    if (history.isEmpty) {
      if (wallet != 0 ||
          assetValue != 0 ||
          liabilityValue != 0 ||
          portfolio != 0) {
        history.add(NetWorthPoint(
          label: 'Now',
          wallet: wallet,
          assets: assetValue + portfolio,
          liabilities: liabilityValue,
        ));
      }
    }

    return WealthData(
      assets: assets,
      holdings: holdings,
      unpricedHoldings: unpriced,
      walletBalance: wallet,
      netWorth: wallet + assetValue + portfolio - liabilityValue,
      history: history,
      monthlyBudget: budgets.values.fold<double>(0, (a, b) => a + b),
    );
  }
}

@immutable
class HoldingRow {
  const HoldingRow({
    required this.symbol,
    required this.name,
    required this.shares,
    required this.price,
    required this.value,
    required this.cost,
    required this.pl,
  });

  final String symbol;
  final String name;
  final double shares;
  final double price;
  final double value;
  final double cost;
  final double pl;

  double get gainPercent => cost == 0 ? 0 : pl / cost * 100;
}

@immutable
class WealthData {
  const WealthData({
    required this.assets,
    required this.holdings,
    required this.unpricedHoldings,
    required this.walletBalance,
    required this.netWorth,
    required this.history,
    required this.monthlyBudget,
  });

  final List<Asset> assets;
  final List<HoldingRow> holdings;
  final int unpricedHoldings;
  final double walletBalance;
  final double netWorth;
  final List<NetWorthPoint> history;
  final double monthlyBudget;

  double get assetValue => assets
      .where((a) => !a.isLiability)
      .fold<double>(0, (s, a) => s + a.value);

  double get liabilityValue =>
      assets.where((a) => a.isLiability).fold<double>(0, (s, a) => s + a.value);

  bool get hasHoldings => holdings.isNotEmpty;

  bool get isEmpty =>
      history.isEmpty && !hasHoldings && assetValue == 0 && liabilityValue == 0;
}

@immutable
class NetWorthPoint {
  const NetWorthPoint({
    required this.label,
    required this.wallet,
    required this.assets,
    required this.liabilities,
  });

  final String label;
  final double wallet;
  final double assets;
  final double liabilities;

  double get netWorth => wallet + assets - liabilities;
}

List<_Segment> _segments(ChartRangeWindow window) {
  final segments = <_Segment>[];
  var cursor = window.start;

  bool daily() =>
      window.kind == ChartRange.week ||
      window.kind == ChartRange.month ||
      (window.kind == ChartRange.custom && window.dayCount <= 92);

  if (daily()) {
    while (cursor.isBefore(window.end)) {
      final end = cursor.add(const Duration(days: 1));
      segments.add(_Segment(cursor, end, 1));
      cursor = end;
    }
    return segments;
  }

  while (cursor.isBefore(window.end)) {
    final monthStart = DateTime(cursor.year, cursor.month, 1);
    final monthEnd = DateTime(monthStart.year, monthStart.month + 1, 1);
    final start = monthStart.isBefore(window.start) ? window.start : monthStart;
    final end = monthEnd.isAfter(window.end) ? window.end : monthEnd;
    if (end.isAfter(start)) {
      segments.add(_Segment(start, end, end.difference(start).inDays));
    }
    cursor = monthEnd;
  }
  return segments;
}

String _labelFor(_Segment segment, ChartRangeWindow window) {
  if (window.kind == ChartRange.week) {
    return DateFormat('EEE').format(segment.start);
  }
  if (window.kind == ChartRange.month) {
    return DateFormat('d').format(segment.start);
  }
  if (window.kind == ChartRange.all) {
    return DateFormat('MMM yy').format(segment.start);
  }
  if (window.kind == ChartRange.custom && window.dayCount <= 92) {
    return DateFormat('d MMM').format(segment.start);
  }
  return DateFormat('MMM').format(segment.start);
}

int _indexFor(DateTime at, List<_Segment> segments) {
  for (var i = 0; i < segments.length; i++) {
    if (at.isBefore(segments[i].end)) return i;
  }
  return -1;
}

int _daysInMonth(DateTime at) => DateTime(at.year, at.month + 1, 0).day;

({double income, double expenses}) _totals(List<TxRow> rows) {
  var income = 0.0;
  var expenses = 0.0;
  for (final t in rows) {
    if (t.bucket == Bucket.income) {
      income += t.amount;
    } else if (t.bucket == Bucket.expense) {
      expenses += t.amount;
    }
  }
  return (income: income, expenses: expenses);
}

/// Formatting helper for chart axis labels.
String chartAxisValue(double value) =>
    NumberFormat('#,##0').format(value.round());

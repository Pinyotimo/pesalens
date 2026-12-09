import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../core/bucket.dart';
import '../../core/format.dart';
import '../../data/database.dart';
import '../budget/budget_math.dart';
import '../fees/fees_model.dart';
import '../reports/report_service.dart';
import 'insight_models.dart';

/// Tunables for the local rules. Defaults are deliberately conservative so a
/// single unusual payment does not flood the screen; tests can tighten them.
class InsightLimits {
  final double unusualMultiplier;
  final double unusualMinimum;
  final double largeMultiplier;
  final double largeMinimum;
  final int historyDays;
  final double minSubscriptionAmount;
  final int maxOverspending;
  final int maxUnusual;
  final int maxSubscriptions;
  final int maxFeeTips;

  const InsightLimits({
    this.unusualMultiplier = 3.0,
    this.unusualMinimum = 1000,
    this.largeMultiplier = 5.0,
    this.largeMinimum = 5000,
    this.historyDays = 120,
    this.minSubscriptionAmount = 50,
    this.maxOverspending = 3,
    this.maxUnusual = 3,
    this.maxSubscriptions = 3,
    this.maxFeeTips = 2,
  });
}

/// Everything the screen needs after a computation, including the rows the AI
/// payload would be built from.
class InsightResult {
  final DateTime now;
  final DateRange range;
  final List<TxRow> monthRows;
  final List<TxRow> previousRows;
  final Map<String, double> budgets;
  final List<Insight> insights;

  const InsightResult({
    required this.now,
    required this.range,
    required this.monthRows,
    required this.previousRows,
    required this.budgets,
    required this.insights,
  });
}

/// Computes every insight that can be derived from the on-device database.
///
/// No network, no LLM and no side effects. The screen shows this list first;
/// AI wording is an optional rewrite applied on top.
class InsightEngine {
  final AppDb db;
  final DateTime now;
  final InsightLimits limits;

  InsightEngine({
    required this.db,
    DateTime? now,
    this.limits = const InsightLimits(),
  }) : now = now ?? DateTime.now();

  Future<List<Insight>> compute() async => (await computeResult()).insights;

  Future<InsightResult> computeResult() async {
    final monthStart = DateTime(now.year, now.month, 1);
    final nextMonth = DateTime(now.year, now.month + 1, 1);
    final previousStart = DateTime(now.year, now.month - 1, 1);
    final historyStart =
        monthStart.subtract(Duration(days: limits.historyDays));
    final monthEnd = nextMonth.subtract(const Duration(milliseconds: 1));

    final monthRows = await db.between(monthStart, monthEnd);
    final previousRows = await db.between(
        previousStart, monthStart.subtract(const Duration(milliseconds: 1)));
    final historyRows = await db.between(historyStart, monthEnd);
    final budgets = await db.budgetMap();

    final summary = summarize(monthRows);
    final overspending = _overspending(summary, budgets, monthStart);
    final insights = <Insight>[
      ..._summary(summary, monthRows, previousRows, monthStart),
      ...overspending,
      ..._forecast(
        summary,
        budgets,
        monthStart,
        overspending.map((e) => e.category!).toSet(),
      ),
      ..._unusual(historyRows),
      ..._subscriptions(historyRows),
      ..._feeTips(monthRows),
    ];

    // Keep one insight per id (defensive: ids should already be unique).
    final byId = <String, Insight>{};
    for (final i in insights) {
      byId[i.id] = i;
    }

    final ordered = byId.values.toList()..sort(_compareInsights);
    final trimmed = ordered.length >
            limits.maxOverspending +
                limits.maxUnusual +
                limits.maxSubscriptions +
                limits.maxFeeTips +
                2
        ? ordered.take(limits.maxOverspending +
            limits.maxUnusual +
            limits.maxSubscriptions +
            limits.maxFeeTips +
            2)
        : ordered;

    return InsightResult(
      now: now,
      range: DateRange(monthStart, nextMonth),
      monthRows: monthRows,
      previousRows: previousRows,
      budgets: budgets,
      insights: trimmed.toList(),
    );
  }

  static int _compareInsights(Insight a, Insight b) {
    final order = {
      InsightKind.summary: 0,
      InsightKind.overspending: 1,
      InsightKind.forecast: 2,
      InsightKind.unusualTransaction: 3,
      InsightKind.subscription: 4,
      InsightKind.feeTip: 5,
    };
    final byKind = (order[a.kind] ?? 99).compareTo(order[b.kind] ?? 99);
    if (byKind != 0) return byKind;
    return (b.amount ?? 0).compareTo(a.amount ?? 0);
  }

  // ---------------------------------------------------------------- summary

  List<Insight> _summary(
    ReportSummary summary,
    List<TxRow> monthRows,
    List<TxRow> previousRows,
    DateTime monthStart,
  ) {
    if (monthRows.isEmpty) return const [];

    final previous = summarize(previousRows);
    final topCategory =
        summary.byCategory.isEmpty ? null : summary.byCategory.entries.first;
    final topPayee = summary.topPayees.isEmpty ? null : summary.topPayees.first;
    final expenseRows =
        monthRows.where((r) => r.bucket == Bucket.expense).length;
    final afterFees = summary.income - summary.expenses - summary.fees;

    final parts = <String>[
      'This month you received ${ksh(summary.income)} and spent '
          '${ksh(summary.expenses)} on $expenseRows '
          'transactions, with ${ksh(summary.fees)} in M-Pesa fees.',
    ];
    if (topCategory != null) {
      final pct =
          summary.expenses == 0 ? 0 : topCategory.value / summary.expenses;
      parts.add(
        '${topCategory.key} was your biggest category at '
        '${ksh(topCategory.value)} (${(pct * 100).round()}%).',
      );
    }
    if (topPayee != null) {
      parts.add(
          'Your largest payment was ${ksh(topPayee.value)} to ${topPayee.key}.');
    }
    if (summary.income > 0) {
      final kept = afterFees / summary.income;
      parts.add(
        'After spending and fees you kept ${ksh(afterFees)} '
        '(${(kept * 100).round()}% of income).',
      );
    } else {
      parts.add(
          'You had no income this month, so spending came from savings or transfers.');
    }
    if (previous.expenses > 0) {
      final delta = summary.expenses - previous.expenses;
      parts.add(delta == 0
          ? 'Spending was the same as last month.'
          : delta > 0
              ? 'That is ${ksh(delta)} more than last month.'
              : 'That is ${ksh(-delta)} less than last month.');
    }

    final drain = monthRows
        .where((r) => r.bucket == Bucket.drain)
        .fold(0.0, (a, r) => a + r.amount);
    final transfers = monthRows
        .where((r) => r.bucket == Bucket.transfer)
        .fold(0.0, (a, r) => a + r.amount);
    final exclusions = <String>[
      if (drain > 0) 'Fuliza principal ${ksh(drain)}',
      if (transfers > 0) 'transfers ${ksh(transfers)}',
    ];

    return [
      Insight(
        id: 'summary:${_monthKey(now)}',
        kind: InsightKind.summary,
        title: '${DateFormat('MMMM y').format(monthStart)} at a glance',
        body: parts.join(' '),
        detail: exclusions.isEmpty
            ? null
            : 'Excluded from spending: ${exclusions.join(' and ')}.',
        amount: summary.expenses,
        date: now,
      ),
    ];
  }

  // ------------------------------------------------------------ overspending

  List<Insight> _overspending(
    ReportSummary summary,
    Map<String, double> budgets,
    DateTime monthStart,
  ) {
    final daysLeft = daysLeftInMonth(monthStart, now: now);
    final entries = budgets.entries
        .where((e) => e.value > 0)
        .map(
            (e) => _BudgetEntry(e.key, e.value, summary.byCategory[e.key] ?? 0))
        .where((e) => e.spent > 0)
        .toList()
      ..sort((a, b) => b.ratio.compareTo(a.ratio));

    final out = <Insight>[];
    for (final e in entries.take(limits.maxOverspending)) {
      if (e.ratio < 0.9) continue;
      final over = e.spent - e.limit;
      final isOver = e.ratio >= 1;
      final body = isOver
          ? 'You have spent ${ksh(e.spent)} of your ${ksh(e.limit)} '
              '${e.category.toLowerCase()} budget — ${ksh(over)} over. '
              '${daysLeft > 0 ? 'Review it before the rest of the month.' : 'This month is closed.'}'
          : 'You have spent ${ksh(e.spent)} of ${ksh(e.limit)} '
              '(${(e.ratio * 100).round()}%). '
              '${daysLeft > 0 ? 'With $daysLeft days left, about ${ksh((e.limit - e.spent) / daysLeft)} per day keeps you inside the budget.' : 'This month is closed.'}';

      out.add(
        Insight(
          id: 'overspending:${_monthKey(now)}:${e.category}',
          kind: InsightKind.overspending,
          title: isOver
              ? '${e.category} over budget'
              : '${e.category} nearly at budget',
          body: body,
          detail:
              '${ksh(e.spent)} of ${ksh(e.limit)} · ${(e.ratio * 100).round()}%',
          amount: e.spent,
          category: e.category,
          date: now,
          tone: isOver ? InsightTone.danger : InsightTone.warning,
        ),
      );
    }
    return out;
  }

  // ----------------------------------------------------------------- forecast

  List<Insight> _forecast(
    ReportSummary summary,
    Map<String, double> budgets,
    DateTime monthStart,
    Set<String> blockedCategories,
  ) {
    final budgeted = budgets.entries.where((e) => e.value > 0).toList();
    if (budgeted.isEmpty) return const [];

    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysElapsed = now.day.clamp(1, daysInMonth);
    final entries = budgeted
        .map(
            (e) => _BudgetEntry(e.key, e.value, summary.byCategory[e.key] ?? 0))
        .where((e) => !blockedCategories.contains(e.category))
        .toList();
    if (entries.isEmpty) return const [];

    final projected = [
      for (final e in entries)
        _ForecastEntry(e, e.spent / daysElapsed * daysInMonth),
    ];
    final risk = projected.reduce(
      (a, b) => a.projected > b.projected ? a : b,
    );
    if (risk.projected <= risk.limit * 0.9) return const [];

    final totalProjected = projected.fold<double>(0, (a, p) => a + p.projected);
    final totalLimit = projected.fold<double>(0, (a, p) => a + p.limit);
    final over = risk.projected - risk.limit;

    return [
      Insight(
        id: 'forecast:${_monthKey(now)}:${risk.budget.category}',
        kind: InsightKind.forecast,
        title: 'Month-end forecast: ${risk.budget.category}',
        body: 'At today\'s pace (${ksh(risk.spent)} in $daysElapsed days), '
            '${risk.budget.category} is likely to reach ${ksh(risk.projected)} by '
            'month-end, ${ksh(over)} over its ${ksh(risk.limit)} budget. '
            'Overall, ${ksh(totalProjected)} is projected against '
            '${ksh(totalLimit)} budgeted.',
        detail: '${ksh(risk.projected)} projected · $daysElapsed days elapsed',
        amount: risk.projected,
        category: risk.budget.category,
        date: now,
        tone: risk.projected >= risk.limit
            ? InsightTone.danger
            : InsightTone.warning,
      ),
    ];
  }

  // --------------------------------------------------------------- unusual

  List<Insight> _unusual(List<TxRow> history) {
    final expenses = history
        .where((r) => r.bucket == Bucket.expense && r.amount > 0)
        .toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    if (expenses.length < 4) return const [];

    final allAmounts = expenses.map((e) => e.amount).toList();
    final overallMedian = _median(allAmounts);
    final out = <Insight>[];

    for (final r in expenses) {
      final payee = _payee(r);
      final key = normalizePayee(payee);
      if (key.isEmpty) continue;

      final peers = expenses
          .where((o) =>
              o.timestamp.isBefore(r.timestamp) &&
              o.type == r.type &&
              normalizePayee(_payee(o)) == key)
          .toList();

      if (peers.length >= 3) {
        final med = _median(peers.map((o) => o.amount).toList());
        if (med <= 0) continue;
        if (r.amount > med * limits.unusualMultiplier &&
            r.amount >= limits.unusualMinimum) {
          final ratio = r.amount / med;
          final average =
              peers.map((o) => o.amount).reduce((a, b) => a + b) / peers.length;
          out.add(
            Insight(
              id: 'unusual:${r.code}',
              kind: InsightKind.unusualTransaction,
              title: 'Unusual payment to $payee',
              body: 'You paid ${ksh(r.amount)} to $payee on '
                  '${DateFormat('d MMM').format(r.timestamp)}. That is '
                  '${_multiple(ratio)} the usual ${ksh(med)} you send $payee. '
                  'If this was not you, review it now.',
              detail: '${peers.length} earlier ${r.type} payments averaged '
                  '${ksh(average)}',
              amount: r.amount,
              category: r.category,
              date: r.timestamp,
              tone: InsightTone.warning,
            ),
          );
        }
      } else if (r.amount >
          math.max(
              overallMedian * limits.largeMultiplier, limits.largeMinimum)) {
        final ratio = overallMedian <= 0 ? 0 : r.amount / overallMedian;
        out.add(
          Insight(
            id: 'unusual:${r.code}',
            kind: InsightKind.unusualTransaction,
            title: 'Large payment to $payee',
            body: 'You paid ${ksh(r.amount)} to $payee on '
                '${DateFormat('d MMM').format(r.timestamp)}. That is '
                '${_multiple(ratio.toDouble())} your typical expense of '
                '${ksh(overallMedian)}. If this was not expected, review it now.',
            detail:
                'Larger than ${_multiple(limits.largeMultiplier)}x a typical '
                'expense',
            amount: r.amount,
            category: r.category,
            date: r.timestamp,
            tone: InsightTone.warning,
          ),
        );
      }
    }

    out.sort((a, b) => (b.amount ?? 0).compareTo(a.amount ?? 0));
    return out.take(limits.maxUnusual).toList();
  }

  // ------------------------------------------------------------- subscriptions

  List<Insight> _subscriptions(List<TxRow> history) {
    final expenses = history
        .where((r) =>
            r.bucket == Bucket.expense &&
            r.amount > 0 &&
            _isSubscriptionCandidate(r))
        .toList();

    final groups = <String, List<TxRow>>{};
    for (final r in expenses) {
      final key = normalizePayee(r.counterparty ?? '');
      if (key.isEmpty) continue;
      groups.putIfAbsent(key, () => []).add(r);
    }

    final out = <Insight>[];
    for (final entry in groups.entries) {
      final rows = entry.value
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      if (rows.length < 2) continue;

      final amounts = rows.map((r) => r.amount).toList();
      final amount = _median(amounts);
      if (amount < limits.minSubscriptionAmount) continue;
      final stable =
          amounts.every((a) => (a - amount).abs() <= amount * 0.02 + 1);
      if (!stable) continue;

      final intervals = [
        for (int i = 1; i < rows.length; i++)
          rows[i].timestamp.difference(rows[i - 1].timestamp).inDays,
      ];
      final cycles = intervals.map(_cycleFor).whereType<String>().toList();
      if (cycles.isEmpty) continue;
      final cycle = _mostCommon(cycles);
      if (cycle == null) continue;
      if (intervals.any((d) => _cycleFor(d) != cycle)) continue;
      if (cycle == 'week' && rows.length < 3) continue;

      final factor = _cycleFactor(cycle);
      final total = rows.fold(0.0, (a, r) => a + r.amount);
      final last = rows.last;
      final next = last.timestamp.add(Duration(days: _cycleDays(cycle)));
      final payee = _payee(rows.first);

      out.add(
        Insight(
          id: 'subscription:${entry.key}:${amount.round()}:$cycle',
          kind: InsightKind.subscription,
          title: 'Subscription: $payee',
          body: '$payee is a recurring ${_cycleNoun(cycle)} charge: '
              '${ksh(amount)} every ${_cycleEvery(cycle)}. You have paid it '
              '${rows.length} times in the last '
              '${limits.historyDays ~/ 30} months (total ${ksh(total)}), about '
              '${ksh(amount * factor)} a year. Last payment '
              '${DateFormat('d MMM yyyy').format(last.timestamp)}; the next is '
              'likely around ${DateFormat('d MMM').format(next)}.',
          detail: '${rows.length} payments · ${ksh(total)} total',
          amount: amount,
          category: rows.first.category,
          date: last.timestamp,
          tone: InsightTone.info,
        ),
      );
    }

    out.sort((a, b) => (b.amount ?? 0).compareTo(a.amount ?? 0));
    return out.take(limits.maxSubscriptions).toList();
  }

  bool _isSubscriptionCandidate(TxRow r) {
    if (r.type == 'withdraw' ||
        r.type == 'deposit' ||
        r.type == 'fuliza' ||
        r.type == 'transfer') {
      return false;
    }
    if (r.category == 'Cash Withdrawal' ||
        r.category == 'Cash Deposit' ||
        r.category == 'Personal Transfers' ||
        r.category == 'Internal Transfers' ||
        r.category == 'Loans & Fuliza') {
      return false;
    }
    return (r.counterparty ?? '').trim().isNotEmpty;
  }

  // ------------------------------------------------------------------- fees

  List<Insight> _feeTips(List<TxRow> monthRows) {
    final total = monthRows.fold(0.0, (a, r) => a + r.fee);
    if (total <= 0) return const [];

    final byType = <String, double>{};
    final counts = <String, int>{};
    for (final r in monthRows) {
      if (r.fee == 0) continue;
      final label = typeLabel(r.type);
      byType[label] = (byType[label] ?? 0) + r.fee;
      counts[label] = (counts[label] ?? 0) + 1;
    }

    final fulizaRows = monthRows.where((r) => r.type == 'fuliza').toList();
    final fulizaFees = fulizaRows.fold(0.0, (a, r) => a + r.fee);
    final fulizaPrincipal = fulizaRows.fold(0.0, (a, r) => a + r.amount);
    final out = <Insight>[];

    if (fulizaFees > 0) {
      out.add(
        Insight(
          id: 'fee:${_monthKey(now)}:fuliza',
          kind: InsightKind.feeTip,
          title: 'Fuliza interest cost ${ksh(fulizaFees)}',
          body: 'Fuliza charges ${ksh(fulizaFees)} in interest this month'
              '${fulizaPrincipal > 0 ? ' on ${ksh(fulizaPrincipal)} borrowed' : ''}. '
              'Paying the balance down sooner reduces future interest.',
          detail: fulizaPrincipal > 0
              ? 'Fuliza principal ${ksh(fulizaPrincipal)}'
              : null,
          amount: fulizaFees,
          tone: InsightTone.warning,
        ),
      );
    }

    final nonFuliza = byType.entries.where((e) => e.key != 'Fuliza').toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (nonFuliza.isNotEmpty) {
      final top = nonFuliza.first;
      final count = counts[top.key] ?? 0;
      final average = count == 0 ? 0 : top.value / count;
      out.add(
        Insight(
          id: 'fee:${_monthKey(now)}:${_slug(top.key)}',
          kind: InsightKind.feeTip,
          title: '${top.key} fees cost ${ksh(top.value)}',
          body: 'Your $count ${_lowercase(top.key)} '
              '${count == 1 ? 'payment' : 'payments'} carried ${ksh(top.value)} '
              'in fees (about ${ksh(average)} each). Where a fee is charged per '
              'transaction, fewer separate payments can cost less.',
          detail: '$count fee-bearing payments',
          amount: top.value,
          tone: InsightTone.info,
        ),
      );
    }

    return out.take(limits.maxFeeTips).toList();
  }

  // ---------------------------------------------------------------- helpers

  String _payee(TxRow r) {
    final who = r.counterparty?.trim();
    return who == null || who.isEmpty ? r.category : who;
  }

  static double _median(List<double> values) {
    if (values.isEmpty) return 0;
    final sorted = [...values]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isEven
        ? (sorted[mid - 1] + sorted[mid]) / 2
        : sorted[mid];
  }

  String _multiple(double value) {
    final text = value.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  String _lowercase(String value) => value.toLowerCase();

  String _slug(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');

  String _monthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  String? _cycleFor(int days) {
    if (days >= 6 && days <= 8) return 'week';
    if (days >= 13 && days <= 16) return '2 weeks';
    if (days >= 25 && days <= 35) return 'month';
    if (days >= 85 && days <= 100) return 'quarter';
    if (days >= 350 && days <= 400) return 'year';
    return null;
  }

  int _cycleDays(String cycle) => switch (cycle) {
        'week' => 7,
        '2 weeks' => 14,
        'month' => 30,
        'quarter' => 90,
        _ => 365,
      };

  int _cycleFactor(String cycle) => switch (cycle) {
        'week' => 52,
        '2 weeks' => 26,
        'month' => 12,
        'quarter' => 4,
        _ => 1,
      };

  String _cycleNoun(String cycle) => switch (cycle) {
        'week' => 'weekly',
        '2 weeks' => 'fortnightly',
        'month' => 'monthly',
        'quarter' => 'quarterly',
        _ => 'yearly',
      };

  String _cycleEvery(String cycle) => switch (cycle) {
        'week' => 'week',
        '2 weeks' => 'two weeks',
        'month' => 'month',
        'quarter' => 'quarter',
        _ => 'year',
      };

  String? _mostCommon(List<String> values) {
    if (values.isEmpty) return null;
    final counts = <String, int>{};
    for (final v in values) {
      counts[v] = (counts[v] ?? 0) + 1;
    }
    return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }
}

class _BudgetEntry {
  final String category;
  final double limit;
  final double spent;

  const _BudgetEntry(this.category, this.limit, this.spent);

  double get ratio => limit <= 0 ? 0 : spent / limit;
}

class _ForecastEntry {
  final _BudgetEntry budget;
  final double projected;

  const _ForecastEntry(this.budget, this.projected);

  double get limit => budget.limit;
  double get spent => budget.spent;
}

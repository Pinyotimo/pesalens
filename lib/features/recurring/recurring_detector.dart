import '../../core/bucket.dart';
import '../../data/database.dart';

/// How often a payment repeats.
enum Cadence { weekly, biweekly, monthly, quarterly }

extension CadenceInfo on Cadence {
  /// Typical gap in days.
  int get days => switch (this) {
        Cadence.weekly => 7,
        Cadence.biweekly => 14,
        Cadence.monthly => 30,
        Cadence.quarterly => 91,
      };

  /// Gaps (in days) accepted as this cadence.
  (int, int) get range => switch (this) {
        Cadence.weekly => (6, 8),
        Cadence.biweekly => (13, 16),
        Cadence.monthly => (26, 34),
        Cadence.quarterly => (85, 96),
      };
}

/// A payee that is paid on a regular schedule.
class RecurringPayment {
  const RecurringPayment({
    required this.payee,
    required this.amount,
    required this.cadence,
    required this.lastPaid,
    required this.nextDue,
    required this.occurrences,
    required this.category,
  });

  /// Display name (the most recent spelling).
  final String payee;

  /// Typical (median) amount.
  final double amount;
  final Cadence cadence;
  final DateTime lastPaid;
  final DateTime nextDue;
  final int occurrences;
  final String category;

  /// Whole days from [now] to the due date; negative when overdue.
  int daysUntilDue(DateTime now) => _day(nextDue).difference(_day(now)).inDays;
}

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

double _median(List<double> v) {
  final s = [...v]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// Finds payees paid on a regular schedule from past spending.
///
/// A payee qualifies with at least [minOccurrences] payments, most gaps
/// matching one [Cadence], and amounts that stay within ±[amountTolerance] of
/// the median. A series that has gone quiet for more than 2.5 intervals is
/// treated as cancelled and dropped. Results are sorted by next due date.
List<RecurringPayment> detectRecurring(
  List<TxRow> rows, {
  DateTime? now,
  int minOccurrences = 3,
  double amountTolerance = 0.25,
}) {
  final today = now ?? DateTime.now();
  final groups = <String, List<TxRow>>{};
  for (final r in rows) {
    final payee = r.counterparty;
    if (payee == null || payee.trim().isEmpty) continue;
    if (r.bucket != Bucket.expense || isInflowType(r.type)) continue;
    if (r.amount <= 0) continue;
    groups.putIfAbsent(normalizePayee(payee), () => []).add(r);
  }

  final out = <RecurringPayment>[];
  for (final group in groups.values) {
    if (group.length < minOccurrences) continue;
    group.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Several payments on one day are one occurrence for scheduling.
    final byDay = <DateTime, List<TxRow>>{};
    for (final r in group) {
      byDay.putIfAbsent(_day(r.timestamp), () => []).add(r);
    }
    if (byDay.length < minOccurrences) continue;
    final days = byDay.keys.toList()..sort();
    final gaps = <int>[
      for (var i = 1; i < days.length; i++)
        days[i].difference(days[i - 1]).inDays,
    ];

    Cadence? best;
    var bestHits = 0;
    for (final c in Cadence.values) {
      final (lo, hi) = c.range;
      final hits = gaps.where((g) => g >= lo && g <= hi).length;
      if (hits > bestHits) {
        best = c;
        bestHits = hits;
      }
    }
    if (best == null ||
        bestHits / gaps.length < 0.7 ||
        bestHits < minOccurrences - 1) {
      continue;
    }

    final dayAmounts = [
      for (final d in days) byDay[d]!.fold<double>(0, (a, r) => a + r.amount),
    ];
    final typical = _median(dayAmounts);
    final stable = dayAmounts
        .where((a) => (a - typical).abs() <= typical * amountTolerance)
        .length;
    if (stable / dayAmounts.length < 0.7) continue;

    final last = days.last;
    final lastRow = byDay[last]!.last;
    final next = switch (best) {
      Cadence.monthly => _addMonths(last, 1),
      Cadence.quarterly => _addMonths(last, 3),
      _ => last.add(Duration(days: best.days)),
    };

    final quietDays = _day(today).difference(last).inDays;
    if (quietDays > best.days * 2.5) continue; // lapsed

    out.add(RecurringPayment(
      payee: lastRow.counterparty!.trim(),
      amount: typical,
      cadence: best,
      lastPaid: last,
      nextDue: next,
      occurrences: days.length,
      category: lastRow.category,
    ));
  }
  out.sort((a, b) => a.nextDue.compareTo(b.nextDue));
  return out;
}

/// [d] plus [n] months, clamped to the target month's last day (31 Jan +
/// 1 month is 28/29 Feb).
DateTime _addMonths(DateTime d, int n) {
  final lastDay = DateTime.utc(d.year, d.month + n + 1, 0).day;
  return DateTime.utc(d.year, d.month + n, d.day > lastDay ? lastDay : d.day);
}

/// Payments due within [withinDays] days, or overdue by at most [graceDays].
List<RecurringPayment> billsDueSoon(
  List<RecurringPayment> all,
  DateTime now, {
  int withinDays = 7,
  int graceDays = 3,
}) =>
    all.where((p) {
      final d = p.daysUntilDue(now);
      return d <= withinDays && d >= -graceDays;
    }).toList();

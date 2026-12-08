import 'package:intl/intl.dart';
import '../../core/models/mpesa_transaction.dart';
import '../../data/database.dart';

enum ReportPeriod { daily, weekly, monthly, quarterly, semiAnnual, annual }

class DateRange {
  final DateTime start;
  final DateTime end; // exclusive
  const DateRange(this.start, this.end);
}

DateRange rangeFor(ReportPeriod p, DateTime anchor) {
  final d = DateTime(anchor.year, anchor.month, anchor.day);
  switch (p) {
    case ReportPeriod.daily:
      return DateRange(d, DateTime(d.year, d.month, d.day + 1));
    case ReportPeriod.weekly: // Monday start
      final s = DateTime(d.year, d.month, d.day - (d.weekday - 1));
      return DateRange(s, DateTime(s.year, s.month, s.day + 7));
    case ReportPeriod.monthly:
      return DateRange(DateTime(d.year, d.month, 1), DateTime(d.year, d.month + 1, 1));
    case ReportPeriod.quarterly:
      final m = ((d.month - 1) ~/ 3) * 3 + 1;
      return DateRange(DateTime(d.year, m, 1), DateTime(d.year, m + 3, 1));
    case ReportPeriod.semiAnnual:
      final m = d.month <= 6 ? 1 : 7;
      return DateRange(DateTime(d.year, m, 1), DateTime(d.year, m + 6, 1));
    case ReportPeriod.annual:
      return DateRange(DateTime(d.year, 1, 1), DateTime(d.year + 1, 1, 1));
  }
}

DateTime shift(ReportPeriod p, DateTime a, int n) {
  switch (p) {
    case ReportPeriod.daily:
      return DateTime(a.year, a.month, a.day + n);
    case ReportPeriod.weekly:
      return DateTime(a.year, a.month, a.day + 7 * n);
    case ReportPeriod.monthly:
      return DateTime(a.year, a.month + n, 1);
    case ReportPeriod.quarterly:
      return DateTime(a.year, a.month + 3 * n, 1);
    case ReportPeriod.semiAnnual:
      return DateTime(a.year, a.month + 6 * n, 1);
    case ReportPeriod.annual:
      return DateTime(a.year + n, 1, 1);
  }
}

String labelFor(ReportPeriod p, DateRange r) {
  final last = r.end.subtract(const Duration(days: 1));
  switch (p) {
    case ReportPeriod.daily:
      return DateFormat('EEE, d MMM y').format(r.start);
    case ReportPeriod.weekly:
      return '${DateFormat('d MMM').format(r.start)} – ${DateFormat('d MMM y').format(last)}';
    case ReportPeriod.monthly:
      return DateFormat('MMMM y').format(r.start);
    case ReportPeriod.quarterly:
      return 'Q${(r.start.month - 1) ~/ 3 + 1} ${r.start.year}';
    case ReportPeriod.semiAnnual:
      return '${r.start.month == 1 ? 'H1' : 'H2'} ${r.start.year}';
    case ReportPeriod.annual:
      return '${r.start.year}';
  }
}

class ReportSummary {
  final double income, expenses, fees;
  final int count;
  final Map<String, double> byCategory; // expenses only, sorted desc
  final List<MapEntry<String, double>> topPayees;

  const ReportSummary(this.income, this.expenses, this.fees, this.count,
      this.byCategory, this.topPayees);

  double get net => income - expenses - fees;
}

/// Rules:
/// - income = received
/// - deposit (cash into wallet) and fuliza principal are ignored (not spending/earning)
/// - withdraw counts as an expense ("Cash Withdrawal")
/// - fees (incl. Fuliza interest) are tracked separately
ReportSummary summarize(List<TxRow> rows) {
  double inc = 0, exp = 0, fees = 0;
  final cat = <String, double>{};
  final payees = <String, double>{};

  for (final r in rows) {
    fees += r.fee;
    if (r.type == TxType.fuliza.name || r.type == TxType.deposit.name) continue;
    if (r.type == TxType.received.name) {
      inc += r.amount;
      continue;
    }
    exp += r.amount;
    cat[r.category] = (cat[r.category] ?? 0) + r.amount;
    final who = r.counterparty ?? r.category;
    payees[who] = (payees[who] ?? 0) + r.amount;
  }

  final sortedCat = Map.fromEntries(
      cat.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  final top = (payees.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
      .take(5)
      .toList();

  return ReportSummary(inc, exp, fees, rows.length, sortedCat, top);
}

class ReportBundle {
  final DateRange range;
  final ReportSummary current, previous;
  const ReportBundle(this.range, this.current, this.previous);
}

class ReportService {
  final AppDb db;
  ReportService(this.db);

  Future<ReportBundle> load(ReportPeriod p, DateTime anchor) async {
    final r = rangeFor(p, anchor);
    final prev = rangeFor(p, shift(p, anchor, -1));
    final cur = await db.between(r.start, r.end.subtract(const Duration(milliseconds: 1)));
    final old = await db.between(prev.start, prev.end.subtract(const Duration(milliseconds: 1)));
    return ReportBundle(r, summarize(cur), summarize(old));
  }
}

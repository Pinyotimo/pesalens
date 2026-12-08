import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/bucket.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/reports/report_service.dart';

TxRow tx({
  required String code,
  required String type,
  required double amount,
  DateTime? at,
  String category = 'Other',
  double fee = 0,
  String? counterparty,
  bool locked = false,
}) {
  return TxRow(
    code: code,
    type: type,
    amount: amount,
    fee: fee,
    counterparty: counterparty,
    timestamp: at ?? DateTime(2026, 12, 10, 12),
    category: category,
    categoryLocked: locked,
    source: 'mpesa',
    bucket: defaultBucketForType(type),
    raw: '',
  );
}

void main() {
  group('rangeFor', () {
    test('daily is the anchor day, exclusive end', () {
      final r = rangeFor(ReportPeriod.daily, DateTime(2026, 12, 10, 15));
      expect(r.start, DateTime(2026, 12, 10));
      expect(r.end, DateTime(2026, 12, 11));
    });

    test('weekly starts on Monday', () {
      // Wed 2026-12-09
      final r = rangeFor(ReportPeriod.weekly, DateTime(2026, 12, 9));
      expect(r.start, DateTime(2026, 12, 7));
      expect(r.end, DateTime(2026, 12, 14));
    });

    test('weekly starts on Monday at the start of the year', () {
      final r = rangeFor(ReportPeriod.weekly, DateTime(2027, 1, 1)); // Friday
      expect(r.start, DateTime(2026, 12, 28));
      expect(r.end, DateTime(2027, 1, 4));
    });

    test('monthly starts on the first', () {
      final r = rangeFor(ReportPeriod.monthly, DateTime(2026, 12, 31));
      expect(r.start, DateTime(2026, 12, 1));
      expect(r.end, DateTime(2027, 1, 1));
    });

    test('quarterly follows calendar quarters', () {
      expect(rangeFor(ReportPeriod.quarterly, DateTime(2026, 2, 10)).start,
          DateTime(2026, 1, 1));
      expect(rangeFor(ReportPeriod.quarterly, DateTime(2026, 2, 10)).end,
          DateTime(2026, 4, 1));
      expect(rangeFor(ReportPeriod.quarterly, DateTime(2026, 11, 20)).start,
          DateTime(2026, 10, 1));
      expect(rangeFor(ReportPeriod.quarterly, DateTime(2026, 11, 20)).end,
          DateTime(2027, 1, 1));
    });

    test('semi-annual splits at July', () {
      expect(rangeFor(ReportPeriod.semiAnnual, DateTime(2026, 3, 1)).start,
          DateTime(2026, 1, 1));
      expect(rangeFor(ReportPeriod.semiAnnual, DateTime(2026, 3, 1)).end,
          DateTime(2026, 7, 1));
      expect(rangeFor(ReportPeriod.semiAnnual, DateTime(2026, 8, 1)).start,
          DateTime(2026, 7, 1));
      expect(rangeFor(ReportPeriod.semiAnnual, DateTime(2026, 8, 1)).end,
          DateTime(2027, 1, 1));
    });

    test('annual starts on January 1', () {
      final r = rangeFor(ReportPeriod.annual, DateTime(2026, 12, 31));
      expect(r.start, DateTime(2026, 1, 1));
      expect(r.end, DateTime(2027, 1, 1));
    });
  });

  group('shift', () {
    test('monthly rolls across the year boundary', () {
      expect(shift(ReportPeriod.monthly, DateTime(2026, 1, 15), 1),
          DateTime(2026, 2, 1));
      expect(shift(ReportPeriod.monthly, DateTime(2026, 1, 15), -1),
          DateTime(2025, 12, 1));
    });

    test('annual shifts the year, not the month', () {
      expect(shift(ReportPeriod.annual, DateTime(2026, 5, 5), 1),
          DateTime(2027, 1, 1));
      expect(shift(ReportPeriod.annual, DateTime(2026, 5, 5), -1),
          DateTime(2025, 1, 1));
    });

    test('daily and weekly shift by whole days', () {
      expect(shift(ReportPeriod.daily, DateTime(2026, 12, 31), 1),
          DateTime(2027, 1, 1));
      expect(shift(ReportPeriod.weekly, DateTime(2026, 12, 9), 1),
          DateTime(2026, 12, 16));
    });
  });

  group('labelFor', () {
    test('labels each period', () {
      expect(
          labelFor(ReportPeriod.daily,
              rangeFor(ReportPeriod.daily, DateTime(2026, 12, 10))),
          contains('10 Dec 2026'));
      expect(
          labelFor(ReportPeriod.monthly,
              rangeFor(ReportPeriod.monthly, DateTime(2026, 12, 10))),
          'December 2026');
      expect(
          labelFor(ReportPeriod.quarterly,
              rangeFor(ReportPeriod.quarterly, DateTime(2026, 11, 10))),
          'Q4 2026');
      expect(
          labelFor(ReportPeriod.semiAnnual,
              rangeFor(ReportPeriod.semiAnnual, DateTime(2026, 8, 10))),
          'H2 2026');
      expect(
          labelFor(ReportPeriod.semiAnnual,
              rangeFor(ReportPeriod.semiAnnual, DateTime(2026, 3, 10))),
          'H1 2026');
      expect(
          labelFor(ReportPeriod.annual,
              rangeFor(ReportPeriod.annual, DateTime(2026, 12, 10))),
          '2026');
    });
  });

  group('summarize', () {
    test('income is received only', () {
      final s = summarize([
        tx(code: 'A', type: 'received', amount: 1000),
        tx(code: 'B', type: 'sent', amount: 200),
      ]);
      expect(s.income, 1000);
      expect(s.expenses, 200);
    });

    test('deposits and Fuliza principal are neither income nor spending', () {
      final s = summarize([
        tx(code: 'A', type: 'deposit', amount: 900),
        tx(code: 'B', type: 'fuliza', amount: 2000),
      ]);
      expect(s.income, 0);
      expect(s.expenses, 0);
      expect(s.count, 2);
    });

    test('internal transfers are neither income nor spending but fees count',
        () {
      final s = summarize([
        tx(
            code: 'A',
            type: 'transfer',
            amount: 5000,
            fee: 30,
            counterparty: 'EQUITY BANK'),
        tx(code: 'B', type: 'received', amount: 1000),
      ]);
      expect(s.income, 1000);
      expect(s.expenses, 0);
      expect(s.fees, 30);
      expect(s.byCategory, isEmpty);
    });

    test('fees are tracked separately and included in net', () {
      final s = summarize([
        tx(code: 'A', type: 'withdraw', amount: 500, fee: 28),
        tx(code: 'B', type: 'received', amount: 1000, fee: 0),
      ]);
      expect(s.fees, 28);
      expect(s.net, 1000 - 500 - 28);
    });

    test('by category is expenses only and sorted largest first', () {
      final s = summarize([
        tx(code: 'A', type: 'till', amount: 100, category: 'Groceries'),
        tx(code: 'B', type: 'till', amount: 300, category: 'Transport'),
        tx(code: 'C', type: 'received', amount: 5000, category: 'Income'),
      ]);
      expect(s.byCategory.keys.toList(), ['Transport', 'Groceries']);
      expect(s.byCategory['Transport'], 300);
      expect(s.byCategory.containsKey('Income'), isFalse);
    });

    test('top payees are the five biggest spenders', () {
      final rows = <TxRow>[
        for (var i = 0; i < 7; i++)
          tx(
            code: 'c$i',
            type: 'till',
            amount: 100.0 * (7 - i),
            category: 'Other',
            counterparty: 'Shop$i',
          ),
        tx(code: 'inc', type: 'received', amount: 99999, counterparty: 'Boss'),
      ];
      final s = summarize(rows);
      expect(s.topPayees.length, 5);
      expect(s.topPayees.first.key, 'Shop0');
      expect(s.topPayees.first.value, 700);
      expect(s.topPayees.any((e) => e.key == 'Boss'), isFalse);
    });
  });

  group('buildTrend', () {
    test('daily buckets are 3-hour windows and skip income/deposits', () {
      final range = rangeFor(ReportPeriod.daily, DateTime(2026, 12, 10));
      final points = buildTrend(ReportPeriod.daily, range, [
        tx(code: 'a', type: 'till', amount: 100, at: DateTime(2026, 12, 10, 1)),
        tx(code: 'b', type: 'till', amount: 50, at: DateTime(2026, 12, 10, 16)),
        tx(
            code: 'c',
            type: 'received',
            amount: 999,
            at: DateTime(2026, 12, 10, 12)),
        tx(
            code: 'd',
            type: 'deposit',
            amount: 777,
            at: DateTime(2026, 12, 10, 12)),
      ]);
      expect(points.length, 8);
      expect(points.map((p) => p.spent).toList(), [100, 0, 0, 0, 0, 50, 0, 0]);
    });

    test('monthly buckets follow days in the month', () {
      final range = rangeFor(ReportPeriod.monthly, DateTime(2026, 2, 10));
      final points = buildTrend(ReportPeriod.monthly, range, [
        tx(code: 'a', type: 'till', amount: 10, at: DateTime(2026, 2, 1)),
        tx(code: 'b', type: 'till', amount: 20, at: DateTime(2026, 2, 28)),
      ]);
      expect(points.length, 28);
      expect(points.first.spent, 10);
      expect(points.last.spent, 20);
    });

    test('buildTrend skips internal transfers', () {
      final range = rangeFor(ReportPeriod.daily, DateTime(2026, 12, 10));
      final points = buildTrend(ReportPeriod.daily, range, [
        tx(
            code: 't',
            type: 'transfer',
            amount: 900,
            at: DateTime(2026, 12, 10, 10)),
        tx(code: 'b', type: 'till', amount: 40, at: DateTime(2026, 12, 10, 10)),
      ]);
      expect(points[3].spent, 40);
      expect(points.map((p) => p.spent).reduce((a, b) => a + b), 40);
    });
  });
}

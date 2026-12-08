import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/bucket.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/fees/fees_model.dart';

TxRow row({
  required String code,
  required String type,
  required double amount,
  double fee = 0,
  String category = 'Other',
  String? counterparty,
  DateTime? at,
}) {
  return TxRow(
    code: code,
    type: type,
    amount: amount,
    fee: fee,
    counterparty: counterparty,
    timestamp: at ?? DateTime(2026, 12, 10, 12),
    category: category,
    categoryLocked: false,
    source: 'mpesa',
    bucket: defaultBucketForType(type),
    raw: '',
  );
}

void main() {
  group('typeLabel', () {
    test('maps every stored type to a readable label', () {
      expect(typeLabel('withdraw'), 'Cash withdrawal');
      expect(typeLabel('airtime'), 'Airtime & data');
      expect(typeLabel('fuliza'), 'Fuliza');
      expect(typeLabel('mystery'), 'Other');
    });
  });

  group('FeeSummary.fromRows', () {
    test('totals, Fuliza split, averages and per-day buckets', () {
      final s = FeeSummary.fromRows([
        row(
            code: 'a',
            type: 'withdraw',
            amount: 1000,
            fee: 10,
            category: 'Cash Withdrawal',
            at: DateTime(2026, 12, 10, 9)),
        row(
            code: 'b',
            type: 'fuliza',
            amount: 5000,
            fee: 30,
            category: 'Loans & Fuliza',
            at: DateTime(2026, 12, 10, 18)),
        row(
            code: 'c',
            type: 'received',
            amount: 900,
            fee: 0,
            at: DateTime(2026, 12, 10, 12)),
        row(
            code: 'd',
            type: 'airtime',
            amount: 100,
            fee: 0,
            at: DateTime(2026, 12, 11, 10)),
      ], DateTime(2026, 12, 10), 2);

      expect(s.totalFees, 40);
      expect(s.fulizaInterest, 30);
      expect(s.fulizaPrincipal, 5000);
      expect(s.transactions, 4);
      expect(s.withFees, 2);
      expect(s.fulizaCount, 1);
      expect(s.averageFee, 20);
      expect(s.fulizaShare, 0.75);
      expect(s.dailyFees, [40, 0]);
      expect(s.feesByType['Cash withdrawal'], 10);
      expect(s.feesByType['Fuliza'], 30);
      expect(s.feesByCategory['Loans & Fuliza'], 30);
    });

    test('rows outside the window are not bucketed but still counted', () {
      final s = FeeSummary.fromRows([
        row(
            code: 'a',
            type: 'till',
            amount: 50,
            fee: 5,
            at: DateTime(2026, 12, 1)),
      ], DateTime(2026, 12, 10), 2);
      expect(s.totalFees, 5);
      expect(s.dailyFees, [0, 0]);
    });

    test('zero days produces empty buckets instead of crashing', () {
      final s = FeeSummary.fromRows(
          [row(code: 'a', type: 'till', amount: 10, fee: 1)],
          DateTime(2026, 12, 10),
          0);
      expect(s.dailyFees, isEmpty);
      expect(s.totalFees, 1);
    });

    test('no fees still gives a valid zero summary', () {
      final s = FeeSummary.fromRows([
        row(code: 'a', type: 'received', amount: 1000, fee: 0),
      ], DateTime(2026, 12, 10), 1);
      expect(s.totalFees, 0);
      expect(s.averageFee, 0);
      expect(s.fulizaShare, 0);
      expect(s.withFees, 0);
    });
  });
}

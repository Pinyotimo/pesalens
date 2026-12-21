import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/recurring/recurring_detector.dart';

Future<void> _pay(
    AppDb db, String code, String payee, double amount, DateTime at,
    {TxType type = TxType.till}) {
  return db.addTransaction(
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      counterparty: payee,
      timestamp: at,
      raw: 'raw $code',
    ),
    'Bills',
    at,
  );
}

void main() {
  late AppDb db;
  setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('detects a monthly subscription and its next due date', () async {
    await _pay(db, 'N1', 'NETFLIX', 1100, DateTime(2026, 9, 5, 8));
    await _pay(db, 'N2', 'Netflix.', 1100, DateTime(2026, 10, 5, 9));
    await _pay(db, 'N3', 'NETFLIX', 1100, DateTime(2026, 11, 5, 7));
    final found = detectRecurring(await db.all(), now: DateTime(2026, 11, 20));
    expect(found, hasLength(1));
    expect(found.single.cadence, Cadence.monthly);
    expect(found.single.amount, 1100);
    expect(found.single.nextDue, DateTime.utc(2026, 12, 5));
  });

  test('month end clamps (31 Jan -> 28 Feb)', () async {
    await _pay(db, 'R1', 'LANDLORD', 20000, DateTime(2026, 11, 30));
    await _pay(db, 'R2', 'LANDLORD', 20000, DateTime(2026, 12, 30));
    await _pay(db, 'R3', 'LANDLORD', 20000, DateTime(2027, 1, 30));
    final f = detectRecurring(await db.all(), now: DateTime(2027, 2, 1));
    expect(f.single.nextDue, DateTime.utc(2027, 2, 28));
  });

  test('ignores irregular spending and wildly varying amounts', () async {
    await _pay(db, 'X1', 'SHOP', 100, DateTime(2026, 9, 1));
    await _pay(db, 'X2', 'SHOP', 100, DateTime(2026, 9, 9));
    await _pay(db, 'X3', 'SHOP', 100, DateTime(2026, 10, 30));
    await _pay(db, 'Y1', 'GAS', 100, DateTime(2026, 9, 5));
    await _pay(db, 'Y2', 'GAS', 5000, DateTime(2026, 10, 5));
    await _pay(db, 'Y3', 'GAS', 120, DateTime(2026, 11, 5));
    final f = detectRecurring(await db.all(), now: DateTime(2026, 11, 10));
    expect(f, isEmpty);
  });

  test('income is never a bill, and lapsed series are dropped', () async {
    await _pay(db, 'S1', 'EMPLOYER', 50000, DateTime(2026, 7, 28),
        type: TxType.received);
    await _pay(db, 'S2', 'EMPLOYER', 50000, DateTime(2026, 8, 28),
        type: TxType.received);
    await _pay(db, 'S3', 'EMPLOYER', 50000, DateTime(2026, 9, 28),
        type: TxType.received);
    await _pay(db, 'G1', 'GYM', 3000, DateTime(2026, 1, 3));
    await _pay(db, 'G2', 'GYM', 3000, DateTime(2026, 2, 3));
    await _pay(db, 'G3', 'GYM', 3000, DateTime(2026, 3, 3));
    final f = detectRecurring(await db.all(), now: DateTime(2026, 11, 10));
    expect(f, isEmpty);
  });

  test('billsDueSoon keeps the next week and a short overdue grace', () async {
    await _pay(db, 'W1', 'WATER', 800, DateTime(2026, 9, 12));
    await _pay(db, 'W2', 'WATER', 800, DateTime(2026, 10, 12));
    await _pay(db, 'W3', 'WATER', 800, DateTime(2026, 11, 12));
    final all = detectRecurring(await db.all(), now: DateTime(2026, 12, 10));
    expect(billsDueSoon(all, DateTime(2026, 12, 10)), hasLength(1));
    expect(billsDueSoon(all, DateTime(2026, 11, 20)), isEmpty);
    expect(billsDueSoon(all, DateTime(2026, 12, 20)), isEmpty);
  });
}

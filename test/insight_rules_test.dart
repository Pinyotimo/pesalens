import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/ai/insight_engine.dart';
import 'package:mpesa_planner/features/ai/insight_models.dart';

final _now = DateTime(2026, 12, 15, 12);

AppDb _newDb() => AppDb(executor: NativeDatabase.memory());

Future<void> _add(
  AppDb db,
  String code,
  TxType type,
  double amount,
  String? counterparty,
  String category,
  DateTime at, {
  double fee = 0,
}) {
  return db.addTransaction(
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      fee: fee,
      counterparty: counterparty,
      timestamp: at,
      raw: 'raw $code',
    ),
    category,
    at,
  );
}

Future<List<Insight>> _insights(AppDb db) =>
    InsightEngine(db: db, now: _now).compute();

void main() {
  late AppDb db;

  setUp(() => db = _newDb());
  tearDown(() => db.close());

  test('empty history produces no insights', () async {
    expect(await _insights(db), isEmpty);
  });

  test('summary narrates income, spending, fees and top category', () async {
    await _add(db, 'I1', TxType.received, 5000, 'EMPLOYER', 'Income',
        DateTime(2026, 12, 1));
    await _add(db, 'E1', TxType.till, 1200, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 2));
    await _add(
        db, 'E2', TxType.till, 300, 'UBER', 'Transport', DateTime(2026, 12, 3),
        fee: 50);

    final summary =
        (await _insights(db)).singleWhere((i) => i.kind == InsightKind.summary);

    expect(summary.title, 'December 2026 at a glance');
    expect(summary.body, contains('This month you received'));
    expect(summary.body, contains('KSh 5,000'));
    expect(summary.body, contains('KSh 1,500'));
    expect(summary.body, contains('Groceries'));
    expect(summary.body, contains('KSh 50'));
    expect(summary.amount, 1500);
    expect(summary.tone, InsightTone.info);
    expect(summary.aiGenerated, isFalse);
  });

  test('overspending flags a category that passed its budget', () async {
    await db.setBudget('Groceries', 1000);
    await _add(db, 'E1', TxType.till, 1200, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 2));

    final overspending = (await _insights(db))
        .where((i) => i.kind == InsightKind.overspending)
        .toList();

    expect(overspending, hasLength(1));
    expect(overspending.single.title, 'Groceries over budget');
    expect(overspending.single.amount, 1200);
    expect(overspending.single.tone, InsightTone.danger);
    expect(overspending.single.detail, contains('120%'));
  });

  test('a category at 95% is a warning, not an overspend', () async {
    await db.setBudget('Groceries', 1000);
    await _add(db, 'E1', TxType.till, 950, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 2));

    final overspending = (await _insights(db))
        .where((i) => i.kind == InsightKind.overspending)
        .toList();

    expect(overspending, hasLength(1));
    expect(overspending.single.title, 'Groceries nearly at budget');
    expect(overspending.single.tone, InsightTone.warning);
    expect(overspending.single.detail, contains('95%'));
  });

  test('spending under 90% of a budget produces no overspending insight',
      () async {
    await db.setBudget('Groceries', 1000);
    await _add(db, 'E1', TxType.till, 800, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 2));

    expect(
      (await _insights(db)).where((i) => i.kind == InsightKind.overspending),
      isEmpty,
    );
  });

  test('forecast projects month-end spend from the run rate', () async {
    await db.setBudget('Transport', 1000);
    await _add(db, 'E1', TxType.till, 600, 'UBER', 'Transport',
        DateTime(2026, 12, 15));

    final forecast = (await _insights(db))
        .where((i) => i.kind == InsightKind.forecast)
        .toList();

    expect(forecast, hasLength(1));
    expect(forecast.single.title, 'Month-end forecast: Transport');
    expect(forecast.single.amount, greaterThan(1000));
    expect(forecast.single.tone, InsightTone.danger);
    expect(forecast.single.body, contains('likely to reach'));
  });

  test('unusual payment is detected against the payee median', () async {
    await _add(db, 'U1', TxType.till, 100, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 1));
    await _add(db, 'U2', TxType.till, 110, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 2));
    await _add(db, 'U3', TxType.till, 120, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 3));
    await _add(db, 'U4', TxType.till, 5000, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 10));

    final unusual = (await _insights(db))
        .where((i) => i.kind == InsightKind.unusualTransaction)
        .toList();

    expect(unusual, hasLength(1));
    expect(unusual.single.id, 'unusual:U4');
    expect(unusual.single.amount, 5000);
    expect(unusual.single.title, contains('SUPERSHOP'));
    expect(unusual.single.body, contains('usual'));
    expect(unusual.single.tone, InsightTone.warning);
  });

  test('stable monthly charges are detected as subscriptions', () async {
    await _add(db, 'S1', TxType.till, 500, 'NETFLIX', 'Subscriptions',
        DateTime(2026, 8, 20));
    await _add(db, 'S2', TxType.till, 500, 'NETFLIX', 'Subscriptions',
        DateTime(2026, 9, 20));
    await _add(db, 'S3', TxType.till, 500, 'NETFLIX', 'Subscriptions',
        DateTime(2026, 10, 20));
    await _add(db, 'S4', TxType.till, 500, 'NETFLIX', 'Subscriptions',
        DateTime(2026, 11, 20));

    final subscriptions = (await _insights(db))
        .where((i) => i.kind == InsightKind.subscription)
        .toList();

    expect(subscriptions, hasLength(1));
    expect(subscriptions.single.title, contains('NETFLIX'));
    expect(subscriptions.single.amount, 500);
    expect(subscriptions.single.body, contains('monthly'));
    expect(subscriptions.single.body, contains('a year'));
    expect(subscriptions.single.detail, contains('4 payments'));
  });

  test('fee tips cover Fuliza interest and the largest non-Fuliza fee',
      () async {
    await _add(
        db, 'F1', TxType.till, 200, 'M-PESA', 'Fees', DateTime(2026, 12, 1),
        fee: 30);
    await _add(db, 'F2', TxType.paybill, 500, 'BETPLACE', 'Fees',
        DateTime(2026, 12, 2),
        fee: 100);
    await _add(db, 'F3', TxType.fuliza, 1000, null, 'Loans & Fuliza',
        DateTime(2026, 12, 3),
        fee: 50);

    final feeTips = (await _insights(db))
        .where((i) => i.kind == InsightKind.feeTip)
        .toList();

    expect(feeTips, hasLength(2));
    expect(
        feeTips.any((i) => i.title.contains('Fuliza interest cost')), isTrue);
    expect(feeTips.any((i) => i.title.contains('Paybill fees cost')), isTrue);
    expect(feeTips.first.tone, isNot(InsightTone.danger));
  });

  test('insight ids are stable across recomputations', () async {
    await _add(db, 'E1', TxType.till, 1200, 'SUPERSHOP', 'Groceries',
        DateTime(2026, 12, 2));
    await db.setBudget('Groceries', 1000);

    final first = (await _insights(db)).map((i) => i.id).toList();
    final second = (await _insights(db)).map((i) => i.id).toList();

    expect(second, first);
    expect(first, isNotEmpty);
  });
}

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';

MpesaTransaction tx(String code, String counterparty, {DateTime? at}) {
  return MpesaTransaction(
    code: code,
    type: TxType.till,
    amount: 100,
    counterparty: counterparty,
    timestamp: at ?? DateTime(2026, 12, 10, 12),
    raw: 'raw $code',
  );
}

void main() {
  late AppDb db;

  setUp(() {
    db = AppDb(executor: NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seed(String code, String who, String category) {
    return db.addTransaction(tx(code, who), category, DateTime(2026, 12, 10));
  }

  Map<String, TxRow> byCode(List<TxRow> rows) =>
      {for (final r in rows) r.code: r};

  test('addTransaction dedupes on the transaction code', () async {
    expect(
        await db.addTransaction(
            tx('A', 'NAIVAS'), 'Groceries', DateTime(2026, 12, 10)),
        isTrue);
    expect(
        await db.addTransaction(
            tx('A', 'NAIVAS'), 'Groceries', DateTime(2026, 12, 10)),
        isFalse);
    expect(await db.all(), hasLength(1));
  });

  test('setCategory locks the row, writes a rule and backfills the payee',
      () async {
    await seed('A', 'NAIVAS', 'Uncategorized');
    await seed('B', 'NAIVAS', 'Uncategorized');
    await seed('C', 'KPLC', 'Utilities');

    await db.setCategory('A', 'Shopping');

    final rows = byCode(await db.all());
    expect(rows['A']!.category, 'Shopping');
    expect(rows['A']!.categoryLocked, isTrue);
    expect(rows['B']!.category, 'Shopping');
    expect(rows['C']!.category, 'Utilities');

    expect((await db.learnedRules())['naivas'], 'Shopping');
  });

  test('setCategory with learn:false locks without creating a rule', () async {
    await seed('A', 'NAIVAS', 'Uncategorized');
    await db.setCategory('A', 'Shopping', learn: false);
    expect(await db.ruleList(), isEmpty);
    expect((await db.all()).single.categoryLocked, isTrue);
  });

  test('ruleList lists rules with usage counts, most used first', () async {
    await seed('A', 'NAIVAS', 'Uncategorized');
    await seed('B', 'NAIVAS', 'Uncategorized');
    await seed('C', 'KPLC', 'Uncategorized');
    await db.setCategory('A', 'Shopping');
    await db.setCategory('C', 'Utilities');

    final rules = await db.ruleList();
    expect(rules.map((r) => r.pattern).toList(), ['naivas', 'kplc']);
    expect(rules.first.uses, 2);
    expect(rules.first.category, 'Shopping');
    expect(rules.last.uses, 1);
    expect(rules.last.category, 'Utilities');
  });

  test('updateRule re-categorises uncategorised rows and leaves locked ones',
      () async {
    await seed('A', 'NAIVAS', 'Uncategorized');
    await seed('B', 'NAIVAS', 'Uncategorized');
    await seed('C', 'NAIVAS', 'Other');
    await db.setCategory('C', 'Groceries', learn: false);

    final moved = await db.updateRule('NAIVAS', 'Transport');

    expect(moved, 2);
    final rows = byCode(await db.all());
    expect(rows['A']!.category, 'Transport');
    expect(rows['B']!.category, 'Transport');
    expect(rows['C']!.category, 'Groceries');
    expect(rows['C']!.categoryLocked, isTrue);
    expect((await db.learnedRules())['naivas'], 'Transport');
  });

  test('deleteRule removes the rule and keeps stored categories', () async {
    await seed('A', 'NAIVAS', 'Uncategorized');
    await db.setCategory('A', 'Shopping');

    expect(await db.deleteRule('naivas'), isTrue);
    expect(await db.ruleList(), isEmpty);
    expect((await db.all()).single.category, 'Shopping');
    expect(await db.deleteRule('naivas'), isFalse);
  });

  test('setCategoriesBulk updates unlocked rows and skips locked ones',
      () async {
    await seed('A', 'NAIVAS', 'Uncategorized');
    await seed('B', 'KPLC', 'Uncategorized');
    await seed('C', 'SAFARICOM', 'Uncategorized');
    await db.setCategory('C', 'Utilities', learn: false);

    final result =
        await db.setCategoriesBulk(['A', 'B', 'C', 'missing'], 'Transport');

    expect(result, (2, 1));
    final rows = byCode(await db.all());
    expect(rows['A']!.category, 'Transport');
    expect(rows['B']!.category, 'Transport');
    expect(rows['C']!.category, 'Utilities');
    expect(rows.containsKey('missing'), isFalse);
  });

  test('setCategoriesBulk is a no-op for empty input', () async {
    expect(await db.setCategoriesBulk(const [], 'Other'), (0, 0));
  });

  test('setCategoriesBulk with only locked rows updates nothing', () async {
    await seed('A', 'NAIVAS', 'Uncategorized');
    await db.setCategory('A', 'Groceries', learn: false);
    expect(await db.setCategoriesBulk(['A'], 'Transport'), (0, 1));
    expect((await db.all()).single.category, 'Groceries');
  });
}

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/settings/json_backup.dart';

Future<void> seed(
  AppDb db,
  String code,
  TxType type,
  double amount,
  DateTime at, {
  String? counterparty,
  String category = 'Groceries',
  String? raw,
}) {
  return db.addTransaction(
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      counterparty: counterparty,
      timestamp: at,
      raw: raw ?? 'raw $code',
    ),
    category,
    at,
  );
}

void main() {
  late AppDb db;

  setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('build -> JSON -> decode -> merge restores everything and is idempotent',
      () async {
    await seed(db, 'A1', TxType.sent, 1200, DateTime(2026, 12, 2, 10),
        counterparty: 'NAIVAS SUPERMARKET');
    await seed(db, 'A2', TxType.received, 5000, DateTime(2026, 12, 3, 12),
        counterparty: 'SALOM', category: 'Income');
    await db.setBudget('Groceries', 2000);
    await db.setCategory('A1', 'Transport'); // learns a rule and locks the row

    final root = await const JsonBackupBuilder().buildRoot(db);
    expect(root['format'], kJsonBackupFormat);
    expect(root['version'], kJsonBackupVersion);
    expect(root['transactions'], hasLength(2));
    expect(root['budgets'], hasLength(1));
    expect(root['rules'], hasLength(1));

    final json = await const JsonBackupBuilder().encode(root);
    final decoded = await const JsonBackupDecoder().decode(json);
    expect(decoded['format'], kJsonBackupFormat);
    expect(decoded['transactions'], hasLength(2));

    final target = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(target.close);

    final first =
        await applyJsonBackup(target, decoded, mode: RestoreMode.merge);
    expect(first.mode, RestoreMode.merge);
    expect(first.addedTransactions, 2);
    expect(first.addedBudgets, 1);
    expect(first.addedRules, 1);
    expect((await target.all()).map((t) => t.code).toSet(), {'A1', 'A2'});
    expect((await target.budgetMap())['Groceries'], 2000);
    // The category correction travelled with the transaction.
    expect((await target.transactionByCode('A1'))!.category, 'Transport');

    final second =
        await applyJsonBackup(target, decoded, mode: RestoreMode.merge);
    expect(second.addedTransactions, 0);
    expect(second.skippedTransactions, 2);
    expect(second.addedBudgets, 0);
    expect(second.addedRules, 0);
    expect((await target.all()), hasLength(2));
  });

  test('merge keeps existing rows and only adds what is missing', () async {
    await seed(db, 'A1', TxType.sent, 1200,
        DateTime(2026, 12, 2, 10), counterparty: 'NAIVAS');
    await seed(db, 'A2', TxType.received, 300,
        DateTime(2026, 12, 4, 10), counterparty: 'SALOM', category: 'Income');
    final root = await const JsonBackupBuilder().buildRoot(db);
    final decoded = await const JsonBackupDecoder().decode(
      await const JsonBackupBuilder().encode(root),
    );

    final target = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(target.close);
    // Same receipt with different data plus a different budget: both must survive.
    await seed(target, 'A1', TxType.sent, 999, DateTime(2026, 12, 2, 11),
        counterparty: 'OTHER');
    await target.setBudget('Groceries', 500);

    final result =
        await applyJsonBackup(target, decoded, mode: RestoreMode.merge);
    expect(result.addedTransactions, 1); // only A2
    expect(result.skippedTransactions, 1); // A1 kept
    expect((await target.transactionByCode('A1'))!.amount, 999);
    expect((await target.transactionByCode('A1'))!.counterparty, 'OTHER');
    expect((await target.budgetMap())['Groceries'], 500);
    expect((await target.all()).map((t) => t.code).toSet(), {'A1', 'A2'});
  });

  test('overwrite replaces the database with the backup contents', () async {
    await seed(db, 'A1', TxType.sent, 1200, DateTime(2026, 12, 2, 10),
        counterparty: 'NAIVAS');
    final decoded = await const JsonBackupDecoder().decode(
      await const JsonBackupBuilder()
          .encode(await const JsonBackupBuilder().buildRoot(db)),
    );

    final target = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(target.close);
    await seed(target, 'OLD1', TxType.sent, 999, DateTime(2026, 1, 1, 9),
        counterparty: 'GONE');

    final result =
        await applyJsonBackup(target, decoded, mode: RestoreMode.overwrite);
    expect(result.mode, RestoreMode.overwrite);
    expect(result.addedTransactions, 1);
    expect(result.skippedTransactions, 0);
    expect((await target.all()).map((t) => t.code).toSet(), {'A1'});
    expect(await target.transactionByCode('OLD1'), isNull);
  });

  test('rejects corrupt JSON, non-object roots, wrong format and schema',
      () async {
    final good = await const JsonBackupDecoder().decode(
      await const JsonBackupBuilder().encode(
        await const JsonBackupBuilder().buildRoot(db),
      ),
    );

    await expectLater(
      const JsonBackupDecoder().decode('{not json'),
      throwsA(isA<JsonBackupException>()),
    );
    await expectLater(
      const JsonBackupDecoder().decode('[]'),
      throwsA(isA<JsonBackupException>()),
    );

    await expectLater(
      applyJsonBackup(db, {...good, 'format': 'something-else'},
          mode: RestoreMode.merge),
      throwsA(isA<JsonBackupException>()),
    );
    await expectLater(
      applyJsonBackup(db, {...good, 'schemaVersion': 1},
          mode: RestoreMode.merge),
      throwsA(isA<JsonBackupException>()),
    );
    await expectLater(
      applyJsonBackup(db, {...good, 'transactions': 'nope'},
          mode: RestoreMode.merge),
      throwsA(isA<JsonBackupException>()),
    );
  });

  test('filtered builds only the selected rows and records the filter',
      () async {
    await seed(db, 'IN1', TxType.sent, 100, DateTime(2026, 12, 5, 10),
        counterparty: 'NAIVAS', category: 'Groceries');
    await seed(db, 'IN2', TxType.sent, 200, DateTime(2026, 12, 6, 10),
        counterparty: 'KPLC', category: 'Utilities');
    await seed(db, 'OUT', TxType.sent, 300, DateTime(2026, 11, 30, 10),
        counterparty: 'OLD', category: 'Groceries');
    await seed(db, 'OTHER', TxType.sent, 400, DateTime(2026, 12, 7, 10),
        counterparty: 'OTHER', category: 'Transport');

    final root = await const JsonBackupBuilder().buildRoot(
      db,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
      category: 'Groceries',
    );
    final codes =
        (root['transactions'] as List).map((e) => e['code'] as String).toSet();
    expect(codes, {'IN1'});
    expect(root['filterFrom'], isNotNull);
    expect(root['filterTo'], isNotNull);
    expect(root['filterCategory'], 'Groceries');
  });

  test('large payloads take the isolate path and round-trip verbatim',
      () async {
    final big = 'x' * 200000;
    await seed(db, 'BIG', TxType.sent, 100, DateTime(2026, 12, 8, 10),
        counterparty: 'NAIVAS', raw: big);

    final json = await const JsonBackupBuilder()
        .encode(await const JsonBackupBuilder().buildRoot(db));
    expect(json.length, greaterThan(128 * 1024)); // forces the isolate path
    final decoded = await const JsonBackupDecoder().decode(json);
    final target = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(target.close);

    final result =
        await applyJsonBackup(target, decoded, mode: RestoreMode.merge);
    expect(result.addedTransactions, 1);
    expect((await target.transactionByCode('BIG'))!.raw, big);
  });
}

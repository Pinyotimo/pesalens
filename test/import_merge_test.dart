import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/settings/export_backup.dart';

Future<void> seed(
  AppDb db,
  String code,
  TxType type,
  double amount,
  DateTime at, {
  String? counterparty,
  String category = 'Groceries',
}) {
  return db.addTransaction(
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      counterparty: counterparty,
      timestamp: at,
      raw: 'raw $code',
    ),
    category,
    at,
  );
}

void main() {
  test('mergeDatabaseBackup adds missing rows and never overwrites live data',
      () async {
    final directory = await Directory.systemTemp.createTemp('mpesa_merge_');
    addTearDown(() => directory.delete(recursive: true));

    final source = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(source.close);
    await seed(source, 'BKP1', TxType.sent, 1200, DateTime(2026, 11, 3, 10),
        counterparty: 'NAIVAS SUPERMARKET');
    await source.setBudget('Groceries', 5000);
    final bundle =
        await BackupService(source).exportBundle(directory: directory.path);
    expect(bundle.transactionCount, 1);

    final live = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(live.close);
    await seed(live, 'LIVE1', TxType.sent, 500, DateTime(2026, 11, 4, 11),
        counterparty: 'SALOM');
    await live.setBudget('Groceries', 1000);

    final result = await mergeDatabaseBackup(live, bundle.databaseFile.path);
    expect(result.transactions, 1);
    expect(result.budgets, 0); // Groceries already exists in the live DB
    expect(result.totalAdded, 1);
    expect((await live.all()).map((t) => t.code).toSet(), {'LIVE1', 'BKP1'});
    // The live row is untouched, not overwritten by the backup copy.
    expect((await live.transactionByCode('LIVE1'))!.amount, 500);
    expect((await live.transactionByCode('BKP1'))!.amount, 1200);
    expect((await live.budgetMap())['Groceries'], 1000);

    // Merging the same backup twice is a no-op.
    final again = await mergeDatabaseBackup(live, bundle.databaseFile.path);
    expect(again.transactions, 0);
    expect(again.budgets, 0);
    expect(again.totalAdded, 0);
    expect((await live.all()), hasLength(2));
  });

  test('merging a non-database file is rejected', () async {
    final directory = await Directory.systemTemp.createTemp('mpesa_merge_bad_');
    addTearDown(() => directory.delete(recursive: true));
    final bad = File('${directory.path}/notes.db')
      ..writeAsStringSync('not a database');

    final live = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(live.close);

    await expectLater(
      mergeDatabaseBackup(live, bad.path),
      throwsA(isA<BackupException>()),
    );
  });
}

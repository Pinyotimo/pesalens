import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart' as m;
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/settings/export_backup.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

Future<void> addTransaction(
  AppDb db,
  String code,
  m.TxType type,
  double amount, {
  String? counterparty,
  DateTime? timestamp,
  String? note,
}) async {
  final at = timestamp ?? DateTime(2026, 12, 1, 10);
  await db.addTransaction(
    m.MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      counterparty: counterparty,
      timestamp: at,
      raw: 'RAW $code\nwith, comma and "quotes"',
    ),
    type == m.TxType.received ? 'Income' : 'Expense',
    at,
  );
  if (note != null) await db.setNote(code, note);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('CSV export keeps every field and round-trips through a database',
      () async {
    final source = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(source.close);

    await addTransaction(
      source,
      'MPEA1',
      m.TxType.sent,
      250,
      counterparty: 'Me, Inc. "Ltd"',
      timestamp: DateTime(2026, 12, 1, 10),
      note: 'lunch, with "friends"',
    );
    await addTransaction(
      source,
      'MPEA2',
      m.TxType.received,
      5000,
      counterparty: 'SALOUM',
      timestamp: DateTime(2026, 12, 2, 12, 30),
    );

    final rows = await source.all();
    expect(rows, hasLength(2));

    final csv = encodeTransactionsCsv(rows);
    expect(
      csv.startsWith(
        'code,type,amount,fee,balance,counterparty,account,timestamp,'
        'category,bucket,source,note,raw,category_locked\n',
      ),
      isTrue,
    );
    // Commas, quotes and newlines inside a field are quoted/escaped.
    expect(csv, contains('"Me, Inc. ""Ltd"""'));
    expect(csv, contains('lunch, with ""friends"""'));
    expect(csv, contains('"RAW MPEA1\nwith, comma and ""quotes"""'));

    final decoded = decodeTransactionsCsv(csv);
    expect(decoded, hasLength(rows.length));
    for (final original in rows) {
      final copy = decoded.singleWhere((row) => row.code == original.code);
      expect(copy.type, original.type);
      expect(copy.amount, original.amount);
      expect(copy.fee, original.fee);
      expect(copy.balance, original.balance);
      expect(copy.counterparty, original.counterparty);
      expect(copy.account, original.account);
      expect(copy.timestamp, original.timestamp);
      expect(copy.category, original.category);
      expect(copy.bucket, original.bucket);
      expect(copy.source, original.source);
      expect(copy.note, original.note);
      expect(copy.raw, original.raw);
      expect(copy.categoryLocked, original.categoryLocked);
    }

    final target = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(target.close);
    final inserted = await importTransactionsCsv(target, csv);
    expect(inserted, rows.length);

    final restored = await target.all();
    expect(restored.map((row) => row.code).toSet(),
        rows.map((row) => row.code).toSet());
    for (final original in rows) {
      final copy = restored.singleWhere((row) => row.code == original.code);
      expect(copy.amount, original.amount);
      expect(copy.raw, original.raw);
      expect(copy.timestamp, original.timestamp);
      expect(copy.category, original.category);
      expect(copy.bucket, original.bucket);
      expect(copy.source, original.source);
    }
  });

  test('restore rejects a backup with an incompatible schema version',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('mpesa_backup_mismatch_');
    addTearDown(() => directory.delete(recursive: true));

    final oldPath = p.join(directory.path, 'old.db');
    final oldDb = sqlite3.open(oldPath);
    oldDb.execute('PRAGMA user_version = 5');
    oldDb.execute(
      'CREATE TABLE transactions (code TEXT PRIMARY KEY, amount REAL)',
    );
    oldDb.dispose();

    final appDb = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(() async => appDb.close());

    await expectLater(
      BackupService(appDb).inspectBackup(oldPath),
      throwsA(isA<IncompatibleBackupException>()),
    );
    await expectLater(
      BackupService(appDb).restoreBackup(oldPath,
          targetPath: p.join(directory.path, 'restored.db')),
      throwsA(isA<IncompatibleBackupException>()),
    );

    try {
      await BackupService(appDb).inspectBackup(oldPath);
      fail('expected an incompatible-version error');
    } on IncompatibleBackupException catch (e) {
      expect(e.backupVersion, 5);
      expect(e.appVersion, appDb.schemaVersion);
      expect(e.message, contains('schema version 5'));
      expect(e.message, contains('version ${appDb.schemaVersion}'));
    }
  });

  test('backup and restore round-trip through a temp file', () async {
    final directory =
        await Directory.systemTemp.createTemp('mpesa_backup_roundtrip_');
    addTearDown(() => directory.delete(recursive: true));

    final source = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(() async => source.close());

    await addTransaction(
      source,
      'MPEA10',
      m.TxType.sent,
      1200,
      counterparty: 'Acme',
      timestamp: DateTime(2026, 11, 3, 9, 15),
    );
    await addTransaction(
      source,
      'MPEA11',
      m.TxType.received,
      300,
      counterparty: 'Salum',
      timestamp: DateTime(2026, 11, 4, 18, 40),
    );
    final sourceRows = await source.all();

    final service = BackupService(source);
    final bundle = await service.exportBundle(directory: directory.path);
    expect(bundle.transactionCount, 2);
    expect(await bundle.csvFile.exists(), isTrue);
    expect(await bundle.databaseFile.exists(), isTrue);
    expect(await bundle.databaseFile.length(), greaterThan(0));

    final inspected = await service.inspectBackup(bundle.databaseFile.path);
    expect(inspected.version, source.schemaVersion);
    expect(inspected.transactionCount, 2);

    final targetPath = p.join(directory.path, 'restored.db');
    final restored = await service.restoreBackup(
      bundle.databaseFile.path,
      targetPath: targetPath,
    );
    expect(restored.transactionCount, 2);

    final targetDb = AppDb.forTesting(NativeDatabase(File(targetPath)));
    addTearDown(() async => targetDb.close());
    final restoredRows = await targetDb.all();
    expect(restoredRows, hasLength(sourceRows.length));
    for (final original in sourceRows) {
      final copy = restoredRows.singleWhere((row) => row.code == original.code);
      expect(copy.type, original.type);
      expect(copy.amount, original.amount);
      expect(copy.fee, original.fee);
      expect(copy.balance, original.balance);
      expect(copy.counterparty, original.counterparty);
      expect(copy.timestamp, original.timestamp);
      expect(copy.category, original.category);
      expect(copy.bucket, original.bucket);
      expect(copy.source, original.source);
      expect(copy.raw, original.raw);
      expect(copy.categoryLocked, original.categoryLocked);
    }
  });

  test('re-importing a CSV does not duplicate transactions', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await addTransaction(db, 'MPEA20', m.TxType.sent, 500,
        counterparty: 'Dedupe');
    final csv = encodeTransactionsCsv(await db.all());

    expect(await importTransactionsCsv(db, csv), 0);
    expect((await db.all()).length, 1);
  });

  test('restore rejects a file that is not a SQLite database', () async {
    final directory =
        await Directory.systemTemp.createTemp('mpesa_backup_notdb_');
    addTearDown(() => directory.delete(recursive: true));
    final textFile = File(p.join(directory.path, 'notes.txt'));
    await textFile.writeAsString('this is not a database');

    final appDb = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(() async => appDb.close());

    await expectLater(
      BackupService(appDb).inspectBackup(textFile.path),
      throwsA(isA<BackupException>()),
    );
  });
}

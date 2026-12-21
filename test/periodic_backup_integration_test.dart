import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart' as m;
import 'package:mpesa_planner/core/notifications/notification_preferences.dart';
import 'package:mpesa_planner/core/backup/periodic_backup_service.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/settings/export_backup.dart'
    show mergeDatabaseBackup;
import 'package:path/path.dart' as p;

m.MpesaTransaction _tx(String code, double amount, DateTime at) =>
    m.MpesaTransaction(
      code: code,
      type: m.TxType.sent,
      amount: amount,
      timestamp: at,
      raw: 'raw $code',
    );

Future<void> _seed(AppDb db, String code, double amount, DateTime at) async {
  expect(await db.addTransaction(_tx(code, amount, at), 'Expense', at), isTrue);
}

void main() {
  test(
      'keeps the newest N complete pairs, removes orphans and leaves manual '
      'exports alone', () async {
    final root = await Directory.systemTemp.createTemp('mpesa_auto_backup_');
    addTearDown(() => root.delete(recursive: true));
    final auto = Directory(p.join(root.path, 'auto_backups'))..createSync();
    final manual = Directory(p.join(root.path, 'manual_exports'))..createSync();
    final manualFile = File(p.join(manual.path, 'manual_backup.db'))
      ..writeAsStringSync('manual');
    // A file the sink does not recognise must not be pruned either.
    File(p.join(auto.path, 'manual_export.db'))
        .writeAsStringSync('also manual');

    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await _seed(db, 'A1', 100, DateTime(2026, 1, 1));
    await _seed(db, 'A2', 200, DateTime(2026, 1, 2));

    final sink = FolderBackupSink(db: db, directory: auto);
    final service = PeriodicBackupService(
      sink: sink,
      clock: () => DateTime(2026, 1, 20),
      retentionCount: 2,
      interval: const Duration(days: 1),
    );

    for (var day = 0; day < 5; day++) {
      final now = DateTime(2026, 1, 1).add(Duration(days: day));
      final result = await service.runIfDue(now: now, force: true);
      expect(result.status, BackupRunStatus.success, reason: result.error);
      // Backups on disk after this run: one more each day, capped at the
      // retention of 2; from day 2 on, exactly one old pair is pruned per run.
      expect(result.retained, day + 1 < 2 ? day + 1 : 2);
      expect(result.deleted, day >= 2 ? 1 : 0);
    }

    final files = (await auto.list().toList())
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('mpesa_'))
        .toList();
    expect(files, hasLength(4), reason: 'two complete pairs');
    expect(await manualFile.exists(), isTrue);
    expect(await File(p.join(auto.path, 'manual_export.db')).exists(), isTrue);

    // A lone CSV from a crashed run is not counted and is removed.
    final orphan =
        File(p.join(auto.path, 'mpesa_transactions_20260109_000000.csv'))
          ..writeAsStringSync('code\n');
    expect(await sink.deleteOrphans(), 1);
    expect(await orphan.exists(), isFalse);

    // A complete auto backup is a valid, restorable database.
    final backups = await sink.list();
    expect(backups, hasLength(2));
    expect(backups.every((b) => b.database.existsSync() && b.csv.existsSync()),
        isTrue);

    final restored = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(restored.close);
    final merge =
        await mergeDatabaseBackup(restored, backups.first.database.path);
    expect(merge.transactions, 2);
    expect((await restored.all()), hasLength(2));

    final again =
        await mergeDatabaseBackup(restored, backups.first.database.path);
    expect(again.totalAdded, 0,
        reason: 'merging twice must not duplicate rows');
  });

  test('keeps the newest backup when two writes share a timestamp', () async {
    final dir = await Directory.systemTemp.createTemp('mpesa_same_stamp_');
    addTearDown(() => dir.delete(recursive: true));

    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime(2026, 3, 4, 12);

    await _seed(db, 'S1', 10, now);
    final sink = FolderBackupSink(db: db, directory: dir);
    final service = PeriodicBackupService(
      sink: sink,
      clock: () => now,
      retentionCount: 1,
    );

    await service.runIfDue(force: true);
    await _seed(db, 'S2', 20, now);
    await service.runIfDue(force: true);

    final backups = await sink.list();
    expect(backups, hasLength(1));
    expect(backups.single.transactionCount, 2,
        reason: 'the later write with the collision suffix must win');
  });

  test('a malformed backup timestamp does not break listing', () async {
    final dir = await Directory.systemTemp.createTemp('mpesa_bad_stamp_');
    addTearDown(() => dir.delete(recursive: true));

    File(p.join(dir.path, 'mpesa_backup_20261340_000000.db'))
        .writeAsStringSync('not a database');
    File(p.join(dir.path, 'mpesa_transactions_20261340_000000.csv'))
        .writeAsStringSync('code\n');

    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final sink = FolderBackupSink(db: db, directory: dir);

    expect(await sink.list(), hasLength(1));
  });

  test('retention clamps a stale preference to the supported range', () async {
    expect(BackupSettings.clampRetention(1),
        NotificationPreferences.kMinRetention);
    expect(BackupSettings.clampRetention(1000),
        NotificationPreferences.kMaxRetention);
    expect(BackupSettings.clampRetention(7), 7);
  });
}

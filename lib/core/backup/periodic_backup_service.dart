import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database.dart';
import '../../features/settings/export_backup.dart'
    show BackupService, decodeTransactionsCsv;
import '../notifications/notification_preferences.dart';

/// One automatic backup: a SQLite snapshot plus the matching transaction CSV.
/// The pair is the unit of retention so a half-written backup can never count
/// as one of the [PeriodicBackupService.retentionCount] kept backups.
class BackupFile {
  const BackupFile({
    required this.database,
    required this.csv,
    required this.createdAt,
    required this.transactionCount,
  });

  final File database;
  final File csv;
  final DateTime createdAt;
  final int transactionCount;
}

/// Writes, lists and deletes automatic backups. The settings screen uses the
/// folder implementation; tests use an in-memory fake.
abstract class BackupSink {
  /// Writes a new backup as of [now] and returns the complete pair.
  Future<BackupFile> write(DateTime now);

  Future<List<BackupFile>> list();

  Future<void> delete(BackupFile backup);

  /// Removes files without their partner (a crashed or partial write). Only
  /// ever called on the automatic-backup folder.
  Future<int> deleteOrphans();
}

/// Writes into a folder using the same [BackupService] as manual exports, so
/// an automatic backup is a normal Pesa Planner backup (and can be restored).
class FolderBackupSink implements BackupSink {
  FolderBackupSink({
    required AppDb db,
    required Directory directory,
    BackupService? backupService,
  })  : _directory = directory,
        _backupService = backupService ?? BackupService(db);

  final Directory _directory;
  final BackupService _backupService;

  static final RegExp _dbName = RegExp(r'^mpesa_backup_(.+)\.db$');
  static final RegExp _csvName = RegExp(r'^mpesa_transactions_(.+)\.csv$');
  static final RegExp _stampName = RegExp(r'^(\d{8}_\d{6})(?:_\d+)?$');

  @override
  Future<BackupFile> write(DateTime now) async {
    await _directory.create(recursive: true);
    final bundle =
        await _backupService.exportBundle(directory: _directory.path);

    // The export names files with the real clock; rename them to a deterministic
    // stamp derived from the injected clock so retention ordering is stable in
    // tests and readable in the folder.
    final stamp = _stampFor(now);
    var targetDb = File(p.join(_directory.path, 'mpesa_backup_$stamp.db'));
    var targetCsv =
        File(p.join(_directory.path, 'mpesa_transactions_$stamp.csv'));
    var suffix = 0;
    while (await targetDb.exists() || await targetCsv.exists()) {
      suffix++;
      // Zero-padded so a later backup always sorts after an earlier collision
      // and retention keeps the newest even when two writes share a stamp.
      final tag = suffix.toString().padLeft(3, '0');
      targetDb = File(p.join(_directory.path, 'mpesa_backup_${stamp}_$tag.db'));
      targetCsv =
          File(p.join(_directory.path, 'mpesa_transactions_${stamp}_$tag.csv'));
    }
    if (!await bundle.databaseFile.exists() || !await bundle.csvFile.exists()) {
      throw StateError('The backup export did not produce a complete pair.');
    }
    await bundle.databaseFile.rename(targetDb.path);
    await bundle.csvFile.rename(targetCsv.path);
    return BackupFile(
      database: targetDb,
      csv: targetCsv,
      createdAt: _parseStamp(stamp) ?? now,
      transactionCount: bundle.transactionCount,
    );
  }

  @override
  Future<List<BackupFile>> list() async {
    if (!await _directory.exists()) return const <BackupFile>[];
    final files = (await _directory.list().toList()).whereType<File>().toList();

    final databases = <String, File>{};
    final csvs = <String, File>{};
    for (final file in files) {
      final name = p.basename(file.path);
      final db = _dbName.firstMatch(name);
      if (db != null) {
        databases[db.group(1)!] = file;
        continue;
      }
      final csv = _csvName.firstMatch(name);
      if (csv != null) csvs[csv.group(1)!] = file;
    }

    final backups = <BackupFile>[];
    for (final entry in databases.entries) {
      final csv = csvs[entry.key];
      if (csv == null) continue;
      int count = 0;
      try {
        count = decodeTransactionsCsv(await csv.readAsString()).length;
      } catch (_) {
        // A corrupt CSV still leaves a usable database; report 0 rather than
        // dropping the pair, and let the restore path reject it if invalid.
      }
      backups.add(BackupFile(
        database: entry.value,
        csv: csv,
        createdAt: _createdAt(entry.key, entry.value),
        transactionCount: count,
      ));
    }
    backups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return backups;
  }

  @override
  Future<void> delete(BackupFile backup) async {
    try {
      if (await backup.database.exists()) await backup.database.delete();
    } catch (_) {
      // The CSV is still a readable export; remove it too so the pair cannot
      // linger as an "orphan" on the next run.
    }
    try {
      if (await backup.csv.exists()) await backup.csv.delete();
    } catch (_) {}
  }

  @override
  Future<int> deleteOrphans() async {
    if (!await _directory.exists()) return 0;
    final files = (await _directory.list().toList()).whereType<File>().toList();
    final databases = <String>{};
    final csvs = <String>{};
    for (final file in files) {
      final name = p.basename(file.path);
      final db = _dbName.firstMatch(name);
      if (db != null) {
        databases.add(db.group(1)!);
        continue;
      }
      final csv = _csvName.firstMatch(name);
      if (csv != null) csvs.add(csv.group(1)!);
    }

    var removed = 0;
    for (final file in files) {
      final name = p.basename(file.path);
      final db = _dbName.firstMatch(name);
      final csv = _csvName.firstMatch(name);
      final stamp = (db ?? csv)?.group(1);
      if (stamp == null) continue;
      final hasDatabase = db != null || databases.contains(stamp);
      final hasCsv = csv != null || csvs.contains(stamp);
      if (hasDatabase && hasCsv) continue;
      try {
        await file.delete();
        removed++;
      } catch (_) {}
    }
    return removed;
  }

  DateTime _createdAt(String stamp, File database) {
    final parsed = _parseStamp(stamp);
    if (parsed != null) return parsed;
    // Suffixed collision names or an unexpected format; fall back to mtime.
    return database.lastModifiedSync();
  }

  static DateTime? _parseStamp(String stamp) {
    final match = _stampName.firstMatch(stamp);
    if (match == null) return null;
    final digits = match.group(1)!;
    if (digits.length != 12) return null;
    int parse(String value) => int.parse(value);
    try {
      return DateTime(
        parse(digits.substring(0, 4)),
        parse(digits.substring(4, 6)),
        parse(digits.substring(6, 8)),
        parse(digits.substring(8, 10)),
        parse(digits.substring(10, 12)),
      );
    } catch (_) {
      // An impossible date (e.g. month 13) is not a backup timestamp; fall
      // back to the file mtime instead of failing the whole listing.
      return null;
    }
  }

  static String _stampFor(DateTime now) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year.toString().padLeft(4, '0')}'
        '${two(now.month)}'
        '${two(now.day)}'
        '_'
        '${two(now.hour)}'
        '${two(now.minute)}'
        '${two(now.second)}';
  }
}

/// Pure retention rule: keep the newest [keep] complete pairs, oldest first
/// when deleting.
abstract final class BackupRetention {
  static List<BackupFile> keepLatest(List<BackupFile> all, int keep) {
    if (keep <= 0) return const <BackupFile>[];
    final sorted = [...all]..sort((a, b) {
        final byTime = b.createdAt.compareTo(a.createdAt);
        if (byTime != 0) return byTime;
        // Same second (or a synthetic clock in tests): the collision suffix is
        // zero-padded, so a later path is the later backup.
        return b.database.path.compareTo(a.database.path);
      });
    return sorted.take(keep).toList();
  }

  static List<BackupFile> toDelete(List<BackupFile> all, int keep) {
    final keepSet = keepLatest(all, keep);
    return all.where((backup) => !keepSet.contains(backup)).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }
}

enum BackupRunStatus { skipped, success, failed }

class BackupRunResult {
  const BackupRunResult({
    required this.status,
    this.backup,
    this.retained = 0,
    this.deleted = 0,
    this.error,
    this.warning,
  });

  final BackupRunStatus status;
  final BackupFile? backup;
  final int retained;
  final int deleted;

  /// Set when the new backup is safe but cleanup did not fully complete (for
  /// example an old file could not be deleted). The run is still a success.
  final String? warning;

  final String? error;

  bool get succeeded => status == BackupRunStatus.success;

  String get message {
    return switch (status) {
      BackupRunStatus.skipped => 'Not due yet.',
      BackupRunStatus.success =>
        'Backup saved with ${backup?.transactionCount ?? 0} transactions; '
            '$retained kept.'
            '${warning == null ? '' : ' ($warning)'}',
      BackupRunStatus.failed => error ?? 'Backup failed.',
    };
  }
}

/// Pure "is the periodic run due" rule, separated so it can be tested directly.
abstract final class BackupSchedule {
  static bool due(
    DateTime now, {
    DateTime? lastRunAt,
    required Duration interval,
  }) {
    if (lastRunAt == null) return true;
    return now.difference(lastRunAt) >= interval;
  }
}

/// Runs a backup when due, keeps only the newest [retentionCount] pairs, and
/// reports success/skipped/failure instead of throwing into the UI.
class PeriodicBackupService {
  PeriodicBackupService({
    required BackupSink sink,
    DateTime Function()? clock,
    this.retentionCount = NotificationPreferences.kDefaultRetention,
    this.interval = const Duration(days: 1),
  })  : _sink = sink,
        _clock = clock ?? DateTime.now;

  final BackupSink _sink;
  final DateTime Function() _clock;
  final Duration interval;

  int retentionCount;

  /// True while a run is in flight, so two app-open/resume events cannot
  /// write a duplicate backup or race the retention delete.
  bool _running = false;

  int get effectiveRetention => retentionCount.clamp(1, 100);

  DateTime get now => _clock();

  Future<BackupRunResult> runIfDue({
    DateTime? now,
    bool force = false,
    DateTime? lastRunAt,
  }) async {
    if (_running) {
      return const BackupRunResult(
        status: BackupRunStatus.failed,
        error: 'A backup is already running.',
      );
    }
    final current = now ?? this.now;
    if (!force &&
        !BackupSchedule.due(current,
            lastRunAt: lastRunAt, interval: interval)) {
      return const BackupRunResult(status: BackupRunStatus.skipped);
    }

    _running = true;
    try {
      // Clear leftovers from an earlier crashed run before adding a new pair
      // so a half-written backup can never be counted by retention.
      await _sink.deleteOrphans();

      final backup = await _sink.write(current);
      final all = await _sink.list();
      final stale = BackupRetention.toDelete(all, effectiveRetention);

      var deleted = 0;
      var failedDeletes = 0;
      for (final old in stale) {
        try {
          await _sink.delete(old);
          deleted++;
        } catch (_) {
          failedDeletes++;
        }
      }

      // Re-list so the reported count is what is actually on disk, not what
      // retention intended when a delete was refused by the platform.
      final remaining = await _sink.list();
      final warning = failedDeletes == 0
          ? null
          : '$failedDeletes old backup(s) could not be removed; '
              'keeping the newest ${remaining.length}.';
      return BackupRunResult(
        status: BackupRunStatus.success,
        backup: backup,
        retained: remaining.length,
        deleted: deleted,
        warning: warning,
      );
    } catch (e) {
      // A failed write may have left one half of a pair; remove it so the
      // next run starts clean. The new backup itself is untouched because it
      // is a complete pair and never matches the orphan rule.
      try {
        await _sink.deleteOrphans();
      } catch (_) {}
      return BackupRunResult(status: BackupRunStatus.failed, error: '$e');
    } finally {
      _running = false;
    }
  }
}

/// Convenience for app startup/tests: the app-private folder used for automatic
/// backups. Manual backups are not written here, so retention can never touch
/// them.
Future<Directory> defaultAutoBackupDirectory() async {
  final documents = await getApplicationDocumentsDirectory();
  return Directory(p.join(documents.path, 'auto_backups'));
}

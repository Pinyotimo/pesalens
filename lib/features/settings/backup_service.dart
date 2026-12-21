import 'dart:io';

import 'package:drift/drift.dart'
    show OpeningDetails, QueryExecutor, QueryExecutorUser;
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database.dart';

import 'backup_csv.dart';

/// A backup bundle ready to share: the transaction CSV and a consistent copy
/// of the whole SQLite database.
class BackupBundle {
  const BackupBundle({
    required this.csvFile,
    required this.databaseFile,
    required this.transactionCount,
  });

  final File csvFile;
  final File databaseFile;
  final int transactionCount;
}

/// What [BackupService.inspectBackup] found in a backup file.
class BackupInfo {
  const BackupInfo({required this.version, required this.transactionCount});

  final int version;
  final int transactionCount;
}

/// A backup could not be read or is not a Pesa Planner database.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The backup was written by a different schema version than this build uses.
class IncompatibleBackupException extends BackupException {
  IncompatibleBackupException({
    required this.backupVersion,
    required this.appVersion,
  }) : super(_message(backupVersion, appVersion));

  final int backupVersion;
  final int appVersion;

  static String _message(int backupVersion, int appVersion) =>
      'This backup is from schema version $backupVersion, but this build of '
      'Pesa Planner uses version $appVersion. Only backups made by this '
      'version can be restored.';
}

/// Exports every transaction as CSV and a consistent snapshot of the database.
class BackupService {
  BackupService(this.db);

  final AppDb db;

  /// The CSV plus a copy of the whole database (all tables, not only
  /// transactions), so categories, budgets, tags and holdings survive.
  Future<BackupBundle> exportBundle({required String directory}) async {
    final rows = await db.all();
    final stamp = backupTimestamp();
    final csvFile = File(p.join(directory, 'mpesa_transactions_$stamp.csv'));
    final databaseFile = File(p.join(directory, 'mpesa_backup_$stamp.db'));

    await csvFile.writeAsString(encodeTransactionsCsv(rows), flush: true);
    // VACUUM INTO writes a consistent snapshot even while the app has the
    // database open, and preserves user_version.
    await db.customStatement('VACUUM INTO ${_sqlString(databaseFile.path)}');

    return BackupBundle(
      csvFile: csvFile,
      databaseFile: databaseFile,
      transactionCount: rows.length,
    );
  }

  /// Reads [path] without modifying it and checks that it is a Pesa Planner
  /// database at the schema version this build understands.
  Future<BackupInfo> inspectBackup(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const BackupException('That backup file no longer exists.');
    }

    // Read the header before opening the file: the schema version lives in
    // bytes 60..63, so a backup from another schema is rejected without any
    // chance of drift running migrations against it.
    final fileHandle = await file.open();
    List<int> header;
    try {
      header = await fileHandle.read(64);
    } finally {
      await fileHandle.close();
    }
    if (header.length < 64 ||
        String.fromCharCodes(header.sublist(0, 16)) != 'SQLite format 3\x00') {
      throw const BackupException('That file is not a SQLite database.');
    }
    final headerVersion = _readUint32(header, 60);
    if (headerVersion != db.schemaVersion) {
      throw IncompatibleBackupException(
        backupVersion: headerVersion,
        appVersion: db.schemaVersion,
      );
    }

    final database = NativeDatabase(file, enableMigrations: false);
    await database.ensureOpen(_ReadOnlyUser(db.schemaVersion));
    try {
      final versionRows = await database.runSelect('PRAGMA user_version', []);
      final version = versionRows.first['user_version'] as int? ?? 0;
      if (version != db.schemaVersion) {
        throw IncompatibleBackupException(
          backupVersion: version,
          appVersion: db.schemaVersion,
        );
      }

      final tableRows = await database.runSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
        [],
      );
      final tables =
          tableRows.map((row) => row['name'] as String? ?? '').toSet();
      if (!tables.contains('transactions')) {
        throw const BackupException(
          'That file is not a Pesa Planner database '
          '(it has no transactions table).',
        );
      }

      final countRows = await database.runSelect(
        'SELECT COUNT(*) AS c FROM transactions',
        [],
      );
      return BackupInfo(
        version: version,
        transactionCount: countRows.first['c'] as int? ?? 0,
      );
    } on IncompatibleBackupException {
      rethrow;
    } catch (e) {
      throw const BackupException(
        'That file is not a readable Pesa Planner database.',
      );
    } finally {
      await database.close();
    }
  }

  /// Validates [backupPath] again and replaces [targetPath] with its contents.
  /// The caller should close the live database first so no connection keeps
  /// the old file open; the app must then be restarted to load the backup.
  Future<BackupInfo> restoreBackup(
    String backupPath, {
    required String targetPath,
  }) async {
    final info = await inspectBackup(backupPath);
    final bytes = await File(backupPath).readAsBytes();

    final temp = File('$targetPath.restoring-${backupTimestamp()}');
    await temp.writeAsBytes(bytes, flush: true);
    try {
      final target = File(targetPath);
      if (await target.exists()) await target.delete();
      await temp.rename(targetPath);
    } catch (_) {
      try {
        await temp.delete();
      } catch (_) {}
      rethrow;
    }
    return info;
  }

  /// Absolute path of the app's own database file.
  ///
  /// Mirrors `AppDb._open()` in data/database.dart: the application documents
  /// directory and the file name `mpesa.db`. Keep the two in sync if the
  /// database location ever moves.
  Future<String> liveDatabasePath() async {
    final directory = await getApplicationDocumentsDirectory();
    return p.join(directory.path, 'mpesa.db');
  }
}

String _sqlString(String value) => "'${value.replaceAll("'", "''")}'";

int _readUint32(List<int> bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

/// Opens a backup just enough to read its schema, without running the app's
/// migrations (the header check already rejected other schema versions).
class _ReadOnlyUser implements QueryExecutorUser {
  _ReadOnlyUser(this._schemaVersion);

  final int _schemaVersion;

  @override
  int get schemaVersion => _schemaVersion;

  @override
  Future<void> beforeOpen(
      QueryExecutor executor, OpeningDetails details) async {}
}

String backupTimestamp() => DateTime.now()
    .toUtc()
    .toIso8601String()
    .replaceAll(':', '')
    .replaceAll('.', '');

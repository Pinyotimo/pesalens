import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show InsertMode, OpeningDetails, QueryExecutor, QueryExecutorUser, Value;
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../import/statement_preview.dart';
import '../import/statement_preview_screen.dart';
import 'json_backup.dart';

/// Header of the transaction CSV export. The order is part of the file format:
/// [decodeTransactionsCsv] reads columns by these names.
const List<String> kTransactionCsvHeaders = <String>[
  'code',
  'type',
  'amount',
  'fee',
  'balance',
  'counterparty',
  'account',
  'timestamp',
  'category',
  'bucket',
  'source',
  'note',
  'raw',
  'category_locked',
];

/// One row of a transaction CSV export, typed so it can be written back.
class CsvTransaction {
  const CsvTransaction({
    required this.code,
    required this.type,
    required this.amount,
    required this.fee,
    required this.balance,
    required this.counterparty,
    required this.account,
    required this.timestamp,
    required this.category,
    required this.bucket,
    required this.source,
    required this.note,
    required this.raw,
    this.categoryLocked = false,
  });

  final String code;
  final String type;
  final double amount;
  final double fee;
  final double? balance;
  final String? counterparty;
  final String? account;
  final DateTime timestamp;
  final String category;
  final String bucket;
  final String source;
  final String? note;
  final String raw;
  final bool categoryLocked;
}

/// A CSV export plus how many rows it holds.
class CsvExport {
  const CsvExport(this.csv, this.transactionCount);

  final String csv;
  final int transactionCount;
}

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

/// Encodes [rows] as RFC 4180 CSV. Null optional fields become empty cells.
String encodeTransactionsCsv(List<TxRow> rows) {
  final out = StringBuffer()
    ..write(kTransactionCsvHeaders.join(','))
    ..write('\n');
  for (final row in rows) {
    out.write([
      row.code,
      row.type,
      _number(row.amount),
      _number(row.fee),
      row.balance == null ? '' : _number(row.balance!),
      row.counterparty ?? '',
      row.account ?? '',
      row.timestamp.toIso8601String(),
      row.category,
      row.bucket,
      row.source,
      row.note ?? '',
      row.raw,
      row.categoryLocked ? '1' : '0',
    ].map(_csvField).join(','));
    out.write('\n');
  }
  return out.toString();
}

/// Reads a CSV produced by [encodeTransactionsCsv] (or a compatible export).
List<CsvTransaction> decodeTransactionsCsv(String csv) {
  final rows = _parseCsv(csv);
  if (rows.isEmpty) throw const FormatException('The CSV file is empty.');

  final header = rows.first;
  final index = <String, int>{
    for (var i = 0; i < header.length; i++) header[i].trim(): i,
  };
  for (final column in kTransactionCsvHeaders) {
    if (!index.containsKey(column)) {
      throw FormatException('Missing column "$column" in the CSV file.');
    }
  }

  final parsed = <CsvTransaction>[];
  for (var r = 1; r < rows.length; r++) {
    final row = rows[r];
    if (row.every((cell) => cell.trim().isEmpty)) continue;

    String? cell(String column) {
      final i = index[column]!;
      return i < row.length ? row[i] : null;
    }

    final code = (cell('code') ?? '').trim();
    if (code.isEmpty) continue;

    parsed.add(CsvTransaction(
      code: code,
      type: (cell('type') ?? '').trim().isEmpty
          ? 'unknown'
          : cell('type')!.trim(),
      amount: _parseDouble(cell('amount'), 'amount', r),
      fee: _parseDouble(cell('fee'), 'fee', r),
      balance: _parseOptionalDouble(cell('balance'), r),
      counterparty: _nullableCell(cell('counterparty')),
      account: _nullableCell(cell('account')),
      timestamp: DateTime.parse(_required(cell('timestamp'), 'timestamp', r)),
      category: _required(cell('category'), 'category', r),
      bucket: _required(cell('bucket'), 'bucket', r),
      source: _required(cell('source'), 'source', r),
      note: _nullableCell(cell('note')),
      raw: cell('raw') ?? '',
      categoryLocked: (cell('category_locked') ?? '0').trim() == '1',
    ));
  }
  return parsed;
}

/// Writes [rows] into [db] (skipping transaction codes that already exist).
/// Returns how many rows were inserted.
Future<int> importTransactionsCsv(AppDb db, String csv) async {
  final rows = decodeTransactionsCsv(csv);
  final before = (await db.select(db.transactions).get()).length;
  await db.transaction(() async {
    for (final row in rows) {
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              code: row.code,
              type: row.type,
              amount: row.amount,
              fee: Value(row.fee),
              balance: Value(row.balance),
              counterparty: Value(row.counterparty),
              account: Value(row.account),
              timestamp: row.timestamp,
              category: Value(row.category),
              bucket: Value(row.bucket),
              source: Value(row.source),
              note: Value(row.note),
              raw: row.raw,
              categoryLocked: Value(row.categoryLocked),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  });
  final after = (await db.select(db.transactions).get()).length;
  return after - before;
}

/// Exports every transaction as CSV and a consistent snapshot of the database.
class BackupService {
  BackupService(this.db);

  final AppDb db;

  /// The CSV plus a copy of the whole database (all tables, not only
  /// transactions), so categories, budgets, tags and holdings survive.
  Future<BackupBundle> exportBundle({required String directory}) async {
    final rows = await db.all();
    final stamp = _timestamp();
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

    final temp = File('$targetPath.restoring-${_timestamp()}');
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

String _number(double value) => value.toString();

String _csvField(String value) {
  final needsQuotes = value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r');
  final escaped = value.replaceAll('"', '""');
  return needsQuotes ? '"$escaped"' : escaped;
}

String _sqlString(String value) => "'${value.replaceAll("'", "''")}'";

String? _nullableCell(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : value;
}

String _required(String? value, String column, int row) {
  if (value == null || value.isEmpty) {
    throw FormatException('Row $row: missing "$column".');
  }
  return value;
}

double _parseDouble(String? value, String column, int row) {
  if (value == null || value.isEmpty) {
    throw FormatException('Row $row: missing "$column".');
  }
  final parsed = double.tryParse(value);
  if (parsed == null) {
    throw FormatException('Row $row: "$column" is not a number: "$value".');
  }
  return parsed;
}

double? _parseOptionalDouble(String? value, int row) {
  if (value == null || value.isEmpty) return null;
  final parsed = double.tryParse(value);
  if (parsed == null) {
    throw FormatException('Row $row: "balance" is not a number: "$value".');
  }
  return parsed;
}

/// Minimal RFC 4180 reader: quoted fields may contain commas, quotes and
/// newlines; "" inside a quoted field is a literal quote.
List<List<String>> _parseCsv(String input) {
  final rows = <List<String>>[];
  final row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  var i = 0;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    row.add(field.toString());
    field.clear();
    rows.add(List<String>.from(row));
    row.clear();
  }

  while (i < input.length) {
    final char = input[i];
    if (inQuotes) {
      if (char == '"') {
        if (i + 1 < input.length && input[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(char);
      }
    } else if (char == '"') {
      inQuotes = true;
    } else if (char == ',') {
      endField();
    } else if (char == '\n') {
      endRow();
    } else if (char == '\r') {
      if (i + 1 < input.length && input[i + 1] == '\n') i++;
      endRow();
    } else {
      field.write(char);
    }
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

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

String _timestamp() => DateTime.now()
    .toUtc()
    .toIso8601String()
    .replaceAll(':', '')
    .replaceAll('.', '');

// ---------------------------------------------------------------------------
// Filtered exports and database merge
// ---------------------------------------------------------------------------

/// A file written for the system share sheet.
class ExportedFile {
  const ExportedFile({
    required this.file,
    required this.transactionCount,
    required this.format,
  });

  final File file;
  final int transactionCount;
  final String format;
}

/// Writes a CSV of only the transactions in the chosen range/category.
Future<ExportedFile> writeFilteredCsvExport(
  AppDb db, {
  DateTime? from,
  DateTime? to,
  String? category,
  required String directory,
}) async {
  final rows = await db.filteredTransactions(
    from: from,
    to: to,
    category: category,
  );
  final file = File(p.join(
    directory,
    'mpesa_transactions_${_timestamp()}_filtered.csv',
  ));
  await file.writeAsString(encodeTransactionsCsv(rows), flush: true);
  return ExportedFile(file: file, transactionCount: rows.length, format: 'CSV');
}

/// Writes a JSON backup (full settings + the filtered transactions) for the
/// chosen range/category. Encoding happens in an isolate.
Future<ExportedFile> writeFilteredJsonExport(
  AppDb db, {
  DateTime? from,
  DateTime? to,
  String? category,
  required String directory,
}) async {
  final builder = const JsonBackupBuilder();
  final root = await builder.buildRoot(
    db,
    from: from,
    to: to,
    category: category,
  );
  final json = await builder.encode(root);
  final data = JsonBackupData.parse(root, appSchemaVersion: db.schemaVersion);
  final file = File(p.join(
    directory,
    'mpesa_backup_${_timestamp()}_filtered.json',
  ));
  await file.writeAsString(json, flush: true);
  return ExportedFile(
    file: file,
    transactionCount: data.transactions.length,
    format: 'JSON',
  );
}

/// Writes a PDF of only the transactions in the chosen range/category.
Future<ExportedFile> writeFilteredPdfExport(
  AppDb db, {
  DateTime? from,
  DateTime? to,
  String? category,
  required String directory,
}) async {
  final rows = await db.filteredTransactions(
    from: from,
    to: to,
    category: category,
  );
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      build: (context) => [
        pw.Header(level: 0, text: 'Pesa Planner export'),
        pw.Text(
          '${rows.length} transaction'
          '${rows.length == 1 ? '' : 's'}'
          '${from != null ? ' from ${DateFormat('d MMM y').format(from)}' : ''}'
          '${to != null ? ' to ${DateFormat('d MMM y').format(to)}' : ''}'
          '${category != null ? ' · $category' : ''}',
          style: pw.TextStyle(fontSize: 11),
        ),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: ['Date', 'Type', 'Amount', 'Category', 'Counterparty'],
          data: [
            for (final row in rows)
              [
                DateFormat('d MMM y').format(row.timestamp),
                row.type,
                row.amount.toStringAsFixed(2),
                row.category,
                row.counterparty ?? '',
              ],
          ],
          border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
          headerStyle:
              pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
          cellStyle: pw.TextStyle(fontSize: 8),
          columnWidths: {
            0: pw.FixedColumnWidth(60),
            1: pw.FixedColumnWidth(60),
            2: pw.FixedColumnWidth(70),
            3: pw.FlexColumnWidth(2),
            4: pw.FlexColumnWidth(2),
          },
        ),
      ],
    ),
  );
  final file = File(p.join(
    directory,
    'mpesa_export_${_timestamp()}_filtered.pdf',
  ));
  await file.writeAsBytes(await doc.save(), flush: true);
  return ExportedFile(
    file: file,
    transactionCount: rows.length,
    format: 'PDF',
  );
}

/// How many rows a merge from a database backup added per table.
class BackupMergeResult {
  BackupMergeResult({
    required this.transactions,
    required this.categories,
    required this.budgets,
    required this.rules,
    required this.tags,
    required this.tagLinks,
    required this.assets,
    required this.holdings,
    required this.tickers,
    required this.deleted,
  });

  int transactions;
  int categories;
  int budgets;
  int rules;
  int tags;
  int tagLinks;
  int assets;
  int holdings;
  int tickers;
  int deleted;

  int get totalAdded =>
      transactions +
      categories +
      budgets +
      rules +
      tags +
      tagLinks +
      assets +
      holdings +
      tickers +
      deleted;

  String get summary => 'Merged $totalAdded row${totalAdded == 1 ? '' : 's'} '
      'from the backup; anything already in Pesa Planner was kept.';
}

/// Adds everything in a database backup that is not already in [live], without
/// changing existing rows. The backup is opened read-only-ish with migrations
/// disabled and closed before returning.
Future<BackupMergeResult> mergeDatabaseBackup(
  AppDb live,
  String backupPath,
) async {
  await BackupService(live).inspectBackup(backupPath);
  final backup = AppDb.forTesting(
    NativeDatabase(File(backupPath), enableMigrations: false),
  );
  try {
    return await live.transaction(() async {
      final result = BackupMergeResult(
        transactions: 0,
        categories: 0,
        budgets: 0,
        rules: 0,
        tags: 0,
        tagLinks: 0,
        assets: 0,
        holdings: 0,
        tickers: 0,
        deleted: 0,
      );

      // Transactions: insert by receipt number; never overwrite a local row.
      final backupRows = await backup.all();
      final codes = backupRows.map((r) => r.code).toList();
      final liveCodes = await _codesIn(live, codes);
      final liveDeleted = await _deletedCodesIn(live, codes);
      for (final row in backupRows) {
        if (liveCodes.contains(row.code) || liveDeleted.contains(row.code)) {
          continue;
        }
        await live.into(live.transactions).insert(
              TransactionsCompanion.insert(
                code: row.code,
                type: row.type,
                amount: row.amount,
                fee: Value(row.fee),
                balance: Value(row.balance),
                counterparty: Value(row.counterparty),
                account: Value(row.account),
                timestamp: row.timestamp,
                category: Value(row.category),
                bucket: Value(row.bucket),
                source: Value(row.source),
                note: Value(row.note),
                raw: row.raw,
                categoryLocked: Value(row.categoryLocked),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        liveCodes.add(row.code);
        result.transactions++;
      }

      // Category rules and budgets keyed by their natural keys.
      final backupRules = await (backup.select(backup.categoryRules).get());
      final liveRules = (await (live.select(live.categoryRules).get()))
          .map((r) => r.pattern)
          .toSet();
      for (final rule in backupRules) {
        if (liveRules.contains(rule.pattern)) continue;
        await live.into(live.categoryRules).insert(
              CategoryRulesCompanion.insert(
                pattern: rule.pattern,
                category: rule.category,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        liveRules.add(rule.pattern);
        result.rules++;
      }

      final backupBudgets = await (backup.select(backup.budgets).get());
      final liveBudgets = (await (live.select(live.budgets).get()))
          .map((b) => b.category)
          .toSet();
      for (final budget in backupBudgets) {
        if (liveBudgets.contains(budget.category)) continue;
        await live.into(live.budgets).insert(
              BudgetsCompanion.insert(
                category: budget.category,
                monthlyLimit: budget.monthlyLimit,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        liveBudgets.add(budget.category);
        result.budgets++;
      }

      final backupCategories =
          await (backup.select(backup.customCategories).get());
      final liveCategories = (await (live.select(live.customCategories).get()))
          .map((c) => c.name)
          .toSet();
      for (final category in backupCategories) {
        if (liveCategories.contains(category.name)) continue;
        await live.into(live.customCategories).insert(
              CustomCategoriesCompanion.insert(name: category.name),
              mode: InsertMode.insertOrIgnore,
            );
        liveCategories.add(category.name);
        result.categories++;
      }

      // Tags: ids are local, so remap by name before copying links.
      final backupTags = await (backup.select(backup.tags).get());
      final liveTags = await (live.select(live.tags).get());
      final liveTagIds = {for (final t in liveTags) t.name: t.id};
      final backupTagNames = {for (final t in backupTags) t.id: t.name};
      for (final tag in backupTags) {
        if (liveTagIds.containsKey(tag.name)) continue;
        final id = await live.into(live.tags).insert(
              TagsCompanion.insert(
                name: tag.name,
                color: Value(tag.color),
                createdAt: tag.createdAt,
              ),
            );
        liveTagIds[tag.name] = id;
        result.tags++;
      }
      final backupLinks = await (backup.select(backup.transactionTags).get());
      for (final link in backupLinks) {
        final tagName = backupTagNames[link.tagId];
        final tagId = tagName == null ? null : liveTagIds[tagName];
        if (tagId == null) continue;
        final before = (await (live.select(live.transactionTags).get())).length;
        await live.into(live.transactionTags).insert(
              TransactionTagsCompanion.insert(code: link.code, tagId: tagId),
              mode: InsertMode.insertOrIgnore,
            );
        final after = (await (live.select(live.transactionTags).get())).length;
        if (after > before) result.tagLinks++;
      }

      final backupAssets = await (backup.select(backup.assets).get());
      final liveAssets =
          (await (live.select(live.assets).get())).map((a) => a.name).toSet();
      for (final asset in backupAssets) {
        if (liveAssets.contains(asset.name)) continue;
        await live.into(live.assets).insert(
              AssetsCompanion.insert(
                name: asset.name,
                kind: asset.kind,
                value: asset.value,
                isLiability: Value(asset.isLiability),
                updatedAt: asset.updatedAt,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        liveAssets.add(asset.name);
        result.assets++;
      }

      final backupHoldings = await (backup.select(backup.stockHoldings).get());
      final liveHoldings = (await (live.select(live.stockHoldings).get()))
          .map((h) => h.symbol)
          .toSet();
      for (final holding in backupHoldings) {
        if (liveHoldings.contains(holding.symbol)) continue;
        await live.into(live.stockHoldings).insert(
              StockHoldingsCompanion.insert(
                symbol: holding.symbol,
                shares: holding.shares,
                avgBuyPrice: holding.avgBuyPrice,
                createdAt: holding.createdAt,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        liveHoldings.add(holding.symbol);
        result.holdings++;
      }

      final backupTickers = await (backup.select(backup.nseTickers).get());
      final liveTickers = (await (live.select(live.nseTickers).get()))
          .map((t) => t.symbol)
          .toSet();
      for (final ticker in backupTickers) {
        if (liveTickers.contains(ticker.symbol)) continue;
        await live.into(live.nseTickers).insert(
              NseTickersCompanion.insert(
                symbol: ticker.symbol,
                name: Value(ticker.name),
                price: ticker.price,
                change: Value(ticker.change),
                changePercent: Value(ticker.changePercent),
                volume: Value(ticker.volume),
                dividendYield: Value(ticker.dividendYield),
                updatedAt: ticker.updatedAt,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        liveTickers.add(ticker.symbol);
        result.tickers++;
      }

      // Receipts the backup had deleted stay deleted only when the live app
      // does not already contain them.
      final backupDeleted =
          await (backup.select(backup.deletedTransactions).get());
      for (final row in backupDeleted) {
        if (liveCodes.contains(row.code) || liveDeleted.contains(row.code)) {
          continue;
        }
        await live.into(live.deletedTransactions).insert(
              DeletedTransactionsCompanion.insert(code: row.code),
              mode: InsertMode.insertOrIgnore,
            );
        liveDeleted.add(row.code);
        result.deleted++;
      }

      return result;
    });
  } finally {
    await backup.close();
  }
}

Future<Set<String>> _codesIn(AppDb db, List<String> codes) async {
  final found = <String>{};
  for (var i = 0; i < codes.length; i += 500) {
    final chunk = codes.sublist(i, (i + 500).clamp(0, codes.length));
    final rows = await (db.select(db.transactions)
          ..where((t) => t.code.isIn(chunk)))
        .get();
    found.addAll(rows.map((r) => r.code));
  }
  return found;
}

Future<Set<String>> _deletedCodesIn(AppDb db, List<String> codes) async {
  final found = <String>{};
  for (var i = 0; i < codes.length; i += 500) {
    final chunk = codes.sublist(i, (i + 500).clamp(0, codes.length));
    final rows = await (db.select(db.deletedTransactions)
          ..where((d) => d.code.isIn(chunk)))
        .get();
    found.addAll(rows.map((r) => r.code));
  }
  return found;
}

// ---------------------------------------------------------------------------
// UI
// ---------------------------------------------------------------------------

/// Export transactions (CSV) and a SQLite snapshot through the system share
/// sheet, and restore a backup with a schema-version check and confirmation.
class ExportBackupScreen extends StatefulWidget {
  const ExportBackupScreen({super.key, required this.db});

  final AppDb db;

  @override
  State<ExportBackupScreen> createState() => _ExportBackupScreenState();
}

class _ExportBackupScreenState extends State<ExportBackupScreen> {
  late final BackupService _service = BackupService(widget.db);

  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  List<String> _categories = const [];
  DateTime? _filteredFrom;
  DateTime? _filteredTo;
  String? _filteredCategory;
  StatementCommitResult? _lastImport;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await widget.db.allCategories();
      if (!mounted) return;
      setState(() => _categories = categories);
    } catch (_) {
      // Category filtering is optional; the full export still works.
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final directory = await getTemporaryDirectory();
      final bundle = await _service.exportBundle(directory: directory.path);
      if (!mounted) return;

      final result = await SharePlus.instance.share(ShareParams(
        files: [
          XFile(bundle.csvFile.path, mimeType: 'text/csv'),
          XFile(bundle.databaseFile.path, mimeType: 'application/vnd.sqlite3'),
        ],
        subject: 'Pesa Planner backup',
        text:
            'My Pesa Planner backup (${bundle.transactionCount} transactions).',
      ));
      if (!mounted) return;
      setState(() {
        _status = result.status == ShareResultStatus.success
            ? 'Backup shared.'
            : 'Backup is saved in ${directory.path}.';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Export failed: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['db', 'sqlite', 'sqlite3'],
    );
    final path = picked.isEmpty ? null : picked.single.path;
    if (path == null) return;

    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final info = await _service.inspectBackup(path);
      if (!mounted) return;

      final mode = await _chooseRestoreMode(info);
      if (mode == null || !mounted) return;

      if (mode == RestoreMode.merge) {
        final result = await mergeDatabaseBackup(widget.db, path);
        if (!mounted) return;
        setState(() {
          _status = result.summary;
          _statusIsError = false;
        });
        return;
      }

      // Replace: close the live connection before swapping the file: an open
      // SQLite connection would keep the old database inode. The app must be
      // restarted after a successful restore to load the new file.
      final confirmed = await confirm(
        context,
        title: 'Replace all data?',
        message: 'This backup has ${info.transactionCount} transactions '
            '(schema version ${info.version}). Every transaction, category, '
            'budget and tag currently in Pesa Planner will be deleted. '
            'The app must be restarted afterwards.',
        action: 'Replace',
      );
      if (!confirmed || !mounted) return;

      await widget.db.close();
      await _service.restoreBackup(path,
          targetPath: await _service.liveDatabasePath());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Backup restored'),
          content: const Text(
            'Your data has been restored. Restart Pesa Planner to load it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } on IncompatibleBackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.message;
        _statusIsError = true;
      });
    } on BackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Restore failed: $e\nRestart the app to reload your data.';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<RestoreMode?> _chooseRestoreMode(BackupInfo info) {
    RestoreMode selected = RestoreMode.overwrite;
    return showDialog<RestoreMode>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Restore backup'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${info.transactionCount} transactions · '
                  'schema version ${info.version}',
                ),
                const SizedBox(height: 12),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.merge,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Merge'),
                  subtitle: const Text(
                    'Keep current data and add what is missing. No restart '
                    'needed; nothing already saved is changed.',
                  ),
                ),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.overwrite,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Replace everything'),
                  subtitle: const Text(
                    'Delete all current data and load this backup. The app must '
                    'be restarted, and this cannot be undone.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(selected),
              child: Text(selected == RestoreMode.merge ? 'Merge' : 'Replace'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportFiltered({required bool json}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final directory = await getTemporaryDirectory();
      final exported = json
          ? await writeFilteredJsonExport(
              widget.db,
              from: _filteredFrom,
              to: _filteredTo,
              category: _filteredCategory,
              directory: directory.path,
            )
          : await writeFilteredCsvExport(
              widget.db,
              from: _filteredFrom,
              to: _filteredTo,
              category: _filteredCategory,
              directory: directory.path,
            );
      if (!mounted) return;
      final result = await SharePlus.instance.share(ShareParams(
        files: [
          XFile(
            exported.file.path,
            mimeType: json ? 'application/json' : 'text/csv',
          ),
        ],
        subject: 'Pesa Planner ${json ? 'backup' : 'export'}',
        text: '${exported.transactionCount} transaction'
            '${exported.transactionCount == 1 ? '' : 's'} '
            '${json ? 'in a JSON backup' : 'in CSV'}.',
      ));
      if (!mounted) return;
      setState(() {
        _status = result.status == ShareResultStatus.success
            ? '${exported.format} exported and shared '
                '(${exported.transactionCount} transactions).'
            : '${exported.format} saved in ${directory.path} '
                '(${exported.transactionCount} transactions).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Export failed: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final directory = await getTemporaryDirectory();
      final exported = await writeFilteredPdfExport(
        widget.db,
        from: _filteredFrom,
        to: _filteredTo,
        category: _filteredCategory,
        directory: directory.path,
      );
      if (!mounted) return;
      final result = await SharePlus.instance.share(ShareParams(
        files: [XFile(exported.file.path, mimeType: 'application/pdf')],
        subject: 'Pesa Planner PDF export',
        text: '${exported.transactionCount} transactions in a PDF.',
      ));
      if (!mounted) return;
      setState(() {
        _status = result.status == ShareResultStatus.success
            ? 'PDF exported and shared (${exported.transactionCount} transactions).'
            : 'PDF saved in ${directory.path} '
                '(${exported.transactionCount} transactions).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Export failed: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importCsv() async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'pdf'],
    );
    if (picked.isEmpty) return;
    final file = picked.single;
    if (file.path == null) return;

    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final bytes = await file.readAsBytes();
      final csv = utf8.decode(bytes, allowMalformed: true);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => StatementPreviewScreen(
          db: widget.db,
          csv: csv,
          bytes: bytes,
          sourceName: file.name,
          onFinished: (result) {
            if (mounted) setState(() => _lastImport = result);
          },
        ),
      ));
      if (!mounted) return;
      if (_lastImport != null) {
        setState(() {
          _status = _lastImport!.summary;
          _statusIsError = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Could not read that file: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreJson() async {
    if (_busy) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => JsonBackupScreen(db: widget.db),
    ));
    if (!mounted) return;
    setState(() {
      _status = 'JSON restore finished. Check the transactions list.';
      _statusIsError = false;
    });
  }

  Future<void> _undoLastImport() async {
    final result = _lastImport;
    if (result == null) return;
    final removed = await widget.db.undoImport(
      result.insertedCodes,
      unparsedBodies: result.insertedUnparsedBodies,
    );
    if (!mounted) return;
    setState(() {
      _lastImport = null;
      _status = 'Import undone — $removed row'
          '${removed == 1 ? '' : 's'} removed.';
      _statusIsError = false;
    });
  }

  Future<void> _chooseFilter(bool start) async {
    final initial = start
        ? (_filteredFrom ?? DateTime.now())
        : (_filteredTo ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    final date = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      if (start) {
        _filteredFrom = date;
        if (_filteredTo != null && _filteredTo!.isBefore(date)) {
          _filteredTo = null;
        }
      } else {
        _filteredTo = DateTime(date.year, date.month, date.day, 23, 59, 59);
        if (_filteredFrom != null && _filteredFrom!.isAfter(_filteredTo!)) {
          _filteredFrom = null;
        }
      }
    });
  }

  String get _filterLabel {
    final parts = <String>[];
    if (_filteredFrom != null) {
      parts.add(DateFormat('d MMM y').format(_filteredFrom!));
    }
    if (_filteredTo != null) {
      parts.add('– ${DateFormat('d MMM y').format(_filteredTo!)}');
    }
    if (_filteredCategory != null) parts.add(_filteredCategory!);
    return parts.isEmpty ? 'All transactions' : parts.join(' · ');
  }

  Widget _filterSection(ColorScheme cs) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: Icons.filter_alt_rounded,
                color: cs.primary,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Export a filtered set',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      'Choose a range and category, then share a CSV or a full '
                      'JSON backup containing only those transactions. JSON '
                      'also includes your categories, budgets, rules, tags and '
                      'assets.',
                      style:
                          TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _chooseFilter(true),
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(_filteredFrom == null
                      ? 'Start date'
                      : DateFormat('d MMM y').format(_filteredFrom!)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _chooseFilter(false),
                  icon: const Icon(Icons.event_available_rounded, size: 18),
                  label: Text(_filteredTo == null
                      ? 'End date'
                      : DateFormat('d MMM y').format(_filteredTo!)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            value: _filteredCategory,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('All categories'),
              ),
              for (final category in _categories)
                DropdownMenuItem<String?>(
                  value: category,
                  child: Text(category),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _filteredCategory = value),
          ),
          const SizedBox(height: 4),
          Text(
            'Filter: $_filterLabel',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _exportFiltered(json: false),
                  icon: const Icon(Icons.table_view_rounded),
                  label: const Text('Share CSV'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _exportFiltered(json: true),
                  icon: const Icon(Icons.data_object_rounded),
                  label: const Text('Share JSON'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _exportPdf,
              icon: const Icon(Icons.picture_as_pdf_rounded),
              label: const Text('Share PDF'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _importSection(ColorScheme cs) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: Icons.upload_file_rounded,
                color: AppColors.chart[1],
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Import a statement CSV',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      'Pick a CSV from the M-Pesa app. You will see how many '
                      'rows are new, duplicates and errors before anything is '
                      'saved, and can undo the import afterwards.',
                      style:
                          TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _importCsv,
              icon: const Icon(Icons.description_rounded),
              label: const Text('Choose CSV & preview'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _restoreJson,
              icon: const Icon(Icons.data_object_rounded),
              label: const Text('Restore a JSON backup…'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _undoCard(ColorScheme cs, StatementCommitResult result) {
    return SoftCard(
      color: cs.secondaryContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.undo_rounded, color: cs.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Last import: ${result.added} new, '
                  '${result.duplicates} duplicate'
                  '${result.duplicates == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: cs.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            result.summary,
            style: TextStyle(fontSize: 12.5, color: cs.onSecondaryContainer),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: _undoLastImport,
              icon: const Icon(Icons.undo_rounded),
              label: const Text('Undo this import'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Back up & restore')),
      body: ContentWidth(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FadeSlideIn(
              index: 0,
              child: Text(
                'Import statements and export CSV or JSON, filtered by date and '
                'category if you want. A full backup also copies the whole '
                'database; restoring a backup can merge with or replace what '
                'is on the phone.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
              ),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              index: 1,
              child: _filterSection(cs),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 2,
              child: _importSection(cs),
            ),
            if (_lastImport != null) ...[
              const SizedBox(height: 12),
              FadeSlideIn(
                index: 3,
                child: _undoCard(cs, _lastImport!),
              ),
            ],
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 4,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.download_rounded,
                          color: cs.primary,
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Export full backup',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                'CSV of all transactions plus a copy of the '
                                'database. Share it or save it to a file.',
                                style: TextStyle(
                                    fontSize: 12.5, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _export,
                        icon: const Icon(Icons.share_rounded),
                        label: const Text('Export & share'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 5,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.upload_file_rounded,
                          color: AppColors.chart[1],
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Restore backup file',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                'Choose a .db file from a previous backup. '
                                'You can merge it or replace everything; the '
                                'schema version is checked first.',
                                style: TextStyle(
                                    fontSize: 12.5, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _restore,
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Restore from file…'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
            if (_status != null) ...[
              const SizedBox(height: 16),
              SoftCard(
                color:
                    _statusIsError ? cs.errorContainer : cs.secondaryContainer,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.error_outline_rounded
                          : Icons.info_outline_rounded,
                      color: _statusIsError
                          ? cs.onErrorContainer
                          : cs.onSecondaryContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _status!,
                        style: TextStyle(
                          color: _statusIsError
                              ? cs.onErrorContainer
                              : cs.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            Center(
              child: Text(
                'Backups contain sensitive financial data. '
                'Store them somewhere safe.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

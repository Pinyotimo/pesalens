import 'dart:io';

import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:drift/native.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path/path.dart' as p;

import '../../data/database.dart';
import 'json_backup.dart';

import 'backup_csv.dart';
import 'backup_service.dart';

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
    'mpesa_transactions_${backupTimestamp()}_filtered.csv',
  ));
  await file.writeAsString(encodeTransactionsCsv(rows), flush: true);
  return ExportedFile(file: file, transactionCount: rows.length, format: 'CSV');
}

/// Writes a JSON backup (full settings + the filtered transactions) for the
/// chosen range/category. Encoding happens in an isolate. With a non-empty
/// [passphrase] the file is encrypted (see `backup_crypto.dart`).
Future<ExportedFile> writeFilteredJsonExport(
  AppDb db, {
  DateTime? from,
  DateTime? to,
  String? category,
  required String directory,
  String? passphrase,
}) async {
  final builder = const JsonBackupBuilder();
  final root = await builder.buildRoot(
    db,
    from: from,
    to: to,
    category: category,
  );
  var json = await builder.encode(root);
  final encrypted = passphrase != null && passphrase.isNotEmpty;
  if (encrypted) json = await encryptBackupJson(json, passphrase);
  final data = JsonBackupData.parse(root, appSchemaVersion: db.schemaVersion);
  final file = File(p.join(
    directory,
    'mpesa_backup_${backupTimestamp()}_filtered'
    '.${encrypted ? kEncryptedBackupExtension : 'json'}',
  ));
  await file.writeAsString(json, flush: true);
  return ExportedFile(
    file: file,
    transactionCount: data.transactions.length,
    format: encrypted ? 'Encrypted JSON' : 'JSON',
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
    'mpesa_export_${backupTimestamp()}_filtered.pdf',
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

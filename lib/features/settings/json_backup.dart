import 'dart:convert';
import 'dart:isolate';
import 'dart:io';

import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/mpesa_transaction.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';

/// A JSON backup is a portable, human-readable snapshot of everything the app
/// stores. Unlike the SQLite file it can be merged into the current database
/// instead of replacing it, which is why restore offers Merge / Replace.
///
/// Decoding and encoding run in an isolate for large backups so the UI does
/// not freeze; the payload itself contains only JSON-safe values (numbers,
/// strings, booleans, nulls, lists and maps), so it can cross isolates.

const String kJsonBackupFormat = 'pesa-planner-backup';
const int kJsonBackupVersion = 1;

/// A backup could not be read or is not a Pesa Planner JSON backup.
class JsonBackupException implements Exception {
  const JsonBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum RestoreMode { merge, overwrite }

// ---------------------------------------------------------------------------
// Typed rows (also used when building the backup)
// ---------------------------------------------------------------------------

class JsonTransaction {
  const JsonTransaction({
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
    required this.categoryLocked,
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

  factory JsonTransaction.fromRow(TxRow row) => JsonTransaction(
        code: row.code,
        type: row.type,
        amount: row.amount,
        fee: row.fee,
        balance: row.balance,
        counterparty: row.counterparty,
        account: row.account,
        timestamp: row.timestamp,
        category: row.category,
        bucket: row.bucket,
        source: row.source,
        note: row.note,
        raw: row.raw,
        categoryLocked: row.categoryLocked,
      );

  Map<String, Object?> toJson() => {
        'code': code,
        'type': type,
        'amount': amount,
        'fee': fee,
        'balance': balance,
        'counterparty': counterparty,
        'account': account,
        'timestamp': timestamp.toUtc().toIso8601String(),
        'category': category,
        'bucket': bucket,
        'source': source,
        'note': note,
        'raw': raw,
        'categoryLocked': categoryLocked,
      };

  static JsonTransaction fromJson(
    Map<String, Object?> json,
    int index,
  ) {
    final where = 'Transaction ${index + 1}';
    final code = _string(json, 'code', where);
    if (code.trim().isEmpty) {
      throw JsonBackupException('$where has an empty receipt number.');
    }
    final type = _string(json, 'type', where);
    if (!TxType.values.any((t) => t.name == type)) {
      throw JsonBackupException('$where has unknown type "$type".');
    }
    return JsonTransaction(
      code: code,
      type: type,
      amount: _number(json, 'amount', where),
      fee: _number(json, 'fee', where, required: false, defaultValue: 0),
      balance: _optionalNumber(json, 'balance', where),
      counterparty: _optionalString(json, 'counterparty', where),
      account: _optionalString(json, 'account', where),
      timestamp: _date(json, 'timestamp', where),
      category: _string(json, 'category', where),
      bucket: _string(json, 'bucket', where),
      source: _string(json, 'source', where),
      note: _optionalString(json, 'note', where),
      raw: _string(json, 'raw', where),
      categoryLocked: _bool(json, 'categoryLocked', where, required: false),
    );
  }
}

class JsonBudget {
  const JsonBudget({required this.category, required this.monthlyLimit});

  final String category;
  final double monthlyLimit;

  Map<String, Object?> toJson() =>
      {'category': category, 'monthlyLimit': monthlyLimit};

  static JsonBudget fromJson(Map<String, Object?> json, int index) {
    final where = 'Budget ${index + 1}';
    return JsonBudget(
      category: _string(json, 'category', where),
      monthlyLimit: _number(json, 'monthlyLimit', where),
    );
  }
}

class JsonRule {
  const JsonRule({required this.pattern, required this.category});

  final String pattern;
  final String category;

  Map<String, Object?> toJson() => {'pattern': pattern, 'category': category};

  static JsonRule fromJson(Map<String, Object?> json, int index) {
    final where = 'Rule ${index + 1}';
    return JsonRule(
      pattern: _string(json, 'pattern', where),
      category: _string(json, 'category', where),
    );
  }
}

class JsonTag {
  const JsonTag({
    required this.id,
    required this.name,
    required this.color,
    required this.createdAt,
  });

  final int id;
  final String name;
  final int color;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  static JsonTag fromJson(Map<String, Object?> json, int index) {
    final where = 'Tag ${index + 1}';
    return JsonTag(
      id: _int(json, 'id', where),
      name: _string(json, 'name', where),
      color: _int(json, 'color', where, required: false, defaultValue: 0),
      createdAt: _date(json, 'createdAt', where),
    );
  }
}

class JsonTagLink {
  const JsonTagLink({required this.code, required this.tagName});

  final String code;
  final String tagName;

  Map<String, Object?> toJson() => {'code': code, 'tag': tagName};

  static JsonTagLink fromJson(Map<String, Object?> json, int index) {
    final where = 'Tag link ${index + 1}';
    return JsonTagLink(
      code: _string(json, 'code', where),
      tagName: _string(json, 'tag', where),
    );
  }
}

class JsonAsset {
  const JsonAsset({
    required this.name,
    required this.kind,
    required this.value,
    required this.isLiability,
    required this.updatedAt,
  });

  final String name;
  final String kind;
  final double value;
  final bool isLiability;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
        'name': name,
        'kind': kind,
        'value': value,
        'isLiability': isLiability,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  static JsonAsset fromJson(Map<String, Object?> json, int index) {
    final where = 'Asset ${index + 1}';
    return JsonAsset(
      name: _string(json, 'name', where),
      kind: _string(json, 'kind', where),
      value: _number(json, 'value', where),
      isLiability: _bool(json, 'isLiability', where,
          required: false, defaultValue: false),
      updatedAt: _date(json, 'updatedAt', where),
    );
  }
}

class JsonHolding {
  const JsonHolding({
    required this.symbol,
    required this.shares,
    required this.avgBuyPrice,
    required this.createdAt,
  });

  final String symbol;
  final double shares;
  final double avgBuyPrice;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
        'symbol': symbol,
        'shares': shares,
        'avgBuyPrice': avgBuyPrice,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  static JsonHolding fromJson(Map<String, Object?> json, int index) {
    final where = 'Holding ${index + 1}';
    return JsonHolding(
      symbol: _string(json, 'symbol', where),
      shares: _number(json, 'shares', where),
      avgBuyPrice: _number(json, 'avgBuyPrice', where),
      createdAt: _date(json, 'createdAt', where),
    );
  }
}

class JsonTicker {
  const JsonTicker({
    required this.symbol,
    required this.name,
    required this.price,
    required this.change,
    required this.changePercent,
    required this.volume,
    required this.dividendYield,
    required this.updatedAt,
  });

  final String symbol;
  final String? name;
  final double price;
  final double? change;
  final double? changePercent;
  final int? volume;
  final double? dividendYield;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
        'symbol': symbol,
        'name': name,
        'price': price,
        'change': change,
        'changePercent': changePercent,
        'volume': volume,
        'dividendYield': dividendYield,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  static JsonTicker fromJson(Map<String, Object?> json, int index) {
    final where = 'Ticker ${index + 1}';
    return JsonTicker(
      symbol: _string(json, 'symbol', where),
      name: _optionalString(json, 'name', where),
      price: _number(json, 'price', where),
      change: _optionalNumber(json, 'change', where),
      changePercent: _optionalNumber(json, 'changePercent', where),
      volume: _optionalInt(json, 'volume', where),
      dividendYield: _optionalNumber(json, 'dividendYield', where),
      updatedAt: _date(json, 'updatedAt', where),
    );
  }
}

class JsonUnparsed {
  const JsonUnparsed({required this.body, required this.receivedAt});

  final String body;
  final DateTime? receivedAt;

  Map<String, Object?> toJson() => {
        'body': body,
        'receivedAt': receivedAt?.toUtc().toIso8601String(),
      };

  static JsonUnparsed fromJson(Map<String, Object?> json, int index) {
    final where = 'Unparsed message ${index + 1}';
    return JsonUnparsed(
      body: _string(json, 'body', where),
      receivedAt: _optionalDate(json, 'receivedAt', where),
    );
  }
}

/// A decoded, validated backup.
class JsonBackupData {
  const JsonBackupData({
    required this.version,
    required this.schemaVersion,
    required this.exportedAt,
    required this.filterLabel,
    required this.filterFrom,
    required this.filterTo,
    required this.filterCategory,
    required this.transactions,
    required this.deletedCodes,
    required this.categories,
    required this.budgets,
    required this.rules,
    required this.tags,
    required this.tagLinks,
    required this.assets,
    required this.holdings,
    required this.tickers,
    required this.unparsed,
  });

  final int version;
  final int schemaVersion;
  final DateTime exportedAt;
  final String? filterLabel;
  final DateTime? filterFrom;
  final DateTime? filterTo;
  final String? filterCategory;

  final List<JsonTransaction> transactions;
  final List<String> deletedCodes;
  final List<JsonCategory> categories;
  final List<JsonBudget> budgets;
  final List<JsonRule> rules;
  final List<JsonTag> tags;
  final List<JsonTagLink> tagLinks;
  final List<JsonAsset> assets;
  final List<JsonHolding> holdings;
  final List<JsonTicker> tickers;
  final List<JsonUnparsed> unparsed;

  static JsonBackupData parse(
    Map<String, Object?> root, {
    required int appSchemaVersion,
  }) {
    if (root['format'] != kJsonBackupFormat) {
      throw const JsonBackupException(
        'That file is not a Pesa Planner backup (it has no backup format '
        'marker). Pick the .json export from Pesa Planner.',
      );
    }
    final version = _int(root, 'version', 'Backup');
    if (version > kJsonBackupVersion) {
      throw JsonBackupException(
        'This backup uses format version $version, but this build supports '
        'version $kJsonBackupVersion. Update Pesa Planner to open it.',
      );
    }
    final schemaVersion = _int(root, 'schemaVersion', 'Backup');
    if (schemaVersion != appSchemaVersion) {
      throw JsonBackupException(
        'This backup uses schema version $schemaVersion, but this build of '
        'Pesa Planner uses $appSchemaVersion. Restore a backup from this '
        'version.',
      );
    }

    final transactionsRaw = root['transactions'];
    if (transactionsRaw is! List) {
      throw const JsonBackupException(
        'The backup has no transactions list, so it cannot be restored.',
      );
    }

    final transactions = <JsonTransaction>[];
    final seen = <String>{};
    for (var i = 0; i < transactionsRaw.length; i++) {
      final item = transactionsRaw[i];
      if (item is! Map) {
        throw JsonBackupException('Transaction ${i + 1} is not an object.');
      }
      final tx = JsonTransaction.fromJson(
        Map<String, Object?>.from(item),
        i,
      );
      if (!seen.add(tx.code)) {
        throw JsonBackupException(
          'Transaction ${i + 1} repeats receipt number "${tx.code}", so the '
          'backup is corrupted.',
        );
      }
      transactions.add(tx);
    }

    final categoriesRaw = _list(root, 'categories');
    final budgetsRaw = _list(root, 'budgets');
    final rulesRaw = _list(root, 'rules');
    final tagsRaw = _list(root, 'tags');
    final linksRaw = _list(root, 'tagLinks');
    final assetsRaw = _list(root, 'assets');
    final holdingsRaw = _list(root, 'holdings');
    final tickersRaw = _list(root, 'tickers');
    final unparsedRaw = _list(root, 'unparsed');
    final deletedRaw = root['deletedCodes'];

    return JsonBackupData(
      version: version,
      schemaVersion: schemaVersion,
      exportedAt: _date(root, 'exportedAt', 'Backup'),
      filterLabel: _optionalString(root, 'filterLabel', 'Backup'),
      filterFrom: _optionalDate(root, 'filterFrom', 'Backup'),
      filterTo: _optionalDate(root, 'filterTo', 'Backup'),
      filterCategory: _optionalString(root, 'filterCategory', 'Backup'),
      transactions: transactions,
      deletedCodes: deletedRaw is List
          ? deletedRaw
              .map((e) => e?.toString() ?? '')
              .where((e) => e.isNotEmpty)
              .toList()
          : const [],
      categories: categoriesRaw
          .map((e) => JsonCategory.fromJson(
              Map<String, Object?>.from(e as Map), categoriesRaw.indexOf(e)))
          .toList(),
      budgets: budgetsRaw
          .map((e) => JsonBudget.fromJson(
              Map<String, Object?>.from(e as Map), budgetsRaw.indexOf(e)))
          .toList(),
      rules: rulesRaw
          .map((e) => JsonRule.fromJson(
              Map<String, Object?>.from(e as Map), rulesRaw.indexOf(e)))
          .toList(),
      tags: tagsRaw
          .map((e) => JsonTag.fromJson(
              Map<String, Object?>.from(e as Map), tagsRaw.indexOf(e)))
          .toList(),
      tagLinks: linksRaw
          .map((e) => JsonTagLink.fromJson(
              Map<String, Object?>.from(e as Map), linksRaw.indexOf(e)))
          .toList(),
      assets: assetsRaw
          .map((e) => JsonAsset.fromJson(
              Map<String, Object?>.from(e as Map), assetsRaw.indexOf(e)))
          .toList(),
      holdings: holdingsRaw
          .map((e) => JsonHolding.fromJson(
              Map<String, Object?>.from(e as Map), holdingsRaw.indexOf(e)))
          .toList(),
      tickers: tickersRaw
          .map((e) => JsonTicker.fromJson(
              Map<String, Object?>.from(e as Map), tickersRaw.indexOf(e)))
          .toList(),
      unparsed: unparsedRaw
          .map((e) => JsonUnparsed.fromJson(
              Map<String, Object?>.from(e as Map), unparsedRaw.indexOf(e)))
          .toList(),
    );
  }
}

class JsonCategory {
  const JsonCategory(this.name);

  final String name;

  Map<String, Object?> toJson() => {'name': name};

  static JsonCategory fromJson(Map<String, Object?> json, int index) {
    final where = 'Category ${index + 1}';
    return JsonCategory(_string(json, 'name', where));
  }
}

// ---------------------------------------------------------------------------
// Building a backup
// ---------------------------------------------------------------------------

class JsonBackupBuilder {
  const JsonBackupBuilder();

  /// Reads the database and returns a JSON-ready map (no DateTime objects, so
  /// it can be encoded in an isolate).
  Future<Map<String, Object?>> buildRoot(
    AppDb db, {
    DateTime? from,
    DateTime? to,
    String? category,
  }) async {
    final rows =
        await db.filteredTransactions(from: from, to: to, category: category);
    final deleted = await (db.select(db.deletedTransactions).get())
        .then((rows) => rows.map((r) => r.code).toList());
    final customCategories = await (db.select(db.customCategories).get())
        .then((rows) => rows.map((r) => r.name).toList());
    final budgets = await (db.select(db.budgets).get());
    final rules = await (db.select(db.categoryRules).get());
    final tags = await (db.select(db.tags).get());
    final links = await (db.select(db.transactionTags).get());
    final assets = await (db.select(db.assets).get());
    final holdings = await (db.select(db.stockHoldings).get());
    final tickers = await (db.select(db.nseTickers).get());
    final unparsed = await (db.select(db.unparsedMessages).get());

    final tagNames = {for (final t in tags) t.id: t.name};
    final root = <String, Object?>{
      'format': kJsonBackupFormat,
      'version': kJsonBackupVersion,
      'schemaVersion': db.schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'transactions': [
        for (final row in rows) JsonTransaction.fromRow(row).toJson()
      ],
      'deletedCodes': deleted,
      'categories': [
        for (final name in customCategories) JsonCategory(name).toJson()
      ],
      'budgets': [
        for (final b in budgets)
          {'category': b.category, 'monthlyLimit': b.monthlyLimit},
      ],
      'rules': [
        for (final r in rules) {'pattern': r.pattern, 'category': r.category},
      ],
      'tags': [
        for (final t in tags)
          {
            'id': t.id,
            'name': t.name,
            'color': t.color,
            'createdAt': t.createdAt.toUtc().toIso8601String(),
          },
      ],
      'tagLinks': [
        for (final link in links)
          {
            'code': link.code,
            'tag': tagNames[link.tagId] ?? '',
          },
      ],
      'assets': [
        for (final a in assets)
          {
            'name': a.name,
            'kind': a.kind,
            'value': a.value,
            'isLiability': a.isLiability,
            'updatedAt': a.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'holdings': [
        for (final h in holdings)
          {
            'symbol': h.symbol,
            'shares': h.shares,
            'avgBuyPrice': h.avgBuyPrice,
            'createdAt': h.createdAt.toUtc().toIso8601String(),
          },
      ],
      'tickers': [
        for (final t in tickers)
          {
            'symbol': t.symbol,
            'name': t.name,
            'price': t.price,
            'change': t.change,
            'changePercent': t.changePercent,
            'volume': t.volume,
            'dividendYield': t.dividendYield,
            'updatedAt': t.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'unparsed': [
        for (final u in unparsed)
          {
            'body': u.body,
            'receivedAt': u.receivedAt?.toUtc().toIso8601String()
          },
      ],
    };
    if (from != null || to != null || category != null) {
      root['filterFrom'] = from?.toUtc().toIso8601String();
      root['filterTo'] = to?.toUtc().toIso8601String();
      root['filterCategory'] = category;
    }
    return root;
  }

  /// JSON-encodes the map, off the UI isolate for large backups.
  Future<String> encode(Map<String, Object?> root) async {
    try {
      return await Isolate.run(() => jsonEncode(root));
    } catch (_) {
      // Fallback if a payload cannot cross an isolate (should not happen:
      // the builder only produces JSON-safe values).
      return jsonEncode(root);
    }
  }
}

/// Decodes a JSON backup file contents, off the UI isolate for large files.
class JsonBackupDecoder {
  const JsonBackupDecoder();

  static const int isolateThreshold = 128 * 1024;

  Future<Map<String, Object?>> decode(String json) async {
    try {
      if (json.length <= isolateThreshold) {
        return _coerce(jsonDecode(json));
      }
      final decoded = await Isolate.run(() => jsonDecode(json));
      return _coerce(decoded);
    } on JsonBackupException {
      rethrow;
    } on FormatException {
      throw const JsonBackupException(
        'That file is not valid JSON. It may be corrupt, or it may be a PDF '
        'or another file renamed to .json.',
      );
    } catch (e) {
      throw JsonBackupException('That backup could not be read: $e');
    }
  }

  static Map<String, Object?> _coerce(Object? decoded) {
    if (decoded is Map) {
      return Map<String, Object?>.unmodifiable(
        decoded.map((key, value) => MapEntry(key.toString(), value)),
      );
    }
    throw const JsonBackupException(
      'That file is not a JSON object, so it is not a Pesa Planner backup.',
    );
  }
}

// ---------------------------------------------------------------------------
// Restoring
// ---------------------------------------------------------------------------

class JsonRestoreResult {
  const JsonRestoreResult({
    required this.mode,
    required this.addedTransactions,
    required this.skippedTransactions,
    required this.addedCategories,
    required this.addedBudgets,
    required this.addedRules,
    required this.addedTags,
    required this.addedTagLinks,
    required this.addedAssets,
    required this.addedHoldings,
    required this.addedTickers,
    required this.addedUnparsed,
  });

  final RestoreMode mode;
  final int addedTransactions;
  final int skippedTransactions;
  final int addedCategories;
  final int addedBudgets;
  final int addedRules;
  final int addedTags;
  final int addedTagLinks;
  final int addedAssets;
  final int addedHoldings;
  final int addedTickers;
  final int addedUnparsed;

  int get totalAdded =>
      addedTransactions +
      addedCategories +
      addedBudgets +
      addedRules +
      addedTags +
      addedTagLinks +
      addedAssets +
      addedHoldings +
      addedTickers +
      addedUnparsed;

  String get summary => mode == RestoreMode.overwrite
      ? 'Restored $totalAdded rows, replacing the previous data.'
      : 'Merge complete: $totalAdded new row${totalAdded == 1 ? '' : 's'} '
          'added, $skippedTransactions existing transaction(s) kept. '
          'Nothing already saved was changed.';
}

/// Validates [root] and applies it to [db] in a single transaction, so a
/// failure leaves the current data untouched.
///
/// * [RestoreMode.merge] keeps everything already in the database and inserts
///   only what the backup is missing (matched by receipt number, category name,
///   rule pattern, tag name, asset name, holding symbol and ticker symbol).
/// * [RestoreMode.overwrite] replaces all data with the backup contents.
Future<JsonRestoreResult> applyJsonBackup(
  AppDb db,
  Map<String, Object?> root, {
  required RestoreMode mode,
}) async {
  final data = JsonBackupData.parse(root, appSchemaVersion: db.schemaVersion);
  return db.transaction(() async {
    if (mode == RestoreMode.overwrite) {
      await _clearAll(db);
      final added = await _insertAll(db, data);
      return JsonRestoreResult(
        mode: mode,
        addedTransactions: added.$1,
        skippedTransactions: 0,
        addedCategories: added.$2,
        addedBudgets: added.$3,
        addedRules: added.$4,
        addedTags: added.$5,
        addedTagLinks: added.$6,
        addedAssets: added.$7,
        addedHoldings: added.$8,
        addedTickers: added.$9,
        addedUnparsed: added.$10,
      );
    }

    final existingCodes =
        await _codes(db, data.transactions.map((t) => t.code).toList());
    final deletedCodes =
        await _deletedCodes(db, data.transactions.map((t) => t.code).toList());
    final transactions = <JsonTransaction>[];
    for (final tx in data.transactions) {
      if (existingCodes.contains(tx.code) || deletedCodes.contains(tx.code)) {
        continue;
      }
      transactions.add(tx);
    }

    final existingCategories =
        (await db.select(db.customCategories).get()).map((c) => c.name).toSet();
    final existingBudgets =
        (await db.select(db.budgets).get()).map((b) => b.category).toSet();
    final existingRules =
        (await db.select(db.categoryRules).get()).map((r) => r.pattern).toSet();

    var insertedCategories = 0;
    for (final category in data.categories) {
      if (existingCategories.contains(category.name)) continue;
      await db.into(db.customCategories).insert(
            CustomCategoriesCompanion.insert(name: category.name),
            mode: InsertMode.insertOrIgnore,
          );
      existingCategories.add(category.name);
      insertedCategories++;
    }

    var insertedBudgets = 0;
    for (final budget in data.budgets) {
      if (existingBudgets.contains(budget.category)) continue;
      await db.into(db.budgets).insert(
            BudgetsCompanion.insert(
              category: budget.category,
              monthlyLimit: budget.monthlyLimit,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      existingBudgets.add(budget.category);
      insertedBudgets++;
    }

    var insertedRules = 0;
    for (final rule in data.rules) {
      if (existingRules.contains(rule.pattern)) continue;
      await db.into(db.categoryRules).insert(
            CategoryRulesCompanion.insert(
              pattern: rule.pattern,
              category: rule.category,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      existingRules.add(rule.pattern);
      insertedRules++;
    }

    final existingTags = await (db.select(db.tags).get());
    final tagIds = <String, int>{for (final t in existingTags) t.name: t.id};
    var insertedTags = 0;
    for (final tag in data.tags) {
      if (tagIds.containsKey(tag.name)) continue;
      final id = await db.into(db.tags).insert(TagsCompanion.insert(
            name: tag.name,
            color: Value(tag.color),
            createdAt: tag.createdAt,
          ));
      tagIds[tag.name] = id;
      insertedTags++;
    }

    final existingAssets =
        (await db.select(db.assets).get()).map((a) => a.name).toSet();
    var insertedAssets = 0;
    for (final asset in data.assets) {
      if (existingAssets.contains(asset.name)) continue;
      await db.into(db.assets).insert(AssetsCompanion.insert(
            name: asset.name,
            kind: asset.kind,
            value: asset.value,
            isLiability: Value(asset.isLiability),
            updatedAt: asset.updatedAt,
          ));
      existingAssets.add(asset.name);
      insertedAssets++;
    }

    final existingHoldings =
        (await db.select(db.stockHoldings).get()).map((h) => h.symbol).toSet();
    var insertedHoldings = 0;
    for (final holding in data.holdings) {
      if (existingHoldings.contains(holding.symbol)) continue;
      await db.into(db.stockHoldings).insert(StockHoldingsCompanion.insert(
            symbol: holding.symbol,
            shares: holding.shares,
            avgBuyPrice: holding.avgBuyPrice,
            createdAt: holding.createdAt,
          ));
      existingHoldings.add(holding.symbol);
      insertedHoldings++;
    }

    final existingTickers =
        (await db.select(db.nseTickers).get()).map((t) => t.symbol).toSet();
    var insertedTickers = 0;
    for (final ticker in data.tickers) {
      if (existingTickers.contains(ticker.symbol)) continue;
      await db.into(db.nseTickers).insert(NseTickersCompanion.insert(
            symbol: ticker.symbol,
            name: Value(ticker.name),
            price: ticker.price,
            change: Value(ticker.change),
            changePercent: Value(ticker.changePercent),
            volume: Value(ticker.volume),
            dividendYield: Value(ticker.dividendYield),
            updatedAt: ticker.updatedAt,
          ));
      existingTickers.add(ticker.symbol);
      insertedTickers++;
    }

    var insertedLinks = 0;
    for (final link in data.tagLinks) {
      final tagId = tagIds[link.tagName];
      if (tagId == null) continue;
      final before = (await db.select(db.transactionTags).get()).length;
      await db.into(db.transactionTags).insertOnConflictUpdate(
            TransactionTagsCompanion.insert(code: link.code, tagId: tagId),
          );
      final after = (await db.select(db.transactionTags).get()).length;
      if (after > before) insertedLinks++;
    }

    var insertedUnparsed = 0;
    final knownUnparsed =
        (await db.select(db.unparsedMessages).get()).map((u) => u.body).toSet();
    for (final message in data.unparsed) {
      if (knownUnparsed.contains(message.body)) continue;
      await db.into(db.unparsedMessages).insert(
            UnparsedMessagesCompanion.insert(
              body: message.body,
              receivedAt: Value(message.receivedAt),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      knownUnparsed.add(message.body);
      insertedUnparsed++;
    }

    // Merge inserts only the transactions that were not already present.
    var insertedTransactions = 0;
    for (final tx in transactions) {
      await _insertTransaction(db, tx);
      insertedTransactions++;
    }

    return JsonRestoreResult(
      mode: mode,
      addedTransactions: insertedTransactions,
      skippedTransactions: data.transactions.length - transactions.length,
      addedCategories: insertedCategories,
      addedBudgets: insertedBudgets,
      addedRules: insertedRules,
      addedTags: insertedTags,
      addedTagLinks: insertedLinks,
      addedAssets: insertedAssets,
      addedHoldings: insertedHoldings,
      addedTickers: insertedTickers,
      addedUnparsed: insertedUnparsed,
    );
  });
}

/// Inserts every row of [data]. Returns counts per table.
Future<(int, int, int, int, int, int, int, int, int, int)> _insertAll(
  AppDb db,
  JsonBackupData data,
) async {
  var transactions = 0;
  for (final tx in data.transactions) {
    await _insertTransaction(db, tx);
    transactions++;
  }
  var categories = 0;
  for (final category in data.categories) {
    await db.into(db.customCategories).insert(
          CustomCategoriesCompanion.insert(name: category.name),
          mode: InsertMode.insertOrIgnore,
        );
    categories++;
  }
  var budgets = 0;
  for (final budget in data.budgets) {
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            category: budget.category,
            monthlyLimit: budget.monthlyLimit,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    budgets++;
  }
  var rules = 0;
  for (final rule in data.rules) {
    await db.into(db.categoryRules).insert(
          CategoryRulesCompanion.insert(
            pattern: rule.pattern,
            category: rule.category,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    rules++;
  }
  var tags = 0;
  for (final tag in data.tags) {
    await db.into(db.tags).insert(
          TagsCompanion.insert(
            id: Value(tag.id),
            name: tag.name,
            color: Value(tag.color),
            createdAt: tag.createdAt,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    tags++;
  }
  var tagIds = <String, int>{
    for (final tag in data.tags) tag.name: tag.id,
  };
  var links = 0;
  for (final link in data.tagLinks) {
    final tagId = tagIds[link.tagName];
    if (tagId == null) continue;
    await db.into(db.transactionTags).insert(
          TransactionTagsCompanion.insert(code: link.code, tagId: tagId),
          mode: InsertMode.insertOrIgnore,
        );
    links++;
  }
  var assets = 0;
  for (final asset in data.assets) {
    await db.into(db.assets).insert(
          AssetsCompanion.insert(
            name: asset.name,
            kind: asset.kind,
            value: asset.value,
            isLiability: Value(asset.isLiability),
            updatedAt: asset.updatedAt,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    assets++;
  }
  var holdings = 0;
  for (final holding in data.holdings) {
    await db.into(db.stockHoldings).insert(
          StockHoldingsCompanion.insert(
            symbol: holding.symbol,
            shares: holding.shares,
            avgBuyPrice: holding.avgBuyPrice,
            createdAt: holding.createdAt,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    holdings++;
  }
  var tickers = 0;
  for (final ticker in data.tickers) {
    await db.into(db.nseTickers).insert(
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
    tickers++;
  }
  var unparsed = 0;
  for (final message in data.unparsed) {
    await db.into(db.unparsedMessages).insert(
          UnparsedMessagesCompanion.insert(
            body: message.body,
            receivedAt: Value(message.receivedAt),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    unparsed++;
  }
  for (final code in data.deletedCodes) {
    await db.into(db.deletedTransactions).insert(
          DeletedTransactionsCompanion.insert(code: code),
          mode: InsertMode.insertOrIgnore,
        );
  }
  return (
    transactions,
    categories,
    budgets,
    rules,
    tags,
    links,
    assets,
    holdings,
    tickers,
    unparsed
  );
}

Future<void> _clearAll(AppDb db) async {
  await db.delete(db.transactions).go();
  await db.delete(db.deletedTransactions).go();
  await db.delete(db.unparsedMessages).go();
  await db.delete(db.customCategories).go();
  await db.delete(db.budgets).go();
  await db.delete(db.categoryRules).go();
  await db.delete(db.tags).go();
  await db.delete(db.transactionTags).go();
  await db.delete(db.assets).go();
  await db.delete(db.stockHoldings).go();
  await db.delete(db.nseTickers).go();
}

Future<void> _insertTransaction(AppDb db, JsonTransaction tx) async {
  await db.into(db.transactions).insert(
        TransactionsCompanion.insert(
          code: tx.code,
          type: tx.type,
          amount: tx.amount,
          fee: Value(tx.fee),
          balance: Value(tx.balance),
          counterparty: Value(tx.counterparty),
          account: Value(tx.account),
          timestamp: tx.timestamp,
          category: Value(tx.category),
          bucket: Value(tx.bucket),
          source: Value(tx.source),
          note: Value(tx.note),
          raw: tx.raw,
          categoryLocked: Value(tx.categoryLocked),
        ),
      );
}

Future<Set<String>> _codes(AppDb db, List<String> codes) async {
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

Future<Set<String>> _deletedCodes(AppDb db, List<String> codes) async {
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
// Filtered reads / JSON-safe field helpers
// ---------------------------------------------------------------------------

extension FilteredTransactionDb on AppDb {
  /// Transactions in [from]..[to] (both ends inclusive) and optionally one
  /// category. The filter is applied in Dart after the query because DateTime
  /// columns in this drift version do not expose single-sided range operators;
  /// exports already stream every matching row, so the extra scan is cheap next
  /// to writing the file.
  Future<List<TxRow>> filteredTransactions({
    DateTime? from,
    DateTime? to,
    String? category,
  }) async {
    final rows = await all();
    return rows.where((row) {
      if (from != null && row.timestamp.isBefore(from)) return false;
      if (to != null && row.timestamp.isAfter(to)) return false;
      if (category != null && category.isNotEmpty && row.category != category) {
        return false;
      }
      return true;
    }).toList();
  }
}

String _string(Map<String, Object?> json, String key, String where) {
  final value = json[key];
  if (value is! String) {
    throw JsonBackupException('$where is missing a valid "$key" string.');
  }
  return value;
}

String? _optionalString(Map<String, Object?> json, String key, String where) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw JsonBackupException('$where has a non-string "$key".');
  }
  return value;
}

double _number(
  Map<String, Object?> json,
  String key,
  String where, {
  bool required = true,
  double defaultValue = 0,
}) {
  final value = json[key];
  if (value == null) {
    if (required) {
      throw JsonBackupException('$where is missing "$key".');
    }
    return defaultValue;
  }
  if (value is! num) {
    throw JsonBackupException('$where has a non-numeric "$key".');
  }
  final number = value.toDouble();
  if (!number.isFinite) {
    throw JsonBackupException('$where has a non-finite "$key".');
  }
  return number;
}

double? _optionalNumber(
  Map<String, Object?> json,
  String key,
  String where,
) {
  final value = json[key];
  if (value == null) return null;
  if (value is! num) {
    throw JsonBackupException('$where has a non-numeric "$key".');
  }
  final number = value.toDouble();
  if (!number.isFinite) {
    throw JsonBackupException('$where has a non-finite "$key".');
  }
  return number;
}

int _int(
  Map<String, Object?> json,
  String key,
  String where, {
  bool required = true,
  int defaultValue = 0,
}) {
  final value = json[key];
  if (value == null) {
    if (required) throw JsonBackupException('$where is missing "$key".');
    return defaultValue;
  }
  if (value is! int) {
    throw JsonBackupException('$where has a non-integer "$key".');
  }
  return value;
}

int? _optionalInt(
  Map<String, Object?> json,
  String key,
  String where,
) {
  final value = json[key];
  if (value == null) return null;
  if (value is! int) {
    throw JsonBackupException('$where has a non-integer "$key".');
  }
  return value;
}

bool _bool(
  Map<String, Object?> json,
  String key,
  String where, {
  bool required = true,
  bool defaultValue = false,
}) {
  final value = json[key];
  if (value == null) {
    if (required) throw JsonBackupException('$where is missing "$key".');
    return defaultValue;
  }
  if (value is! bool) {
    throw JsonBackupException('$where has a non-boolean "$key".');
  }
  return value;
}

DateTime _date(Map<String, Object?> json, String key, String where) {
  final value = json[key];
  if (value is! String) {
    throw JsonBackupException('$where is missing a valid "$key" timestamp.');
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw JsonBackupException(
        '$where has an unreadable "$key" timestamp: "$value".');
  }
  return parsed;
}

DateTime? _optionalDate(Map<String, Object?> json, String key, String where) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw JsonBackupException('$where has a non-string "$key" timestamp.');
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw JsonBackupException(
        '$where has an unreadable "$key" timestamp: "$value".');
  }
  return parsed;
}

List<Map<String, Object?>> _list(Map<String, Object?> root, String key) {
  final value = root[key];
  if (value == null) return const [];
  if (value is! List) {
    throw JsonBackupException('Backup section "$key" is not a list.');
  }
  return value
      .map((e) => e is Map
          ? Map<String, Object?>.from(e)
          : (throw JsonBackupException(
              'Backup section "$key" contains a non-object entry.')))
      .toList();
}

// ---------------------------------------------------------------------------
// UI
// ---------------------------------------------------------------------------

/// Restore a JSON backup, choosing Merge (keep current data, add missing) or
/// Replace (delete current data first). Validation happens before the mode
/// choice is shown, so a corrupt or wrong-version file never reaches the app.
class JsonBackupScreen extends StatefulWidget {
  const JsonBackupScreen({super.key, required this.db});

  final AppDb db;

  @override
  State<JsonBackupScreen> createState() => _JsonBackupScreenState();
}

class _JsonBackupScreenState extends State<JsonBackupScreen> {
  final JsonBackupDecoder _decoder = const JsonBackupDecoder();
  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  Future<void> _restore() async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked.isEmpty) return;
    final path = picked.single.path;
    if (path == null) return;

    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final json = await File(path).readAsString();
      final root = await _decoder.decode(json);
      final data = JsonBackupData.parse(
        root,
        appSchemaVersion: widget.db.schemaVersion,
      );
      if (!mounted) return;

      final mode = await _chooseMode(data);
      if (mode == null || !mounted) return;

      final messenger = ScaffoldMessenger.of(context);
      final progress = ValueNotifier<String>('Applying backup…');
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                ValueListenableBuilder<String>(
                  valueListenable: progress,
                  builder: (_, value, __) => Text(
                    value,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final result = await applyJsonBackup(widget.db, root, mode: mode);
      if (!mounted) return;
      Navigator.of(context).pop();
      WidgetsBinding.instance.addPostFrameCallback((_) => progress.dispose());
      setState(() {
        _busy = false;
        _status = result.summary;
        _statusIsError = false;
      });
      messenger.showSnackBar(SnackBar(content: Text(result.summary)));
    } on JsonBackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.message;
        _statusIsError = true;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Restore failed: $e';
        _statusIsError = true;
        _busy = false;
      });
    }
  }

  Future<RestoreMode?> _chooseMode(JsonBackupData data) {
    RestoreMode selected = RestoreMode.merge;
    final fmt = DateFormat('d MMM y');
    final filter = data.filterFrom != null ||
            data.filterTo != null ||
            data.filterCategory != null
        ? 'This backup is filtered'
            '${data.filterFrom != null ? ' from ${fmt.format(data.filterFrom!)}' : ''}'
            '${data.filterTo != null ? ' to ${fmt.format(data.filterTo!)}' : ''}'
            '${data.filterCategory != null ? ' · ${data.filterCategory}' : ''}.\n'
            'Only the matching transactions are included.'
        : null;

    return showDialog<RestoreMode>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Restore JSON backup'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${data.transactions.length} transactions · '
                  '${data.categories.length} categories · '
                  '${data.budgets.length} budgets · '
                  '${data.rules.length} rules · '
                  '${data.tags.length} tags · '
                  '${data.assets.length} assets · '
                  '${data.holdings.length} holdings',
                ),
                if (filter != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    filter,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.merge,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Merge'),
                  subtitle: const Text(
                    'Keep what is in Pesa Planner now and add only what the '
                    'backup is missing. Nothing already saved is changed.',
                  ),
                ),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.overwrite,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Replace everything'),
                  subtitle: const Text(
                    'Delete all current data and load this backup. This cannot '
                    'be undone.',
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Restore JSON backup')),
      body: ContentWidth(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FadeSlideIn(
              index: 0,
              child: Text(
                'Choose a .json backup made by Pesa Planner. Check what is in '
                'it, then pick Merge or Replace. Merge keeps your current data; '
                'Replace deletes it first.',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              index: 1,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.data_object_rounded,
                          color: cs.primary,
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('JSON backup',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                'Readable backup of transactions and settings. '
                                'Restoring replaces or merges the whole database.',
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
                        onPressed: _busy ? null : _restore,
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Choose JSON file…'),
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
          ],
        ),
      ),
    );
  }
}

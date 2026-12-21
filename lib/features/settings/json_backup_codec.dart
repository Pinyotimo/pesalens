import 'dart:convert';
import 'dart:isolate';

import '../../data/database.dart';

import 'json_backup_format.dart';
import 'backup_crypto.dart';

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
    final goals = await (db.select(db.savingsGoals).get());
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
      'goals': [
        for (final g in goals)
          JsonGoal(
            name: g.name,
            targetAmount: g.targetAmount,
            savedAmount: g.savedAmount,
            deadline: g.deadline,
          ).toJson(),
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

  /// Decodes backup text. An encrypted backup needs [passphrase]; without it
  /// [EncryptedBackupException] tells the caller to ask for one.
  Future<Map<String, Object?>> decode(String json, {String? passphrase}) async {
    try {
      if (isEncryptedBackup(json)) {
        if (passphrase == null) throw const EncryptedBackupException();
        json = await decryptBackupJson(json, passphrase);
      }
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

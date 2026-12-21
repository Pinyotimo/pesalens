import '../../core/models/mpesa_transaction.dart';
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

class JsonGoal {
  const JsonGoal({
    required this.name,
    required this.targetAmount,
    required this.savedAmount,
    required this.deadline,
  });

  final String name;
  final double targetAmount;
  final double savedAmount;
  final DateTime? deadline;

  Map<String, Object?> toJson() => {
        'name': name,
        'targetAmount': targetAmount,
        'savedAmount': savedAmount,
        'deadline': deadline?.toUtc().toIso8601String(),
      };

  static JsonGoal fromJson(Map<String, Object?> json, int index) {
    final where = 'Goal ${index + 1}';
    return JsonGoal(
      name: _string(json, 'name', where),
      targetAmount: _number(json, 'targetAmount', where),
      savedAmount:
          _number(json, 'savedAmount', where, required: false, defaultValue: 0),
      deadline: _optionalDate(json, 'deadline', where),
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
    this.goals = const [],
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

  /// Absent in backups made before savings goals existed.
  final List<JsonGoal> goals;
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
    final goalsRaw = _list(root, 'goals');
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
      goals: goalsRaw
          .map((e) => JsonGoal.fromJson(
              Map<String, Object?>.from(e as Map), goalsRaw.indexOf(e)))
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

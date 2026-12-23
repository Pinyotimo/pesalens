import 'package:drift/drift.dart' show InsertMode, Value;

import '../../data/database.dart';

import 'json_backup_format.dart';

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
    this.addedGoals = 0,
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
  final int addedGoals;

  int get totalAdded =>
      addedGoals +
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
      final addedGoals = await _insertGoals(db, data.goals, existing: const {});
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
        addedGoals: addedGoals,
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

    final insertedGoals = await _insertGoals(
      db,
      data.goals,
      existing:
          (await db.select(db.savingsGoals).get()).map((g) => g.name).toSet(),
    );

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
      addedGoals: insertedGoals,
    );
  });
}

/// Inserts goals whose names are not in [existing]. Returns how many.
Future<int> _insertGoals(
  AppDb db,
  List<JsonGoal> goals, {
  required Set<String> existing,
}) async {
  final seen = {...existing};
  var added = 0;
  for (final g in goals) {
    if (!seen.add(g.name)) continue;
    await db.into(db.savingsGoals).insert(
          SavingsGoalsCompanion.insert(
            name: g.name,
            targetAmount: g.targetAmount,
            savedAmount: Value(g.savedAmount),
            deadline: Value(g.deadline),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    added++;
  }
  return added;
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
  await db.delete(db.savingsGoals).go();
  await db.delete(db.categoryRules).go();
  await db.delete(db.tags).go();
  await db.delete(db.transactionTags).go();
  await db.delete(db.assets).go();
  await db.delete(db.stockHoldings).go();
  await db.delete(db.nseTickers).go();
  await db.delete(db.nsePriceHistory).go();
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

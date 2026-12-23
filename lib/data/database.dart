import 'dart:io';
import 'package:drift/drift.dart';

import '../core/models/holding_value.dart';
import '../core/models/nse_quote.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../core/bucket.dart';
import '../core/categories.dart';
import '../core/models/mpesa_transaction.dart' as m;

part 'database.g.dart';

@DataClassName('TxRow')
class Transactions extends Table {
  TextColumn get code => text()();
  TextColumn get type => text()();
  RealColumn get amount => real()();
  RealColumn get fee => real().withDefault(const Constant(0))();
  RealColumn get balance => real().nullable()();
  TextColumn get counterparty => text().nullable()();
  TextColumn get account => text().nullable()();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get category =>
      text().withDefault(const Constant('Uncategorized'))();
  BoolColumn get categoryLocked =>
      boolean().withDefault(const Constant(false))();

  /// Where the transaction came from: 'mpesa', or a bank sender id once the
  /// bank parsers land ('equity', 'kcb', 'coop', 'ncba').
  TextColumn get source => text().withDefault(const Constant('mpesa'))();

  /// How this counts in reports: Expense, Income, Transfer or Drain.
  /// Editable by the user; see core/bucket.dart.
  TextColumn get bucket => text().withDefault(const Constant('Expense'))();

  /// User-written description; null means "use the generated one".
  TextColumn get note => text().nullable()();
  TextColumn get raw => text()();

  @override
  Set<Column> get primaryKey => {code};
}

/// Codes the user deleted, so a later SMS import does not bring them back.
class DeletedTransactions extends Table {
  TextColumn get code => text()();

  @override
  Set<Column> get primaryKey => {code};
}

class CategoryRules extends Table {
  TextColumn get pattern => text()(); // lowercase counterparty
  TextColumn get category => text()();

  @override
  Set<Column> get primaryKey => {pattern};
}

class UnparsedMessages extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get body => text().unique()();
  DateTimeColumn get receivedAt => dateTime().nullable()();
}

class CustomCategories extends Table {
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {name};
}

/// Monthly spending limit per category.
class Budgets extends Table {
  TextColumn get category => text()();
  RealColumn get monthlyLimit => real()();

  @override
  Set<Column> get primaryKey => {category};
}

/// A savings target the user is working towards.
class SavingsGoals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique()();
  RealColumn get targetAmount => real()();
  RealColumn get savedAmount => real().withDefault(const Constant(0))();
  DateTimeColumn get deadline => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Things the user owns (or owes, when [isLiability] is true).
class Assets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  RealColumn get value => real()();
  BoolColumn get isLiability => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();
}

/// Cached NSE quote for one ticker, refreshed by the proxy during trading hours.
class NseTickers extends Table {
  TextColumn get symbol => text()();
  TextColumn get name => text().nullable()();
  RealColumn get price => real()();
  RealColumn get change => real().nullable()();
  RealColumn get changePercent => real().nullable()();
  IntColumn get volume => integer().nullable()();
  RealColumn get dividendYield => real().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {symbol};
}

/// One closing price per symbol per day, recorded on each feed refresh so
/// price charts have something to draw. The feed itself has no history.
class NsePriceHistory extends Table {
  TextColumn get symbol => text()();
  DateTimeColumn get day => dateTime()();
  RealColumn get price => real()();

  @override
  Set<Column> get primaryKey => {symbol, day};
}

/// A share holding. Market value is read from [NseTickers], so one price feed
/// updates every holding.
class StockHoldings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get symbol => text()();
  RealColumn get shares => real()();
  RealColumn get avgBuyPrice => real()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// User-defined tags for transactions (e.g. #SideHustle).
class Tags extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// ARGB colour integer, so the label keeps its colour in dark mode too.
  IntColumn get color => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Join table: which tags sit on which transaction.
class TransactionTags extends Table {
  TextColumn get code => text()();
  IntColumn get tagId => integer()();

  @override
  Set<Column> get primaryKey => {code, tagId};
}

/// A tag plus how many transactions carry it.
class TagItem {
  const TagItem({
    required this.id,
    required this.name,
    required this.color,
    required this.count,
  });

  final int id;
  final String name;
  final int color;
  final int count;
}

@DriftDatabase(tables: [
  Transactions,
  CategoryRules,
  UnparsedMessages,
  CustomCategories,
  Budgets,
  Assets,
  NseTickers,
  NsePriceHistory,
  StockHoldings,
  DeletedTransactions,
  Tags,
  TransactionTags,
  SavingsGoals
])
class AppDb extends _$AppDb {
  AppDb({QueryExecutor? executor}) : super(executor ?? _open());

  /// Opens an in-memory (or injected) database for tests.
  AppDb.forTesting(QueryExecutor executor) : this(executor: executor);

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(customCategories);
            await m.createTable(budgets);
            await m.createTable(assets);
          }
          if (from < 3) {
            await m.addColumn(transactions, transactions.source);
          }
          if (from < 4) {
            await m.createTable(nseTickers);
            await m.createTable(stockHoldings);
          }
          if (from < 5) {
            await m.addColumn(transactions, transactions.bucket);
            await m.addColumn(transactions, transactions.note);
            await m.createTable(deletedTransactions);
            // Same mapping as defaultBucketForType().
            await customStatement(
              "UPDATE transactions SET bucket = CASE type "
              "WHEN 'received' THEN 'Income' "
              "WHEN 'fuliza' THEN 'Drain' "
              "WHEN 'transfer' THEN 'Transfer' "
              "WHEN 'deposit' THEN 'Transfer' "
              "ELSE 'Expense' END",
            );
          }
          if (from < 6) {
            await m.createTable(tags);
            await m.createTable(transactionTags);
          }
          if (from < 7) {
            await m.createTable(savingsGoals);
          }
          if (from < 8) {
            await m.createTable(nsePriceHistory);
          }
        },
      );

  // --- Savings goals -------------------------------------------------------

  Future<List<SavingsGoal>> goals() =>
      (select(savingsGoals)..orderBy([(g) => OrderingTerm.asc(g.createdAt)]))
          .get();

  /// Returns false when a goal with this name already exists.
  Future<bool> addGoal(String name, double target,
      {double saved = 0, DateTime? deadline}) async {
    final clean = name.trim();
    final exists = await (select(savingsGoals)
          ..where((g) => g.name.equals(clean)))
        .getSingleOrNull();
    if (exists != null) return false;
    await into(savingsGoals).insert(
      SavingsGoalsCompanion.insert(
        name: clean,
        targetAmount: target,
        savedAmount: Value(saved),
        deadline: Value(deadline),
      ),
    );
    return true;
  }

  Future<void> updateGoal(int id,
          {required String name, required double target, DateTime? deadline}) =>
      (update(savingsGoals)..where((g) => g.id.equals(id))).write(
        SavingsGoalsCompanion(
          name: Value(name.trim()),
          targetAmount: Value(target),
          deadline: Value(deadline),
        ),
      );

  /// Adds [delta] (negative to withdraw) to a goal, never going below zero.
  Future<void> adjustGoalSaved(int id, double delta) async {
    final g = await (select(savingsGoals)..where((x) => x.id.equals(id)))
        .getSingleOrNull();
    if (g == null) return;
    final next = (g.savedAmount + delta) < 0 ? 0.0 : g.savedAmount + delta;
    await (update(savingsGoals)..where((x) => x.id.equals(id)))
        .write(SavingsGoalsCompanion(savedAmount: Value(next)));
  }

  Future<void> deleteGoal(int id) =>
      (delete(savingsGoals)..where((g) => g.id.equals(id))).go();

  /// Returns false if the transaction code already exists (dedupe).
  Future<bool> addTransaction(
    m.MpesaTransaction tx,
    String category,
    DateTime fallback, {
    String source = 'mpesa',
  }) async {
    final exists = await (select(transactions)
          ..where((t) => t.code.equals(tx.code)))
        .getSingleOrNull();
    if (exists != null) return false;
    final deleted = await (select(deletedTransactions)
          ..where((d) => d.code.equals(tx.code)))
        .getSingleOrNull();
    if (deleted != null) return false;
    await into(transactions).insert(TransactionsCompanion.insert(
      code: tx.code,
      type: tx.type.name,
      amount: tx.amount,
      fee: Value(tx.fee),
      balance: Value(tx.balance),
      counterparty: Value(tx.counterparty),
      account: Value(tx.account),
      timestamp: tx.timestamp ?? fallback,
      category: Value(category),
      source: Value(source),
      bucket: Value(defaultBucketForType(tx.type.name)),
      raw: tx.raw,
    ));
    return true;
  }

  Future<void> addUnparsed(String body, DateTime? at) =>
      into(unparsedMessages).insert(
        UnparsedMessagesCompanion.insert(body: body, receivedAt: Value(at)),
        mode: InsertMode.insertOrIgnore,
      );

  Future<Map<String, String>> learnedRules() async => {
        for (final r in await select(categoryRules).get()) r.pattern: r.category
      };

  /// User correction: locks this row and learns the counterparty -> category rule.
  Future<void> setCategory(String code, String category,
      {bool learn = true}) async {
    final row = await (select(transactions)..where((t) => t.code.equals(code)))
        .getSingle();
    await (update(transactions)..where((t) => t.code.equals(code))).write(
        TransactionsCompanion(
            category: Value(category), categoryLocked: const Value(true)));

    final who = row.counterparty?.toLowerCase();
    if (learn && who != null) {
      await into(categoryRules).insertOnConflictUpdate(
          CategoryRulesCompanion.insert(pattern: who, category: category));
      await (update(transactions)
            ..where((t) =>
                t.counterparty.lower().equals(who) &
                t.categoryLocked.equals(false)))
          .write(TransactionsCompanion(category: Value(category)));
    }
  }

  Future<List<TxRow>> between(DateTime from, DateTime to) =>
      (select(transactions)
            ..where((t) => t.timestamp.isBetweenValues(from, to))
            ..orderBy([(t) => OrderingTerm.desc(t.timestamp)]))
          .get();

  Future<List<TxRow>> all() =>
      (select(transactions)..orderBy([(t) => OrderingTerm.desc(t.timestamp)]))
          .get();

  /// One-off repair for rows written before the `source` column existed.
  Future<void> backfillSource() => customStatement(
        "UPDATE transactions SET source = 'mpesa' WHERE source IS NULL",
      );

  Future<List<NseTicker>> tickers() =>
      (select(nseTickers)..orderBy([(t) => OrderingTerm.asc(t.symbol)])).get();

  /// Daily prices per symbol, oldest first.
  Future<Map<String, List<({DateTime day, double price})>>>
      priceHistory() async {
    final rows = await (select(nsePriceHistory)
          ..orderBy([(p) => OrderingTerm.asc(p.day)]))
        .get();
    final out = <String, List<({DateTime day, double price})>>{};
    for (final r in rows) {
      (out[r.symbol] ??= []).add((day: r.day, price: r.price));
    }
    return out;
  }

  Future<List<StockHolding>> holdings() =>
      (select(stockHoldings)..orderBy([(h) => OrderingTerm.asc(h.symbol)]))
          .get();

  /// Replaces the cached quote book with the latest feed from the proxy.
  Future<void> replaceTickers(List<NseQuote> quotes) async {
    await transaction(() async {
      await delete(nseTickers).go();
      for (final q in quotes) {
        await into(nseTickers).insert(NseTickersCompanion.insert(
          symbol: q.symbol,
          name: Value(q.name),
          price: q.price,
          change: Value(q.change),
          changePercent: Value(q.changePercent),
          volume: Value(q.volume),
          dividendYield: Value(q.dividendYield),
          updatedAt: q.updatedAt,
        ));
        final at = q.updatedAt.toLocal();
        await into(nsePriceHistory)
            .insertOnConflictUpdate(NsePriceHistoryCompanion.insert(
          symbol: q.symbol,
          day: DateTime(at.year, at.month, at.day),
          price: q.price,
        ));
      }
    });
  }

  Future<int> addHolding(
    String symbol,
    double shares,
    double avgBuyPrice, {
    DateTime? createdAt,
  }) =>
      into(stockHoldings).insert(StockHoldingsCompanion.insert(
        symbol: symbol,
        shares: shares,
        avgBuyPrice: avgBuyPrice,
        createdAt: createdAt ?? DateTime.now(),
      ));

  /// Inserts when [id] is null, otherwise updates that holding.
  Future<int> saveHolding(
    int? id,
    String symbol,
    double shares,
    double avgBuyPrice,
  ) async {
    if (id == null) {
      return addHolding(symbol, shares, avgBuyPrice);
    }
    return (update(stockHoldings)..where((t) => t.id.equals(id))).write(
      StockHoldingsCompanion(
        symbol: Value(symbol),
        shares: Value(shares),
        avgBuyPrice: Value(avgBuyPrice),
      ),
    );
  }

  Future<int> deleteHolding(int id) =>
      (delete(stockHoldings)..where((t) => t.id.equals(id))).go();

  /// Holdings joined to the latest cached price.
  /// Latest cached price per symbol (empty when no feed has been synced).
  Future<Map<String, double>> prices() async {
    final rows = await tickers();
    return {for (final t in rows) t.symbol: t.price};
  }

  Future<List<HoldingValue>> holdingsWithPrices() async {
    final prices = {for (final t in await tickers()) t.symbol: t.price};
    return [
      for (final h in await holdings())
        HoldingValue(
          id: h.id,
          symbol: h.symbol,
          shares: h.shares,
          avgBuyPrice: h.avgBuyPrice,
          price: prices[h.symbol] ?? 0,
        ),
    ];
  }

  Future<List<TagItem>> tagsWithCounts() async {
    final rows =
        await (select(tags)..orderBy([(t) => OrderingTerm.asc(t.name)])).get();
    return [
      for (final t in rows)
        TagItem(
          id: t.id,
          name: t.name,
          color: t.color,
          count: (await (select(transactionTags)
                    ..where((x) => x.tagId.equals(t.id)))
                  .get())
              .length,
        ),
    ];
  }

  Future<int> addTag(String name, int color) => into(tags).insert(
        TagsCompanion.insert(
          name: name,
          color: Value(color),
          createdAt: DateTime.now(),
        ),
      );

  Future<int> renameTag(int id, String name) =>
      (update(tags)..where((t) => t.id.equals(id)))
          .write(TagsCompanion(name: Value(name)));

  /// Deletes the tag and every link to it.
  Future<int> deleteTag(int id) => transaction(() async {
        await (delete(transactionTags)..where((t) => t.tagId.equals(id))).go();
        return (delete(tags)..where((t) => t.id.equals(id))).go();
      });

  Future<void> addTagToTransaction(String code, int tagId) =>
      into(transactionTags).insertOnConflictUpdate(
        TransactionTagsCompanion.insert(code: code, tagId: tagId),
      );

  Future<void> removeTagFromTransaction(String code, int tagId) => (delete(
        transactionTags,
      )..where(
              (t) => t.code.equals(code) & t.tagId.equals(tagId),
            ))
          .go();

  Future<List<String>> unparsedBodies() => (select(unparsedMessages)
        ..orderBy([(t) => OrderingTerm.desc(t.receivedAt)]))
      .get()
      .then((rows) => rows.map((r) => r.body).toList());

  Future<List<String>> uncategorizedCounterparties() async {
    final rows = await (select(transactions)
          ..where((t) =>
              t.category.equals('Uncategorized') &
              t.categoryLocked.equals(false) &
              t.counterparty.isNotNull()))
        .get();
    return rows.map((r) => r.counterparty!).toSet().toList();
  }

  /// AI/bulk assignment: does NOT lock rows or create a learned rule.
  Future<void> applyAiCategory(
          String who, String category) =>
      (update(transactions)
            ..where((t) =>
                t.counterparty.equals(who) &
                t.categoryLocked.equals(false) &
                t.category.equals('Uncategorized')))
          .write(TransactionsCompanion(category: Value(category)));
}

extension CategoryDb on AppDb {
  /// Built-in categories followed by user-created ones (alphabetical).
  Future<List<String>> allCategories() async {
    final custom = (await select(customCategories).get())
        .map((c) => c.name)
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [...kCategories, ...custom];
  }

  Future<Set<String>> customCategoryNames() async =>
      (await select(customCategories).get()).map((c) => c.name).toSet();

  /// Returns the stored name, or null when empty / already exists.
  Future<String?> addCategory(String raw) async {
    final name = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty || name.length > 40) return null;
    final existing = await allCategories();
    if (existing.any((c) => c.toLowerCase() == name.toLowerCase()) ||
        name.toLowerCase() == 'uncategorized') {
      return null;
    }
    await into(customCategories)
        .insert(CustomCategoriesCompanion.insert(name: name));
    return name;
  }

  /// Renames a custom category everywhere it is used. False if not allowed.
  Future<bool> renameCategory(String old, String raw) async {
    final name = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty || name.length > 40 || name == old) return false;
    if (!(await customCategoryNames()).contains(old)) return false;
    final existing = await allCategories();
    if (existing.any((c) => c.toLowerCase() == name.toLowerCase())) {
      return false;
    }
    await transaction(() async {
      await (delete(customCategories)..where((c) => c.name.equals(old))).go();
      await into(customCategories)
          .insert(CustomCategoriesCompanion.insert(name: name));
      await (update(transactions)..where((t) => t.category.equals(old)))
          .write(TransactionsCompanion(category: Value(name)));
      await (update(categoryRules)..where((r) => r.category.equals(old)))
          .write(CategoryRulesCompanion(category: Value(name)));
      final b = await (select(budgets)..where((x) => x.category.equals(old)))
          .getSingleOrNull();
      if (b != null) {
        await (delete(budgets)..where((x) => x.category.equals(old))).go();
        await into(budgets).insert(BudgetsCompanion.insert(
            category: name, monthlyLimit: b.monthlyLimit));
      }
    });
    return true;
  }

  /// Deletes a custom category; its transactions move to "Other".
  Future<void> deleteCategory(String name) async {
    if (!(await customCategoryNames()).contains(name)) return;
    await transaction(() async {
      await (update(transactions)..where((t) => t.category.equals(name)))
          .write(const TransactionsCompanion(category: Value('Other')));
      await (delete(categoryRules)..where((r) => r.category.equals(name))).go();
      await (delete(budgets)..where((b) => b.category.equals(name))).go();
      await (delete(customCategories)..where((c) => c.name.equals(name))).go();
    });
  }

  Future<Map<String, double>> budgetMap() async =>
      {for (final b in await select(budgets).get()) b.category: b.monthlyLimit};

  Future<void> setBudget(String category, double limit) =>
      into(budgets).insertOnConflictUpdate(
          BudgetsCompanion.insert(category: category, monthlyLimit: limit));

  Future<void> deleteBudget(String category) =>
      (delete(budgets)..where((b) => b.category.equals(category))).go();

  Future<List<Asset>> assetList() =>
      (select(assets)..orderBy([(a) => OrderingTerm.desc(a.value)])).get();

  Future<void> saveAsset(
      {int? id,
      required String name,
      required String kind,
      required double value,
      required bool isLiability}) async {
    final row = AssetsCompanion(
      name: Value(name),
      kind: Value(kind),
      value: Value(value),
      isLiability: Value(isLiability),
      updatedAt: Value(DateTime.now()),
    );
    if (id == null) {
      await into(assets).insert(row);
    } else {
      await (update(assets)..where((a) => a.id.equals(id))).write(row);
    }
  }

  Future<void> deleteAsset(int id) =>
      (delete(assets)..where((a) => a.id.equals(id))).go();

  /// Most recent M-Pesa balance reported in an SMS, with its time.
  Future<({double balance, DateTime at})?> latestBalance() async {
    final r = await (select(transactions)
          // A bank's SMS reports the bank account's balance, not M-Pesa's.
          ..where((t) =>
              t.balance.isNotNull() &
              (t.source.isNull() | t.source.isIn(const ['mpesa', 'csv'])))
          ..orderBy([(t) => OrderingTerm.desc(t.timestamp)])
          ..limit(1))
        .getSingleOrNull();
    if (r == null) return null;
    return (balance: r.balance!, at: r.timestamp);
  }

  Future<List<TxRow>> recent(int n) => (select(transactions)
        ..orderBy([(t) => OrderingTerm.desc(t.timestamp)])
        ..limit(n))
      .get();
}

/// A saved payee rule plus how many transactions it currently explains.
class RuleSummary {
  final String pattern;
  final String category;
  final int uses;
  const RuleSummary(this.pattern, this.category, this.uses);
}

extension RuleDb on AppDb {
  /// All saved rules, most-used first.
  Future<List<RuleSummary>> ruleList() async {
    final rules = await select(categoryRules).get();
    final rows = await select(transactions).get();
    final counts = <String, int>{};
    for (final r in rows) {
      final who = r.counterparty?.toLowerCase();
      if (who != null) counts[who] = (counts[who] ?? 0) + 1;
    }
    return rules
        .map((r) => RuleSummary(r.pattern, r.category, counts[r.pattern] ?? 0))
        .toList()
      ..sort((a, b) {
        final byUse = b.uses.compareTo(a.uses);
        return byUse != 0 ? byUse : a.pattern.compareTo(b.pattern);
      });
  }

  /// Changes a rule and re-categorises uncategorised rows from that payee.
  /// Locked rows are user decisions and stay untouched.
  /// Returns how many transactions were re-categorised.
  Future<int> updateRule(String pattern, String category) async {
    final key = pattern.trim().toLowerCase();
    await into(categoryRules).insertOnConflictUpdate(
        CategoryRulesCompanion.insert(pattern: key, category: category));
    final moved = await (update(transactions)
          ..where((t) =>
              t.counterparty.lower().equals(key) &
              t.category.equals('Uncategorized') &
              t.categoryLocked.equals(false)))
        .write(TransactionsCompanion(category: Value(category)));
    return moved;
  }

  /// Removes a rule. Categories already stored on transactions are kept.
  Future<bool> deleteRule(String pattern) async {
    final deleted = await (delete(categoryRules)
          ..where((r) => r.pattern.equals(pattern.trim().toLowerCase())))
        .go();
    return deleted > 0;
  }
}

/// Single-transaction edits made from the details screen.
extension TxEditDb on AppDb {
  Future<TxRow?> transactionByCode(String code) =>
      (select(transactions)..where((t) => t.code.equals(code)))
          .getSingleOrNull();

  /// Other transactions from the same payee (normalised), excluding [code].
  Future<List<TxRow>> similarTransactions(String code) async {
    final me = await transactionByCode(code);
    final who = me?.counterparty;
    if (who == null) return [];
    final key = normalizePayee(who);
    if (key.isEmpty) return [];
    final rows = await (select(transactions)
          ..where(
              (t) => t.counterparty.isNotNull() & t.code.equals(code).not()))
        .get();
    return rows.where((r) => normalizePayee(r.counterparty!) == key).toList();
  }

  /// Changes only this transaction, whatever it was before (locked or not).
  /// Marks it user-edited and leaves any saved payee rule alone.
  Future<void> setCategoryOnly(String code, String category) =>
      (update(transactions)..where((t) => t.code.equals(code))).write(
          TransactionsCompanion(
              category: Value(category), categoryLocked: const Value(true)));

  /// Changes this transaction and every similar one, and saves the payee rule
  /// so future imports use [category]. Returns how many rows changed.
  Future<int> setCategoryForPayee(String code, String category) async {
    final me = await transactionByCode(code);
    if (me == null) return 0;
    final codes = [
      code,
      ...(await similarTransactions(code)).map((r) => r.code)
    ];
    await transaction(() async {
      await (update(transactions)..where((t) => t.code.isIn(codes))).write(
          TransactionsCompanion(
              category: Value(category), categoryLocked: const Value(true)));
      final who = me.counterparty?.toLowerCase();
      if (who != null) {
        await into(categoryRules).insertOnConflictUpdate(
            CategoryRulesCompanion.insert(pattern: who, category: category));
      }
    });
    return codes.length;
  }

  Future<void> setBucket(String code, String bucket) {
    assert(Bucket.all.contains(bucket));
    return (update(transactions)..where((t) => t.code.equals(code)))
        .write(TransactionsCompanion(bucket: Value(bucket)));
  }

  /// An empty note clears it, restoring the generated description.
  Future<void> setNote(String code, String? note) {
    final clean = note?.trim();
    return (update(transactions)..where((t) => t.code.equals(code))).write(
        TransactionsCompanion(
            note: Value(clean == null || clean.isEmpty ? null : clean)));
  }

  /// Removes the transaction and remembers its code so imports skip it.
  Future<void> deleteTransaction(String code) => transaction(() async {
        await (delete(transactions)..where((t) => t.code.equals(code))).go();
        await into(deletedTransactions).insert(
            DeletedTransactionsCompanion.insert(code: code),
            mode: InsertMode.insertOrIgnore);
      });
}

extension BulkCategorizeDb on AppDb {
  /// Re-labels unlocked transactions in [codes]; locked rows are skipped.
  /// Returns (updated, skippedLocked).
  Future<(int, int)> setCategoriesBulk(
      List<String> codes, String category) async {
    final unique = codes.toSet();
    if (unique.isEmpty) return (0, 0);
    final rows =
        await (select(transactions)..where((t) => t.code.isIn(unique))).get();
    final updatable = <String>[];
    var skipped = 0;
    for (final r in rows) {
      if (r.categoryLocked) {
        skipped++;
      } else {
        updatable.add(r.code);
      }
    }
    if (updatable.isEmpty) return (0, skipped);
    await (update(transactions)..where((t) => t.code.isIn(updatable)))
        .write(TransactionsCompanion(category: Value(category)));
    return (updatable.length, skipped);
  }
}

LazyDatabase _open() => LazyDatabase(() async {
      final dir = await getApplicationDocumentsDirectory();
      return NativeDatabase.createInBackground(
          File(p.join(dir.path, 'mpesa.db')));
    });

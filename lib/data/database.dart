import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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
  TextColumn get raw => text()();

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

@DriftDatabase(tables: [Transactions, CategoryRules, UnparsedMessages])
class AppDb extends _$AppDb {
  AppDb() : super(_open());

  @override
  int get schemaVersion => 1;

  /// Returns false if the transaction code already exists (dedupe).
  Future<bool> addTransaction(
      m.MpesaTransaction tx, String category, DateTime fallback) async {
    final exists = await (select(transactions)
          ..where((t) => t.code.equals(tx.code)))
        .getSingleOrNull();
    if (exists != null) return false;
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
        for (final r in await select(categoryRules).get())
          r.pattern: r.category
      };

  /// User correction: locks this row and learns the counterparty -> category rule.
  Future<void> setCategory(String code, String category,
      {bool learn = true}) async {
    final row = await (select(transactions)
          ..where((t) => t.code.equals(code)))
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

  Future<List<TxRow>> all() => (select(transactions)
        ..orderBy([(t) => OrderingTerm.desc(t.timestamp)]))
      .get();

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
  Future<void> applyAiCategory(String who, String category) =>
      (update(transactions)
            ..where((t) =>
                t.counterparty.equals(who) &
                t.categoryLocked.equals(false) &
                t.category.equals('Uncategorized')))
          .write(TransactionsCompanion(category: Value(category)));
}

LazyDatabase _open() => LazyDatabase(() async {
      final dir = await getApplicationDocumentsDirectory();
      return NativeDatabase.createInBackground(
          File(p.join(dir.path, 'mpesa.db')));
    });

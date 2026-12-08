import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/bucket.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/reports/report_service.dart';
import 'package:sqlite3/sqlite3.dart';

MpesaTransaction mk(String code, String? who,
        {TxType type = TxType.till, double amount = 100}) =>
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      counterparty: who,
      timestamp: DateTime(2026, 12, 10, 12),
      raw: 'raw $code',
    );

TxRow row(String code, String type, double amount, String bucket,
        {String category = 'Other'}) =>
    TxRow(
      code: code,
      type: type,
      amount: amount,
      fee: 0,
      timestamp: DateTime(2026, 12, 10, 12),
      category: category,
      categoryLocked: false,
      source: 'mpesa',
      bucket: bucket,
      raw: '',
    );

void main() {
  group('bucket helpers', () {
    test('default bucket follows the transaction type', () {
      expect(defaultBucketForType('received'), Bucket.income);
      expect(defaultBucketForType('sent'), Bucket.expense);
      expect(defaultBucketForType('paybill'), Bucket.expense);
      expect(defaultBucketForType('till'), Bucket.expense);
      expect(defaultBucketForType('withdraw'), Bucket.expense);
      expect(defaultBucketForType('airtime'), Bucket.expense);
      expect(defaultBucketForType('fuliza'), Bucket.drain);
      expect(defaultBucketForType('transfer'), Bucket.transfer);
      expect(defaultBucketForType('deposit'), Bucket.transfer);
      expect(defaultBucketForType('something-new'), Bucket.expense);
    });

    test('Drain is shown as Fuliza/Drain', () {
      expect(Bucket.label(Bucket.drain), 'Fuliza/Drain');
      expect(Bucket.label(Bucket.transfer), 'Transfer');
    });

    test('payee matching ignores case, spacing and trailing dots', () {
      expect(normalizePayee('NAIVAS  Supermarket Komarock.'),
          normalizePayee('naivas supermarket komarock'));
      expect(normalizePayee('A'), isNot(normalizePayee('B')));
    });
  });

  group('summarize uses the bucket, not the type', () {
    test('only Expense counts as spending and only Income as income', () {
      final s = summarize([
        row('1', 'till', 500, Bucket.expense, category: 'Groceries'),
        row('2', 'received', 900, Bucket.income),
        row('3', 'sent', 300, Bucket.transfer),
        row('4', 'fuliza', 2000, Bucket.drain),
      ]);
      expect(s.expenses, 500);
      expect(s.income, 900);
      expect(s.byCategory, {'Groceries': 500});
    });

    test('a bank move re-marked from Expense to Transfer stops counting', () {
      final before = summarize([row('1', 'withdraw', 800, Bucket.expense)]);
      final after = summarize([row('1', 'withdraw', 800, Bucket.transfer)]);
      expect(before.expenses, 800);
      expect(after.expenses, 0);
      expect(after.byCategory, isEmpty);
    });

    test('a received row can be re-marked as Transfer', () {
      final s = summarize([row('1', 'received', 1000, Bucket.transfer)]);
      expect(s.income, 0);
    });

    test('buildTrend only plots Expense rows', () {
      final range = rangeFor(ReportPeriod.daily, DateTime(2026, 12, 10));
      final pts = buildTrend(ReportPeriod.daily, range, [
        row('1', 'till', 40, Bucket.expense),
        row('2', 'till', 900, Bucket.transfer),
        row('3', 'received', 700, Bucket.income),
      ]);
      expect(pts.map((p) => p.spent).reduce((a, b) => a + b), 40);
    });
  });

  group('editing transactions', () {
    late AppDb db;
    setUp(() => db = AppDb(executor: NativeDatabase.memory()));
    tearDown(() => db.close());

    test('new rows get their bucket from the parsed type', () async {
      await db.addTransaction(
          mk('R1', 'BOSS', type: TxType.received), 'Income', DateTime.now());
      await db.addTransaction(
          mk('S1', 'SHOP', type: TxType.sent), 'Other', DateTime.now());
      await db.addTransaction(
          mk('F1', 'Fuliza', type: TxType.fuliza), 'Other', DateTime.now());
      await db.addTransaction(
          mk('T1', 'EQUITY', type: TxType.transfer), 'Other', DateTime.now());

      expect((await db.transactionByCode('R1'))!.bucket, Bucket.income);
      expect((await db.transactionByCode('S1'))!.bucket, Bucket.expense);
      expect((await db.transactionByCode('F1'))!.bucket, Bucket.drain);
      expect((await db.transactionByCode('T1'))!.bucket, Bucket.transfer);
    });

    test('similarTransactions matches the normalised payee, excluding self',
        () async {
      for (final (code, who) in [
        ('A', 'NAIVAS Supermarket.'),
        ('B', 'naivas supermarket'),
        ('C', 'Naivas  Supermarket'),
        ('D', 'Naivas Westgate'),
      ]) {
        await db.addTransaction(mk(code, who), 'Other', DateTime.now());
      }
      await db.addTransaction(mk('E', null), 'Other', DateTime.now());

      final similar = await db.similarTransactions('A');
      expect(similar.map((r) => r.code).toSet(), {'B', 'C'});
      expect(await db.similarTransactions('E'), isEmpty);
      expect(await db.similarTransactions('missing'), isEmpty);
    });

    test('setCategoryOnly works on locked rows and saves no rule', () async {
      await db.addTransaction(mk('A', 'SHOP'), 'Other', DateTime.now());
      await db.setCategory('A', 'Shopping', learn: false);

      await db.setCategoryOnly('A', 'Transport');

      final a = (await db.transactionByCode('A'))!;
      expect(a.category, 'Transport');
      expect(a.categoryLocked, isTrue);
      expect(await db.learnedRules(), isEmpty);
    });

    test('setCategoryForPayee updates all matches and upserts the rule',
        () async {
      await db.addTransaction(mk('A', 'SHOP'), 'Other', DateTime.now());
      await db.addTransaction(mk('B', 'Shop.'), 'Other', DateTime.now());
      await db.addTransaction(mk('C', 'ELSEWHERE'), 'Other', DateTime.now());
      await db.updateRule('shop', 'Shopping'); // an older rule to overwrite

      final n = await db.setCategoryForPayee('A', 'Transport');

      expect(n, 2);
      expect((await db.transactionByCode('A'))!.category, 'Transport');
      expect((await db.transactionByCode('B'))!.category, 'Transport');
      expect((await db.transactionByCode('B'))!.categoryLocked, isTrue);
      expect((await db.transactionByCode('C'))!.category, 'Other');
      expect((await db.learnedRules())['shop'], 'Transport');
    });

    test('setBucket and setNote persist; a blank note clears it', () async {
      await db.addTransaction(mk('A', 'SHOP'), 'Other', DateTime.now());

      await db.setBucket('A', Bucket.transfer);
      await db.setNote('A', '  lunch  ');
      var a = (await db.transactionByCode('A'))!;
      expect(a.bucket, Bucket.transfer);
      expect(a.note, 'lunch');

      await db.setNote('A', '   ');
      a = (await db.transactionByCode('A'))!;
      expect(a.note, isNull);
    });

    test('a deleted transaction is not brought back by a re-import', () async {
      await db.addTransaction(mk('A', 'SHOP'), 'Other', DateTime.now());
      await db.deleteTransaction('A');
      expect(await db.transactionByCode('A'), isNull);

      final again =
          await db.addTransaction(mk('A', 'SHOP'), 'Other', DateTime.now());
      expect(again, isFalse);
      expect(await db.all(), isEmpty);
    });
  });

  group('schema v5 migration', () {
    late Directory dir;
    late String path;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('mpesa_v4_');
      path = '${dir.path}/mpesa.db';
    });
    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('v4 rows keep their data and get a bucket from their type', () async {
      final raw = sqlite3.open(path);
      raw.execute('PRAGMA user_version = 4');
      raw.execute('''
        CREATE TABLE transactions (
          code TEXT NOT NULL,
          type TEXT NOT NULL,
          amount REAL NOT NULL,
          fee REAL NOT NULL DEFAULT 0,
          balance REAL,
          counterparty TEXT,
          account TEXT,
          timestamp INTEGER NOT NULL,
          category TEXT NOT NULL DEFAULT 'Uncategorized',
          category_locked INTEGER NOT NULL DEFAULT 0,
          source TEXT NOT NULL DEFAULT 'mpesa',
          raw TEXT NOT NULL,
          PRIMARY KEY (code)
        )
      ''');
      const types = {
        'T_RECEIVED': 'received',
        'T_SENT': 'sent',
        'T_PAYBILL': 'paybill',
        'T_TILL': 'till',
        'T_WITHDRAW': 'withdraw',
        'T_AIRTIME': 'airtime',
        'T_FULIZA': 'fuliza',
        'T_TRANSFER': 'transfer',
        'T_DEPOSIT': 'deposit',
        'T_UNKNOWN': 'unknown',
      };
      for (final e in types.entries) {
        raw.execute(
          "INSERT INTO transactions (code, type, amount, timestamp, category, raw) "
          "VALUES ('${e.key}', '${e.value}', 100, 0, 'Groceries', 'old')",
        );
      }
      raw.dispose();

      final db = AppDb(executor: NativeDatabase(File(path)));
      try {
        final rows = {for (final r in await db.all()) r.code: r};
        expect(rows, hasLength(types.length));

        expect(rows['T_RECEIVED']!.bucket, Bucket.income);
        expect(rows['T_FULIZA']!.bucket, Bucket.drain);
        expect(rows['T_TRANSFER']!.bucket, Bucket.transfer);
        expect(rows['T_DEPOSIT']!.bucket, Bucket.transfer);
        for (final c in [
          'T_SENT',
          'T_PAYBILL',
          'T_TILL',
          'T_WITHDRAW',
          'T_AIRTIME',
          'T_UNKNOWN'
        ]) {
          expect(rows[c]!.bucket, Bucket.expense, reason: c);
        }
        // Existing data survives, and the new columns are usable.
        expect(rows['T_TILL']!.category, 'Groceries');
        expect(rows['T_TILL']!.note, isNull);
        await db.deleteTransaction('T_TILL');
        expect(await db.transactionByCode('T_TILL'), isNull);
      } finally {
        await db.close();
      }
    });

    test('the migration keeps report totals the same as before', () async {
      // Before buckets: received=income, deposit/fuliza/transfer ignored,
      // everything else is spending. The migrated buckets must agree.
      final rows = [
        row('1', 'received', 1000, defaultBucketForType('received')),
        row('2', 'till', 300, defaultBucketForType('till')),
        row('3', 'deposit', 500, defaultBucketForType('deposit')),
        row('4', 'fuliza', 700, defaultBucketForType('fuliza')),
        row('5', 'transfer', 900, defaultBucketForType('transfer')),
      ];
      final s = summarize(rows);
      expect(s.income, 1000);
      expect(s.expenses, 300);
    });
  });
}

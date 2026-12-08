import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('mpesa_v2_');
    path = '${dir.path}/mpesa.db';
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  /// Creates a database on schema v2, as an install before this change.
  void createV2() {
    final raw = sqlite3.open(path);
    raw.execute('PRAGMA user_version = 2');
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
        raw TEXT NOT NULL,
        PRIMARY KEY (code)
      )
    ''');
    raw.execute(
      "INSERT INTO transactions (code, type, amount, timestamp, category, raw) "
      "VALUES ('OLD1234567', 'till', 250, 0, 'Groceries', 'old message')",
    );
    raw.dispose();
  }

  test('v2 upgrades to v3, keeps rows and backfills source = mpesa', () async {
    createV2();
    final db = AppDb(executor: NativeDatabase(File(path)));
    try {
      await db.backfillSource();
      final rows = await db.all();
      expect(rows, hasLength(1));
      expect(rows.single.code, 'OLD1234567');
      expect(rows.single.category, 'Groceries');
      expect(rows.single.source, 'mpesa');
    } finally {
      await db.close();
    }
  });

  test('v3 gains the NSE tables', () async {
    final raw = sqlite3.open(path);
    raw.execute('PRAGMA user_version = 3');
    // A real v3 install always has its transactions table (later migrations
    // alter it), so the fixture needs one too.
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
    raw.dispose();

    final db = AppDb(executor: NativeDatabase(File(path)));
    try {
      expect(await db.tickers(), isEmpty);
      expect(await db.holdings(), isEmpty);
    } finally {
      await db.close();
    }
  });

  test('new rows can carry a bank source', () async {
    createV2();
    final db = AppDb(executor: NativeDatabase(File(path)));

    final added = await db.addTransaction(
      _tx('BANK123456', 'EQUITY BANK'),
      'Bank Fees',
      DateTime(2026, 12, 10),
      source: 'equity',
    );
    expect(added, isTrue);

    final rows = await db.all();
    expect(rows.firstWhere((r) => r.code == 'BANK123456').source, 'equity');
    expect(rows.where((r) => r.source == 'mpesa'), hasLength(1));

    await db.close();
  });
}

MpesaTransaction _tx(String code, String who) => MpesaTransaction(
      code: code,
      type: TxType.withdraw,
      amount: 120,
      counterparty: who,
      timestamp: DateTime(2026, 12, 10, 9),
      raw: 'bank message',
    );

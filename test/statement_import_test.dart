import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/import/statement_import.dart';
import 'package:mpesa_planner/features/import/statement_preview.dart';
import 'package:mpesa_planner/features/import/statement_preview_screen.dart';

const _header =
    'Receipt No.,Completion Time,Details,Status,Paid In,Withdrawn,Balance\n';

String _csv(String rows) => '$_header$rows';

void main() {
  late AppDb db;

  setUp(() => db = AppDb(executor: NativeDatabase.memory()));
  tearDown(() => db.close());

  group('StatementCsvParser', () {
    test('parses the sample statement into typed rows', () {
      final result = StatementCsvParser.parse(
          File('test/fixtures/statement_sample.csv').readAsStringSync());

      expect(result.skippedNotCompleted, 2);
      // 6 valid completed rows + 2 unparseable rows (no receipt, no amount).
      expect(result.rows, hasLength(8));

      final byCode = {
        for (final r in result.rows)
          if (r.tx != null) r.tx!.code: r.tx!
      };
      expect(byCode.keys.toSet(), hasLength(6));

      final naivas = byCode['RK3X9A2B1C']!;
      expect(naivas.type, TxType.sent);
      expect(naivas.amount, 2000);
      expect(naivas.balance, 4190.50);
      expect(naivas.counterparty, 'NAIVAS SUPERMARKET, KOMAROCK');
      expect(naivas.timestamp, DateTime(2026, 11, 20, 9, 15));

      final power = byCode['QK7P2M8Z4D']!;
      expect(power.counterparty, 'KENYA POWER');
      expect(power.amount, 300);

      final received = byCode['HM4C6N7T2W']!;
      expect(received.type, TxType.received);
      expect(received.amount, 1500);
      expect(received.counterparty, 'JOHN DOE');

      final agent = byCode['VM5B8K1L9P']!;
      expect(agent.type, TxType.withdraw);
      expect(agent.amount, 1000);
      expect(agent.counterparty, 'MARY AGENT');

      // Parentheses in the withdrawn column mean the same money out.
      final salon = byCode['ZD8F5H2N6K']!;
      expect(salon.amount, 1200);
      expect(salon.amount.isNegative, isFalse);
      expect(salon.type, TxType.sent);
      expect(salon.counterparty, 'SALOON SALON');
    });

    test('ignores rows whose status is not completed', () {
      final result = StatementCsvParser.parse(_csv(
        'RC12345678,20/11/2026 09:00,Paid to ONE,Completed,0.00,100.00,900.00\n'
        'RC12345679,20/11/2026 09:05,Paid to TWO,Failed,0.00,200.00,700.00\n'
        'RC12345680,20/11/2026 09:10,Paid to THREE,Pending,0.00,300.00,400.00\n'
        'RC12345681,20/11/2026 09:15,Paid to FOUR,Rejected,0.00,400.00,0.00\n'
        'RC12345682,20/11/2026 09:20,Paid to FIVE,Success,0.00,500.00,-500.00\n',
      ));

      expect(result.rows, hasLength(2)); // completed + success
      expect(result.skippedNotCompleted, 3);
      expect(
          result.rows.map((r) => r.tx!.code),
          containsAll([
            'RC12345678',
            'RC12345682',
          ]));
      expect(result.rows.map((r) => r.tx!.code), isNot(contains('RC12345679')));
    });

    test('parses amounts with thousands separators and parentheses negatives',
        () {
      final result = StatementCsvParser.parse(_csv(
        'RC12345678,20/11/2026 09:00,Paid to ONE,Completed,0.00,"2,000.00","9,000.00"\n'
        'RC12345679,20/11/2026 09:05,Paid to TWO,Completed,0.00,"(1,200.00)","7,800.00"\n'
        'RC12345680,20/11/2026 09:10,Received from THREE,Completed,"1,500.00",0.00,"9,300.00"\n',
      ));

      expect(result.rows, hasLength(3));
      final amounts = {
        for (final r in result.rows) r.tx!.code: r.tx!.amount,
      };
      expect(amounts['RC12345678'], 2000);
      expect(amounts['RC12345679'], 1200);
      expect(amounts['RC12345680'], 1500);
      expect(result.rows.first.tx!.balance, 9000);
    });

    test('parses 24-hour times and rejects impossible dates', () {
      final result = StatementCsvParser.parse(_csv(
        'RC12345678,20/11/2026 23:45,Paid to ONE,Completed,0.00,100.00,900.00\n'
        'RC12345679,20/11/2026 00:05,Received from TWO,Completed,50.00,0.00,950.00\n'
        'RC12345680,31/02/2026 19:00,Paid to THREE,Completed,0.00,50.00,850.00\n',
      ));

      expect(result.rows, hasLength(3)); // 2 parsed + 1 impossible date
      final times = result.rows
          .where((r) => r.tx != null)
          .map((r) => r.tx!.timestamp)
          .toSet();
      expect(times, contains(DateTime(2026, 11, 20, 23, 45)));
      expect(times, contains(DateTime(2026, 11, 20, 0, 5)));
      expect(result.rows.last.tx, isNull);
      expect(result.rows.last.error, contains('time'));
    });

    test('marks malformed rows instead of guessing', () {
      final result = StatementCsvParser.parse(_csv(
        ',20/11/2026 16:00,Paid to NO RECEIPT,Completed,0.00,250.00,1000.00\n'
        'RC12345679,not a date,Paid to BAD DATE,Completed,0.00,100.00,900.00\n'
        'RC12345680,20/11/2026 18:00,Paid to NO AMOUNT,Completed,0.00,0.00,800.00\n'
        'RC12345681,31/02/2026 19:00,Paid to BAD DATE 2,Completed,0.00,50.00,750.00\n'
        'RC12345682,20/11/2026 20:00,Paid to SHIFTED AMOUNT,Completed,0.00,300.00,1,000.00\n',
      ));

      expect(result.rows, hasLength(5));
      expect(result.rows.every((r) => r.tx == null), isTrue);
      expect(result.rows.map((r) => r.error), everyElement(isNotNull));
      expect(result.rows.first.error, contains('receipt'));
      expect(result.rows[1].error, contains('time'));
      expect(result.rows[2].error, contains('amount'));
      expect(result.rows[3].error, contains('time'));
      expect(result.rows[4].error, contains('columns'));
    });

    test('rejects a file without statement columns (e.g. PDF text)', () {
      expect(
        () => StatementCsvParser.parse(
            'This is a PDF statement, not a CSV export.\n'),
        throwsA(isA<StatementFormatException>()),
      );
      expect(
        () => StatementCsvParser.parse('a,b,c\n1,2,3\n'),
        throwsA(isA<StatementFormatException>()),
      );
    });

    test('accepts common header aliases and ISO timestamps', () {
      final result = StatementCsvParser.parse(
        'Receipt Number,Transaction Time,Description,Transaction Status,'
        'Paid In,Withdrawn,Balance\n'
        'RX12345678,2026-11-20 09:15,Paid to NAIVAS SUPERMARKET,Success,'
        '0.00,500.00,"10,000.00"\n',
      );

      expect(result.rows, hasLength(1));
      final tx = result.rows.single.tx!;
      expect(tx.code, 'RX12345678');
      expect(tx.timestamp, DateTime(2026, 11, 20, 9, 15));
      expect(tx.amount, 500);
      expect(tx.type, TxType.sent);
      expect(tx.counterparty, 'NAIVAS SUPERMARKET');
      expect(tx.balance, 10000);
    });

    test('parses a semicolon-delimited file', () {
      final result = StatementCsvParser.parse(
        'Receipt No.;Completion Time;Details;Status;Paid In;Withdrawn;Balance\n'
        'RC12345678;20/11/2026 09:00;Paid to ONE;Completed;0.00;100.00;900.00\n',
      );
      expect(result.rows.single.tx!.amount, 100);
    });

    test('parses KSh amounts with commas, parentheses and signs', () {
      expect(StatementCsvParser.parseAmount('1,200.00'), 1200.0);
      expect(StatementCsvParser.parseAmount('KSh 1,200'), 1200.0);
      expect(StatementCsvParser.parseAmount('(1,200.00)'), -1200.0);
      expect(StatementCsvParser.parseAmount('-500'), -500.0);
      expect(StatementCsvParser.parseAmount('0.00'), 0.0);
      expect(StatementCsvParser.parseAmount(''), isNull);
      expect(StatementCsvParser.parseAmount('no amount here'), isNull);
    });
  });

  group('StatementImporter', () {
    test('adds valid rows, stores unparsed ones and skips non-completed',
        () async {
      final csv = File('test/fixtures/statement_sample.csv').readAsStringSync();

      final result = await StatementImporter(db).importCsv(csv);

      expect(result.scanned, 10);
      expect(result.added, 6);
      expect(result.duplicates, 0);
      expect(result.unparsed, 2);
      expect(result.skippedNotCompleted, 2);
      expect(result.summary, contains('6 new'));
      expect(result.summary, contains('2 not recognised'));

      final rows = await db.all();
      expect(rows, hasLength(6));

      final naivas = await db.transactionByCode('RK3X9A2B1C');
      expect(naivas, isNotNull);
      expect(naivas!.category, 'Groceries');
      expect(naivas.source, 'csv');
      expect(naivas.amount, 2000);

      expect((await db.transactionByCode('QK7P2M8Z4D'))!.category, 'Utilities');
      expect((await db.transactionByCode('HM4C6N7T2W'))!.category, 'Income');
      expect((await db.transactionByCode('VM5B8K1L9P'))!.category,
          'Cash Withdrawal');
      expect((await db.transactionByCode('XN2J4F6H8S'))!.category, 'Transport');

      final unparsed = await db.unparsedBodies();
      expect(unparsed, hasLength(2));
      expect(unparsed.any((b) => b.contains('SOME MERCHANT')), isTrue);
      expect(unparsed.any((b) => b.contains('UNKNOWN MERCHANT')), isTrue);
      expect(unparsed.any((b) => b.contains('TALACE')), isFalse);
    });

    test('dedupes on the same receipt code the SMS importer uses', () async {
      await db.addTransaction(
        MpesaTransaction(
          code: 'RK3X9A2B1C',
          type: TxType.withdraw,
          amount: 2000,
          counterparty: 'NAIVAS SUPERMARKET',
          timestamp: DateTime(2026, 11, 20, 9, 15),
          raw: 'SJK7XY12AB Confirmed. Ksh2,000.00 sent to NAIVAS...',
        ),
        'Groceries',
        DateTime(2026, 11, 20, 9, 15),
        source: 'mpesa',
      );

      final result = await StatementImporter(db).importCsv(
        _csv(
            'RK3X9A2B1C,20/11/2026 09:15,"Paid to NAIVAS SUPERMARKET, KOMAROCK",'
            'Completed,0.00,"2,000.00","4,190.50"\n'),
      );

      expect(result.added, 0);
      expect(result.duplicates, 1);
      expect((await db.all()).single.code, 'RK3X9A2B1C');
      expect((await db.all()).single.source, 'mpesa');
    });

    test('re-importing adds nothing new', () async {
      final csv = File('test/fixtures/statement_sample.csv').readAsStringSync();

      final first = await StatementImporter(db).importCsv(csv);
      expect(first.added, 6);

      final second = await StatementImporter(db).importCsv(csv);
      expect(second.scanned, 10);
      expect(second.added, 0);
      expect(second.duplicates, 6);
      expect(await db.all(), hasLength(6));
    });
  });

  group('bank CSV', () {
    test('parses a signed Amount column into stable synthetic codes', () {
      final result = StatementCsvParser.parse(
        'Date,Description,Amount,Balance\n'
        '09/12/2026 10:00,Paid to NAIVAS SUPERMARKET,-1200.00,5000.00\n'
        '09/12/2026 11:00,Received from SALOM JONES,800.00,5800.00\n',
      );

      expect(result.rows, hasLength(2));
      final byCode = {
        for (final row in result.rows) row.tx!.code: row.tx!,
      };
      expect(byCode.keys.every((code) => code.startsWith('BANK-')), isTrue);
      expect(byCode.keys.toSet(), hasLength(2)); // synthetic codes differ

      final naivas = byCode.values
          .firstWhere((tx) => tx.counterparty == 'NAIVAS SUPERMARKET');
      expect(naivas.type, TxType.sent);
      expect(naivas.amount, 1200);
      expect(naivas.balance, 5000);

      final salom =
          byCode.values.firstWhere((tx) => tx.counterparty == 'SALOM JONES');
      expect(salom.type, TxType.received);
      expect(salom.amount, 800);
    });

    test('parses Debit/Credit columns without a receipt', () {
      final result = StatementCsvParser.parse(
        'Date,Description,Debit,Credit,Balance\n'
        '09/12/2026 10:00,Paid to KPLC,500.00,0.00,4500.00\n'
        '09/12/2026 11:00,Received from INTEREST BANK,0.00,120.00,4620.00\n',
      );

      expect(result.rows, hasLength(2));
      final byCode = {
        for (final row in result.rows) row.tx!.code: row.tx!,
      };
      expect(byCode.values.firstWhere((tx) => tx.counterparty == 'KPLC').type,
          TxType.sent);
      expect(byCode.values.firstWhere((tx) => tx.counterparty == 'KPLC').amount,
          500);
      expect(
          byCode.values
              .firstWhere((tx) => tx.counterparty == 'INTEREST BANK')
              .type,
          TxType.received);
      expect(
          byCode.values
              .firstWhere((tx) => tx.counterparty == 'INTEREST BANK')
              .amount,
          120);
    });

    test('preview then commit imports a bank CSV and flags re-imports',
        () async {
      final csv = 'Date,Description,Amount,Balance\n'
          '09/12/2026 10:00,Paid to NAIVAS SUPERMARKET,-1200.00,5000.00\n'
          '09/12/2026 11:00,Received from SALOM JONES,800.00,5800.00\n';

      final first = await const StatementPreviewer().preview(db, csv);
      expect(first.newCount, 2);

      final commit = await const StatementCommitter().commit(db, first);
      expect(commit.added, 2);
      expect(await db.all(), hasLength(2));

      final second = await const StatementPreviewer().preview(db, csv);
      expect(second.newCount, 0);
      expect(second.duplicateCount, 2);
    });

    test('rejects a bank-like file with no amount and no receipt', () {
      expect(
        () => StatementCsvParser.parse(
          'Date,Description,Balance\n'
          '09/12/2026 10:00,Paid to NAIVAS,5000.00\n',
        ),
        throwsA(isA<StatementFormatException>().having(
          (e) => e.message,
          'message',
          contains('Receipt No.'),
        )),
      );
    });

    test('reports PDF statements as unsupported', () {
      expect(
        () => StatementCsvParser.parse(
          '%PDF-1.4\n1 0 obj\n/endobj\ntrailer\n<< /Size 1 >>\n',
        ),
        throwsA(isA<StatementFormatException>().having(
          (e) => e.message,
          'message',
          contains('PDF'),
        )),
      );
    });

    test('the PDF message points the user at exporting/saving as CSV', () {
      expect(
        () => StatementCsvParser.parse('%PDF-1.7\ntrailer\n'),
        throwsA(isA<StatementFormatException>().having(
          (e) => e.message,
          'message',
          allOf(contains('PDF'), contains('CSV')),
        )),
      );
    });
  });

  group('PDF statements', () {
    test('looksLikePdfFile detects the extension and the %PDF header', () {
      expect(looksLikePdfFile(fileName: 'statement.pdf'), isTrue);
      expect(looksLikePdfFile(fileName: 'statement.CSV'), isFalse);

      final pdf =
          File('test/fixtures/statement_redacted.pdf').readAsBytesSync();
      expect(looksLikePdfFile(bytes: pdf), isTrue);

      // Some producers prepend whitespace before the header.
      final prefixed = <int>[
        ...List.filled(20, 0x0A),
        ...pdf,
      ];
      expect(looksLikePdfFile(bytes: Uint8List.fromList(prefixed)), isTrue);

      final csv = File('test/fixtures/statement_sample.csv').readAsBytesSync();
      expect(looksLikePdfFile(bytes: csv), isFalse);
      expect(looksLikePdfFile(), isFalse);

      // An explicit CSV name wins over a "%PDF" string inside a cell.
      expect(looksLikePdfFile(fileName: 'statement.csv', bytes: pdf), isFalse);
      // A PDF under another name is still detected from its header.
      expect(looksLikePdfFile(fileName: 'statement.txt', bytes: pdf), isTrue);
    });

    test('previewing a PDF throws and writes nothing', () async {
      final pdf =
          File('test/fixtures/statement_redacted.pdf').readAsBytesSync();

      await expectLater(
        const StatementPreviewer().preview(db, String.fromCharCodes(pdf)),
        throwsA(isA<StatementFormatException>()),
      );
      expect(await db.all(), isEmpty);
      expect(await db.unparsedBodies(), isEmpty);
    });

    testWidgets('the screen shows the PDF-only message and commits nothing',
        (tester) async {
      final pdf =
          File('test/fixtures/statement_redacted.pdf').readAsBytesSync();
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('home')),
      ));
      navigatorKey.currentState!.push(MaterialPageRoute(
        builder: (_) => StatementPreviewScreen(
          db: db,
          // The caller passes both the decoded text and the raw bytes, as
          // export_backup.dart does now.
          csv: String.fromCharCodes(pdf),
          bytes: pdf,
          sourceName: 'statement_redacted.pdf',
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text(pdfStatementUnsupportedTitle), findsNWidgets(2));
      expect(find.textContaining('export it as CSV'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect((await db.all()), isEmpty);
      expect(await db.unparsedBodies(), isEmpty);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('a PDF passed only as text is rejected too', (tester) async {
      // Some callers only hand the screen decoded text (no bytes); the
      // %PDF header must still be detected before the CSV parser runs.
      final pdf =
          File('test/fixtures/statement_redacted.pdf').readAsBytesSync();

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatementPreviewScreen(
            db: db,
            csv: String.fromCharCodes(pdf),
            sourceName: 'statement.pdf',
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text(pdfStatementUnsupportedTitle), findsNWidgets(2));
      expect(find.textContaining('export it as CSV'), findsOneWidget);
      expect((await db.all()), isEmpty);
      expect(await db.unparsedBodies(), isEmpty);
    });
  });
}

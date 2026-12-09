import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/import/statement_import.dart';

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
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/import/statement_preview.dart';
import 'package:mpesa_planner/features/import/statement_preview_screen.dart';

const _header =
    'Receipt No.,Completion Time,Details,Status,Paid In,Withdrawn,Balance\n';

String _csv(List<String> rows) => '$_header${rows.join('\n')}\n';

Future<void> seed(
  AppDb db,
  String code,
  TxType type,
  double amount,
  DateTime at, {
  String? counterparty,
  String category = 'Groceries',
}) {
  return db.addTransaction(
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      counterparty: counterparty,
      timestamp: at,
      raw: 'raw $code',
    ),
    category,
    at,
  );
}

Future<void> _pump(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> pumpUntil(
  WidgetTester tester,
  Finder finder, {
  Duration step = const Duration(milliseconds: 100),
}) async {
  for (var i = 0; i < 80; i++) {
    await tester.pump(step);
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $finder');
}

void main() {
  late AppDb db;

  setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  group('StatementPreviewer / StatementCommitter', () {
    test('preview classifies new, duplicate, invalid and not-completed rows',
        () async {
      await seed(db, 'RC2', TxType.sent, 200, DateTime(2026, 12, 20, 9, 0),
          counterparty: 'KPLC');

      final preview = await const StatementPreviewer().preview(
        db,
        _csv([
          'RC1,20/12/2026 10:00,Paid to NAIVAS,Completed,0.00,100.00,900.00',
          'RC2,20/12/2026 10:05,Paid to KPLC,Completed,0.00,200.00,700.00',
          'RC3,20/12/2026 10:10,Paid to BAD AMOUNT,Completed,0.00,0.00,500.00',
          'RC4,20/12/2026 10:15,Paid to LATE,Failed,0.00,300.00,400.00',
        ]),
      );

      expect(preview.scanned, 4);
      expect(preview.newCount, 1);
      expect(preview.duplicateCount, 1);
      expect(preview.errorCount, 1);
      expect(preview.skippedNotCompleted, 1);
      expect(preview.headline, '1 new transaction to import.');
      expect(preview.toImport.single.code, 'RC1');
      expect(preview.duplicates.single.tx!.code, 'RC2');
      expect(preview.errors.single.line, 4); // header is line 1
      expect(preview.errors.single.message, contains('amount'));
      expect(preview.unparsedBodies, hasLength(1));
      expect(preview.unparsedBodies.single, contains('BAD AMOUNT'));

      final result = await const StatementCommitter().commit(db, preview);
      expect(result.scanned, 4);
      expect(result.added, 1);
      expect(result.duplicates, 1);
      expect(result.unparsed, 1);
      expect(result.insertedCodes, ['RC1']);
      expect(result.insertedUnparsedBodies, preview.unparsedBodies);
      expect((await db.all()).map((t) => t.code).toSet(), {'RC1', 'RC2'});
      expect(await db.unparsedBodies(), hasLength(1));

      final removed = await db.undoImport(result.insertedCodes,
          unparsedBodies: result.insertedUnparsedBodies);
      expect(removed, 2); // transaction + unparsed line
      expect((await db.all()).map((t) => t.code).toSet(), {'RC2'});
      expect(await db.unparsedBodies(), isEmpty);
    });

    test('a stale preview does not duplicate rows that appeared meanwhile',
        () async {
      final preview = await const StatementPreviewer().preview(
        db,
        _csv([
          'RC1,20/12/2026 10:00,Paid to NAIVAS,Completed,0.00,100.00,900.00',
        ]),
      );
      expect(preview.newCount, 1);

      // Someone else imports RC1 between preview and commit.
      await seed(db, 'RC1', TxType.sent, 100, DateTime(2026, 12, 20, 10, 0),
          counterparty: 'NAIVAS');

      final result = await const StatementCommitter().commit(db, preview);
      expect(result.added, 0);
      expect(result.duplicates, 1);
      expect(result.insertedCodes, isEmpty);
      expect((await db.all()), hasLength(1));
    });

    test('committing an all-duplicate preview writes nothing', () async {
      await seed(db, 'RC1', TxType.sent, 100, DateTime(2026, 12, 20, 10, 0),
          counterparty: 'NAIVAS');
      final preview = await const StatementPreviewer().preview(
        db,
        _csv([
          'RC1,20/12/2026 10:00,Paid to NAIVAS,Completed,0.00,100.00,900.00',
        ]),
      );
      expect(preview.newCount, 0);
      expect(preview.headline, 'Nothing new to import — 1 duplicate(s).');

      final result = await const StatementCommitter().commit(db, preview);
      expect(result.added, 0);
      expect(result.duplicates, 1);
      expect((await db.all()), hasLength(1));
    });

    test('undo only removes the receipts and unparsed lines it inserted',
        () async {
      await seed(db, 'KEEP', TxType.sent, 50, DateTime(2026, 12, 1, 9),
          counterparty: 'SALOM');
      final preview = await const StatementPreviewer().preview(
        db,
        _csv([
          'RC1,20/12/2026 10:00,Paid to NAIVAS,Completed,0.00,100.00,900.00',
          'RC2,20/12/2026 10:01,Paid to BAD,Completed,0.00,0.00,800.00',
        ]),
      );
      final result = await const StatementCommitter().commit(db, preview);
      expect(result.added, 1);
      expect(result.unparsed, 1);

      final removed = await db.undoImport(
        result.insertedCodes,
        unparsedBodies: result.insertedUnparsedBodies,
      );
      expect(removed, 2);
      expect((await db.all()).map((t) => t.code).toSet(), {'KEEP'});
      expect(await db.unparsedBodies(), isEmpty);
    });

    test('large statements take the isolate parse path and import fully',
        () async {
      final buffer = StringBuffer(_header);
      const rows = 1800;
      for (var i = 0; i < rows; i++) {
        buffer.writeln(
          'RC${i.toString().padLeft(6, '0')},'
          '20/12/2026 10:00,Paid to MERCHANT${i.toString().padLeft(6, '0')},'
          'Completed,0.00,100.00,${900000 - i}.00',
        );
      }
      final csv = buffer.toString();
      expect(csv.length, greaterThan(128 * 1024)); // forces Isolate.run

      final preview = await const StatementPreviewer().preview(db, csv);
      expect(preview.newCount, rows);
      expect(preview.errorCount, 0);

      final result = await const StatementCommitter().commit(db, preview);
      expect(result.added, rows);
      expect((await db.all()), hasLength(rows));
    });
  });

  group('StatementPreviewScreen', () {
    testWidgets('shows counts, imports and offers undo', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatementPreviewScreen(
            db: db,
            sourceName: 'statement.csv',
            csv: _csv([
              'RC1,20/12/2026 10:00,Paid to NAIVAS,Completed,0.00,100.00,900.00',
              'RC2,20/12/2026 10:05,Paid to KPLC,Completed,0.00,200.00,700.00',
            ]),
          ),
        ),
      ));
      await _pump(tester);

      expect(find.text('Preview · statement.csv'), findsOneWidget);
      expect(find.text('2 new transactions to import.'), findsOneWidget);
      expect(find.text('2 rows found'), findsOneWidget);
      expect(find.text('Import 2 new transactions'), findsOneWidget);

      await tester.tap(find.text('Import 2 new transactions'));
      await pumpUntil(tester, find.text('Import complete'));

      expect((await db.all()), hasLength(2));
      await tester.tap(find.text('Undo import'));
      await pumpUntil(tester, find.text('Import undone'));

      expect((await db.all()), isEmpty);
    });

    testWidgets('an all-duplicate statement offers no import action',
        (tester) async {
      await seed(db, 'RC1', TxType.sent, 100, DateTime(2026, 12, 20, 10, 0),
          counterparty: 'NAIVAS');

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatementPreviewScreen(
            db: db,
            csv: _csv([
              'RC1,20/12/2026 10:00,Paid to NAIVAS,Completed,0.00,100.00,900.00',
            ]),
          ),
        ),
      ));
      await _pump(tester);

      expect(
          find.text('Nothing new to import — 1 duplicate(s).'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      expect((await db.all()), hasLength(1));
    });

    testWidgets('a PDF shows a clear unsupported message and imports nothing',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatementPreviewScreen(
            db: db,
            csv: '',
            bytes: Uint8List.fromList(utf8.encode('%PDF-1.4\n%fake pdf\n')),
            sourceName: 'statement.pdf',
          ),
        ),
      ));
      await _pump(tester);

      expect(
          find.text("PDF statements aren't supported yet"), findsNWidgets(2));
      expect(find.textContaining('Nothing has been imported'), findsOneWidget);
      expect((await db.all()), isEmpty);
    });

    testWidgets('a malformed CSV shows an error and imports nothing',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatementPreviewScreen(
            db: db,
            csv: 'This is a PDF, not a CSV.\n',
          ),
        ),
      ));
      await _pump(tester);

      expect(find.text('Nothing was imported'), findsOneWidget);
      expect(find.textContaining('Receipt No.'), findsOneWidget);
      expect((await db.all()), isEmpty);
    });
  });
}

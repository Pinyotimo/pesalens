import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/transactions/tag_store.dart';
import 'package:mpesa_planner/features/transactions/transaction_details_screen.dart';
import 'package:mpesa_planner/features/transactions/transactions_screen.dart';
import 'package:mpesa_planner/features/transactions/tx_tile.dart';

MpesaTransaction tx(String code, String who, {DateTime? at}) =>
    MpesaTransaction(
      code: code,
      type: TxType.till,
      amount: 100,
      counterparty: who,
      timestamp: at ?? DateTime(2026, 12, 10, 12),
      raw: 'raw $code',
    );

Future<AppDb> newDb() async => AppDb(executor: NativeDatabase.memory());

Future<void> add(AppDb db, String code, String who,
        {String category = 'Groceries'}) =>
    db.addTransaction(tx(code, who), category, DateTime(2026, 12, 10));

/// Tall surface so every row is on screen and tappable.
void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> openDetails(WidgetTester tester, AppDb db, String code) async {
  tallScreen(tester);
  await tester.pumpWidget(MaterialApp(
    home: TransactionDetailsScreen(
      db: db,
      transaction: (await db.transactionByCode(code))!,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> closeApp(WidgetTester tester, AppDb db) async {
  await tester.pumpWidget(const SizedBox());
  await db.close();
}

Future<Set<String>> names(AppDb db, String code) async =>
    {for (final t in await db.tagsForTransaction(code)) t.name};

void main() {
  group('tag storage and filtering', () {
    test('attach, filter counts and detach', () async {
      final db = await newDb();
      addTearDown(db.close);
      await add(db, 'A', 'NAIVAS');
      await add(db, 'B', 'KPLC');
      await add(db, 'C', 'SAFARICOM');

      final side = await db.addTag('SideHustle', 0xFF2F6FED);
      expect(await db.tagsForTransaction('A'), isEmpty);

      await db.addTagToTransaction('A', side);
      await db.addTagToTransaction('B', side);

      expect((await db.tagsForTransaction('A')).single.name, 'SideHustle');
      expect((await db.tagsForTransaction('B')).single.name, 'SideHustle');
      expect(await db.tagsForTransaction('C'), isEmpty);

      expect(
        (await db.transactionsWithTag(side)).map((r) => r.code).toSet(),
        {'A', 'B'},
      );
      final counts = {
        for (final t in await db.tagsWithCounts()) t.name: t.count,
      };
      expect(counts['SideHustle'], 2);

      // Attaching twice is idempotent (join-table primary key).
      await db.addTagToTransaction('A', side);
      expect(await db.transactionsWithTag(side), hasLength(2));

      await db.removeTagFromTransaction('A', side);
      expect(
        (await db.transactionsWithTag(side)).map((r) => r.code).toSet(),
        {'B'},
      );
      expect((await db.tagsWithCounts()).first.count, 1);
    });

    test('bulk apply and detach across selected transactions', () async {
      final db = await newDb();
      addTearDown(db.close);
      await add(db, 'A', 'NAIVAS');
      await add(db, 'B', 'KPLC');
      await add(db, 'C', 'SAFARICOM');

      final side = await db.addTag('SideHustle', 0xFF2F6FED);

      expect(await db.applyTagToTransactions(['A', 'B', 'C'], side), 3);
      expect(await db.transactionsWithTag(side), hasLength(3));
      expect(await db.applyTagToTransactions(['A', 'A'], side), 1);
      expect(await db.transactionsWithTag(side), hasLength(3));

      expect(await db.removeTagFromTransactions(['A', 'C'], side), 2);
      expect(
        (await db.transactionsWithTag(side)).map((r) => r.code).toSet(),
        {'B'},
      );
      // Detaching something that is not there is a no-op.
      expect(await db.removeTagFromTransactions(['B'], side + 999), 0);
      expect(await db.transactionsWithTag(side), hasLength(1));
    });
  });

  group('details screen tags', () {
    testWidgets('shows current tags and toggles them from the picker',
        (tester) async {
      final db = await newDb();
      await add(db, 'D1', 'NAIVAS');
      final side = await db.addTag('SideHustle', 0xFF2F6FED);
      final chama = await db.addTag('Chama', 0xFFE4572E);
      await db.addTagToTransaction('D1', side);

      await openDetails(tester, db, 'D1');
      expect(find.text('#SideHustle'), findsOneWidget);
      expect(find.text('#Chama'), findsNothing);
      expect(find.text('1 tag'), findsOneWidget);

      // Open the picker and attach the second tag.
      await tester.tap(find.text('Tags'));
      await tester.pumpAndSettle();
      expect(find.text('#Chama'), findsOneWidget); // picker row
      await tester.tap(find.byKey(ValueKey('tag-$chama')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(await names(db, 'D1'), {'SideHustle', 'Chama'});
      expect(find.text('#Chama'), findsOneWidget);
      expect(find.text('2 tags'), findsOneWidget);

      // Open again and detach the first tag.
      await tester.tap(find.text('Tags'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('tag-$side')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(await names(db, 'D1'), {'Chama'});
      expect(find.text('#SideHustle'), findsNothing);
      expect(find.text('#Chama'), findsOneWidget);
      expect(side, isNotNull);
      expect(chama, isNotNull);

      await closeApp(tester, db);
    });

    testWidgets('creates a new tag from the picker and attaches it',
        (tester) async {
      final db = await newDb();
      await add(db, 'D2', 'KPLC');

      await openDetails(tester, db, 'D2');
      expect(find.text('Add tags'), findsOneWidget);

      await tester.tap(find.text('Tags'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Chama');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(await names(db, 'D2'), {'Chama'});
      expect(find.text('#Chama'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('#Chama'), findsOneWidget);
      expect(find.text('1 tag'), findsOneWidget);

      await closeApp(tester, db);
    });
  });

  group('Activity tag filter', () {
    testWidgets('tapping a tag filters the list and clears it again',
        (tester) async {
      final db = await newDb();
      await add(db, 'A', 'NAIVAS');
      await add(db, 'B', 'KPLC');
      await add(db, 'C', 'SAFARICOM');
      final side = await db.addTag('SideHustle', 0xFF2F6FED);
      await db.addTagToTransaction('A', side);
      await db.addTagToTransaction('B', side);

      await tester.pumpWidget(MaterialApp(home: TransactionsScreen(db: db)));
      await tester.pumpAndSettle();

      expect(find.text('NAIVAS'), findsOneWidget);
      expect(find.text('SAFARICOM'), findsOneWidget);

      await tester.tap(find.text('#SideHustle · 2'));
      await tester.pumpAndSettle();

      expect(find.text('NAIVAS'), findsOneWidget);
      expect(find.text('KPLC'), findsOneWidget);
      expect(find.text('SAFARICOM'), findsNothing);

      // The selected chip is clearable: tapping it again drops the filter.
      await tester.tap(find.text('#SideHustle · 2'));
      await tester.pumpAndSettle();

      expect(find.text('SAFARICOM'), findsOneWidget);
      expect(find.text('KPLC'), findsOneWidget);

      await closeApp(tester, db);
    });

    testWidgets('a tag with no transactions shows the empty state and clears',
        (tester) async {
      final db = await newDb();
      await add(db, 'A', 'NAIVAS');
      final empty = await db.addTag('Empty', 0xFF2A9D8F);
      expect(await db.transactionsWithTag(empty), isEmpty);

      await tester.pumpWidget(MaterialApp(home: TransactionsScreen(db: db)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('#Empty · 0'));
      await tester.pumpAndSettle();

      expect(find.text('Nothing with that tag'), findsOneWidget);
      expect(find.text('NAIVAS'), findsNothing);

      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();

      expect(find.text('NAIVAS'), findsOneWidget);
      expect(find.text('Nothing with that tag'), findsNothing);

      await closeApp(tester, db);
    });
  });

  group('tile tag chips', () {
    testWidgets('renders chips in light and dark themes', (tester) async {
      final db = await newDb();
      await add(db, 'T1', 'NAIVAS');
      final side = await db.addTag('SideHustle', 0xFF2F6FED);
      await db.addTagToTransaction('T1', side);
      final row = (await db.transactionByCode('T1'))!;
      final tags = await db.tagsForTransaction('T1');

      for (final brightness in const [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: TxTile(row: row, tags: tags)),
        ));
        await tester.pumpAndSettle();
        expect(find.text('#SideHustle'), findsOneWidget, reason: '$brightness');
      }

      await closeApp(tester, db);
    });
  });

  group('bulk tagging', () {
    testWidgets('selection mode applies a tag to every selected row',
        (tester) async {
      final db = await newDb();
      await add(db, 'A', 'NAIVAS');
      await add(db, 'B', 'KPLC');
      await add(db, 'C', 'SAFARICOM');
      final side = await db.addTag('SideHustle', 0xFF2F6FED);

      await tester.pumpWidget(MaterialApp(home: TransactionsScreen(db: db)));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.checklist_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Checkbox).at(0));
      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsNWidgets(2));

      await tester.tap(find.text('Tag'));
      await tester.pumpAndSettle();
      expect(find.text('#SideHustle'), findsOneWidget); // picker row

      await tester.tap(find.byKey(ValueKey('tag-$side')));
      await tester.pumpAndSettle();

      expect(await names(db, 'A'), contains('SideHustle'));
      expect(await names(db, 'B'), contains('SideHustle'));
      expect(await names(db, 'C'), isEmpty);
      expect(side, isNotNull);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Tags updated'), findsOneWidget);

      await closeApp(tester, db);
    });
  });
}

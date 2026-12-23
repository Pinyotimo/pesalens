import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/budget/budget_screen.dart';
import 'package:mpesa_planner/features/home/home_screen.dart';
import 'package:mpesa_planner/features/reports/report_service.dart';
import 'package:mpesa_planner/features/transactions/transaction_details_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mpesa_planner/features/transactions/transactions_screen.dart';

MpesaTransaction mk(
  String code,
  String who, {
  TxType type = TxType.till,
  double amount = 134,
  double? balance,
  DateTime? at,
}) =>
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      balance: balance,
      counterparty: who,
      timestamp: at ?? DateTime(2026, 12, 10, 12),
      raw: 'raw $code',
    );

const _naivas = 'Naivas Supermarket Komarock.';

Future<AppDb> newDb() async => AppDb(executor: NativeDatabase.memory());

Future<void> add(AppDb db, MpesaTransaction t,
        {String category = 'Groceries'}) =>
    db.addTransaction(t, category, DateTime(2026, 12, 10));

Future<TxRow> row(AppDb db, String code) async =>
    (await db.transactionByCode(code))!;

/// Tall surface so every row is on screen and tappable.
void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> openDetails(WidgetTester tester, AppDb db, String code) async {
  tallScreen(tester);
  await tester.pumpWidget(MaterialApp(
    home: TransactionDetailsScreen(db: db, transaction: await row(db, code)),
  ));
  await tester.pumpAndSettle();
}

Future<void> disposeApp(WidgetTester tester, AppDb db) async {
  await tester.pumpWidget(const SizedBox());
  await db.close();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  group('opening the details screen', () {
    Future<AppDb> seeded() async {
      final db = await newDb();
      await add(
        db,
        mk('UL86R4H79S', _naivas,
            balance: 3189.99, at: DateTime(2026, 12, 8, 18, 16)),
      );
      return db;
    }

    void expectAllFields() {
      expect(find.text('Transaction Details'), findsOneWidget);
      expect(find.text('-KSh 134.00'), findsOneWidget);
      // Bucket pill and the Bucket row both say Expense.
      expect(find.text('Expense'), findsNWidgets(2));
      expect(find.text('SMS Import'), findsOneWidget);
      expect(find.text('M-PESA'), findsOneWidget);

      expect(find.text('Party'), findsOneWidget);
      expect(find.text(_naivas), findsOneWidget);
      expect(find.text('Description'), findsOneWidget);
      expect(find.text('Paid to $_naivas'), findsOneWidget);
      expect(find.text('Date & Time'), findsOneWidget);
      expect(find.text('Tuesday, Dec 8, 2026 at 6:16 pm'), findsOneWidget);
      expect(find.text('Category'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_drop_down_rounded), findsOneWidget);
      expect(find.text('Bucket'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      expect(find.text('Transaction Code'), findsOneWidget);
      expect(find.text('UL86R4H79S'), findsOneWidget);
      expect(find.text('Balance After'), findsOneWidget);
      expect(find.text('KSh 3,189.99'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    }

    testWidgets('tapping a row in Activity shows every field', (tester) async {
      final db = await seeded();
      tallScreen(tester);
      await tester.pumpWidget(MaterialApp(home: TransactionsScreen(db: db)));
      await tester.pumpAndSettle();

      await tester.tap(find.text(_naivas));
      await tester.pumpAndSettle();

      expectAllFields();
      await disposeApp(tester, db);
    });

    testWidgets('tapping a row on Home shows every field', (tester) async {
      final db = await seeded();
      tallScreen(tester);
      await tester.pumpWidget(MaterialApp(
        home: HomeScreen(
          db: db,
          profile: ProfileController(),
          onGoTo: (_) {},
          onOpenSettings: () {},
        ),
      ));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(_naivas));
      await tester.tap(find.text(_naivas));
      await tester.pumpAndSettle();

      expectAllFields();
      await disposeApp(tester, db);
    });

    testWidgets('inflows are green with a plus sign', (tester) async {
      final db = await newDb();
      await add(db, mk('IN00000001', 'JOHN DOE', type: TxType.received),
          category: 'Income');
      await openDetails(tester, db, 'IN00000001');

      expect(find.text('+KSh 134.00'), findsOneWidget);
      expect(find.text('Income'), findsNWidgets(3)); // pill, category, bucket
      await disposeApp(tester, db);
    });

    testWidgets('a missing balance shows a dash, not a crash', (tester) async {
      final db = await newDb();
      await add(db, mk('NB00000001', 'SHOP'));
      await openDetails(tester, db, 'NB00000001');

      expect(find.text('Balance After'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      await disposeApp(tester, db);
    });
  });

  group('copy, description and delete', () {
    testWidgets('copy puts the code on the clipboard and confirms',
        (tester) async {
      final db = await newDb();
      await add(db, mk('UL86R4H79S', _naivas));
      final copied = <String?>[];
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String?);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      await openDetails(tester, db, 'UL86R4H79S');
      await tester.tap(find.byIcon(Icons.copy_rounded));
      await tester.pumpAndSettle();

      expect(copied, ['UL86R4H79S']);
      expect(find.text('Transaction code copied'), findsOneWidget);
      await disposeApp(tester, db);
    });

    testWidgets('description can be edited and cleared', (tester) async {
      final db = await newDb();
      await add(db, mk('DS00000001', _naivas));
      await openDetails(tester, db, 'DS00000001');

      await tester.tap(find.text('Description'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Weekly shopping');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Weekly shopping'), findsOneWidget);
      expect((await row(db, 'DS00000001')).note, 'Weekly shopping');

      await tester.tap(find.text('Description'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect((await row(db, 'DS00000001')).note, isNull);
      expect(find.text('Paid to $_naivas'), findsOneWidget);
      await disposeApp(tester, db);
    });

    testWidgets('delete asks first; cancelling keeps the transaction',
        (tester) async {
      final db = await newDb();
      await add(db, mk('DL00000001', _naivas));
      await openDetails(tester, db, 'DL00000001');

      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Delete transaction?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Transaction Details'), findsOneWidget);
      expect(await db.transactionByCode('DL00000001'), isNotNull);
      await disposeApp(tester, db);
    });

    testWidgets('confirming delete removes the row and closes the screen',
        (tester) async {
      final db = await newDb();
      await add(db, mk('DL00000002', _naivas));
      tallScreen(tester);
      await tester.pumpWidget(MaterialApp(home: TransactionsScreen(db: db)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_naivas));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Transaction Details'), findsNothing);
      expect(find.text(_naivas), findsNothing);
      expect(await db.transactionByCode('DL00000002'), isNull);
      await disposeApp(tester, db);
    });
  });

  group('Update Category dialog', () {
    Future<void> pickTransport(WidgetTester tester) async {
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transport'));
      await tester.pumpAndSettle();
    }

    Future<AppDb> threeNaivasAndOneOther() async {
      final db = await newDb();
      // Same payee, written three different ways.
      await add(db, mk('A000000001', 'NAIVAS Supermarket'));
      await add(db, mk('B000000001', 'Naivas Supermarket.'));
      await add(db, mk('C000000001', 'naivas  supermarket'));
      await add(db, mk('D000000001', 'KPLC PREPAID'), category: 'Utilities');
      return db;
    }

    testWidgets('no similar transactions: updates straight away',
        (tester) async {
      final db = await newDb();
      await add(db, mk('A000000001', 'ONLY ONE'));
      // Previously decided by the user: must still be changeable.
      await db.setCategory('A000000001', 'Shopping', learn: false);
      expect((await row(db, 'A000000001')).categoryLocked, isTrue);

      await openDetails(tester, db, 'A000000001');
      await pickTransport(tester);

      expect(find.text('Update Category'), findsNothing);
      final a = await row(db, 'A000000001');
      expect(a.category, 'Transport');
      expect(a.categoryLocked, isTrue);
      expect(find.text('Transport'), findsOneWidget); // Category row
      await disposeApp(tester, db);
    });

    testWidgets('asks with the right wording for several matches',
        (tester) async {
      final db = await threeNaivasAndOneOther();
      await openDetails(tester, db, 'A000000001');
      await pickTransport(tester);

      expect(find.text('Update Category'), findsOneWidget);
      expect(
          find.text('Found 2 similar transactions. '
              'Would you like to apply this category to all of them?'),
          findsOneWidget);
      expect(find.text('No, just this one'), findsOneWidget);
      expect(find.text('Yes, update all'), findsOneWidget);
      await disposeApp(tester, db);
    });

    testWidgets('uses the singular for exactly one match', (tester) async {
      final db = await newDb();
      await add(db, mk('A000000001', _naivas));
      await add(db, mk('B000000001', _naivas));
      await openDetails(tester, db, 'A000000001');
      await pickTransport(tester);

      expect(
          find.text('Found 1 similar transaction. '
              'Would you like to apply this category to all of them?'),
          findsOneWidget);
      await disposeApp(tester, db);
    });

    testWidgets('"No, just this one" changes only this transaction and no rule',
        (tester) async {
      final db = await threeNaivasAndOneOther();
      await openDetails(tester, db, 'A000000001');
      await pickTransport(tester);

      await tester.tap(find.text('No, just this one'));
      await tester.pumpAndSettle();

      final a = await row(db, 'A000000001');
      expect(a.category, 'Transport');
      expect(a.categoryLocked, isTrue);
      expect((await row(db, 'B000000001')).category, 'Groceries');
      expect((await row(db, 'C000000001')).category, 'Groceries');
      expect((await row(db, 'D000000001')).category, 'Utilities');
      expect(await db.learnedRules(), isEmpty);
      await disposeApp(tester, db);
    });

    testWidgets('"No, just this one" leaves an existing payee rule untouched',
        (tester) async {
      final db = await threeNaivasAndOneOther();
      await db.updateRule('naivas supermarket', 'Groceries');
      await openDetails(tester, db, 'A000000001');
      await pickTransport(tester);
      await tester.tap(find.text('No, just this one'));
      await tester.pumpAndSettle();

      expect((await db.learnedRules())['naivas supermarket'], 'Groceries');
      await disposeApp(tester, db);
    });

    testWidgets('"Yes, update all" changes every match and saves the rule',
        (tester) async {
      final db = await threeNaivasAndOneOther();
      // One match was locked by the user earlier; the user now chose "all".
      await db.setCategory('C000000001', 'Shopping', learn: false);

      await openDetails(tester, db, 'A000000001');
      await pickTransport(tester);
      await tester.tap(find.text('Yes, update all'));
      await tester.pumpAndSettle();

      for (final code in ['A000000001', 'B000000001', 'C000000001']) {
        final r = await row(db, code);
        expect(r.category, 'Transport', reason: code);
        expect(r.categoryLocked, isTrue, reason: code);
      }
      expect((await row(db, 'D000000001')).category, 'Utilities');
      // Future imports from this payee pick the new category up.
      expect((await db.learnedRules())['naivas supermarket'], 'Transport');
      await disposeApp(tester, db);
    });

    testWidgets('dismissing the dialog changes nothing', (tester) async {
      final db = await threeNaivasAndOneOther();
      await openDetails(tester, db, 'A000000001');
      await pickTransport(tester);

      await tester.tapAt(const Offset(5, 5)); // tap the scrim
      await tester.pumpAndSettle();

      expect(find.text('Update Category'), findsNothing);
      expect((await row(db, 'A000000001')).category, 'Groceries');
      expect(await db.learnedRules(), isEmpty);
      await disposeApp(tester, db);
    });
  });

  group('Bucket', () {
    Future<void> chooseBucket(WidgetTester tester, String label) async {
      await tester.tap(find.text('Bucket'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('selector lists all four buckets and reclassifies',
        (tester) async {
      final db = await newDb();
      await add(db, mk('BK00000001', 'EQUITY BANK'));
      await openDetails(tester, db, 'BK00000001');

      await tester.tap(find.text('Bucket'));
      await tester.pumpAndSettle();
      for (final b in ['Expense', 'Income', 'Transfer', 'Fuliza/Drain']) {
        expect(find.text(b), findsWidgets, reason: b);
      }
      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();

      expect((await row(db, 'BK00000001')).bucket, 'Transfer');
      // Pill + row both reflect the change.
      expect(find.text('Transfer'), findsNWidgets(2));
      expect(find.text('Expense'), findsNothing);
      await disposeApp(tester, db);
    });

    testWidgets('Fuliza/Drain is stored as Drain', (tester) async {
      final db = await newDb();
      await add(db, mk('BK00000002', 'SOMEONE'));
      await openDetails(tester, db, 'BK00000002');
      await chooseBucket(tester, 'Fuliza/Drain');

      expect((await row(db, 'BK00000002')).bucket, 'Drain');
      await disposeApp(tester, db);
    });

    testWidgets('moving to Transfer drops it from Reports; Income adds to it',
        (tester) async {
      final db = await newDb();
      final day = DateTime(2026, 12, 10, 12);
      await add(db, mk('SP00000001', 'SHOP', amount: 500, at: day));
      await add(db, mk('SP00000002', 'BANK MOVE', amount: 200, at: day));

      Future<ReportSummary> month() async =>
          (await ReportService(db).load(ReportPeriod.monthly, day)).current;

      var s = await month();
      expect(s.expenses, 700);
      expect(s.income, 0);

      await openDetails(tester, db, 'SP00000002');
      await chooseBucket(tester, 'Transfer');
      s = await month();
      expect(s.expenses, 500);
      expect(s.income, 0);
      expect(s.byCategory.values.fold<double>(0, (a, b) => a + b), 500);

      await chooseBucket(tester, 'Income');
      s = await month();
      expect(s.expenses, 500);
      expect(s.income, 200);

      await chooseBucket(tester, 'Expense');
      s = await month();
      expect(s.expenses, 700);
      expect(s.income, 0);
      await disposeApp(tester, db);
    });

    testWidgets('moving to Transfer lowers what the Budget screen shows',
        (tester) async {
      final db = await newDb();
      final now = DateTime.now();
      await add(db, mk('BG00000001', 'NAIVAS', amount: 134, at: now),
          category: 'Groceries');
      await db.setBudget('Groceries', 1000);

      Future<void> showBudget() async {
        tallScreen(tester);
        await tester.pumpWidget(
            MaterialApp(home: BudgetScreen(key: UniqueKey(), db: db)));
        await tester.pumpAndSettle();
      }

      await showBudget();
      expect(find.text('KSh 134 of KSh 1,000'), findsWidgets);

      await db.setBucket('BG00000001', 'Transfer');
      await showBudget();
      expect(find.text('KSh 0 of KSh 1,000'), findsWidgets);
      expect(find.text('KSh 134 of KSh 1,000'), findsNothing);

      await db.setBucket('BG00000001', 'Expense');
      await showBudget();
      expect(find.text('KSh 134 of KSh 1,000'), findsWidgets);
      await disposeApp(tester, db);
    });
  });
}

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mpesa_planner/core/format.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/home/home_screen.dart';

Widget _harness(AppDb db, ProfileController profile) => MaterialApp(
      // Reduced motion: deterministic values and no infinite animation waits.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: HomeScreen(
        db: db,
        profile: profile,
        onGoTo: (_) {},
        onOpenSettings: () {},
      ),
    );

Future<void> _tx(
  AppDb db,
  String code,
  TxType type,
  double amount, {
  required DateTime at,
  String? counterparty,
  String category = 'Groceries',
  double? balance,
}) {
  return db.addTransaction(
    MpesaTransaction(
      code: code,
      type: type,
      amount: amount,
      counterparty: counterparty,
      timestamp: at,
      balance: balance,
      raw: 'test $code',
    ),
    category,
    at,
  );
}

Future<void> _pumpHome(
  WidgetTester tester,
  AppDb db,
  ProfileController profile,
) async {
  await tester.pumpWidget(_harness(db, profile));
  await tester.pump();
  // Advance the clock in steps: the hero sparkline animates for 900 ms and
  // pumpAndSettle would wait on it (and on any lingering ticker).
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  late AppDb db;
  late ProfileController profile;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDb.forTesting(NativeDatabase.memory());
    profile = ProfileController();
  });
  tearDown(() => db.close());

  testWidgets(
      'hero shows balance, spend vs budget, top category and a local insight',
      (tester) async {
    final now = DateTime.now();
    // Relative to now (not midnight) so the order holds at any time of day.
    final t1 = now.subtract(const Duration(minutes: 30));
    final t2 = now.subtract(const Duration(minutes: 20));
    final t3 = now.subtract(const Duration(minutes: 5));

    await _tx(db, 'C1', TxType.sent, 1200,
        at: t1,
        counterparty: 'NAIVAS SUPERMARKET',
        category: 'Groceries',
        balance: 4190.50);
    await _tx(db, 'C2', TxType.sent, 300,
        at: t2,
        counterparty: 'MATUSHKI',
        category: 'Transport',
        balance: 3890.50);
    await _tx(db, 'I1', TxType.received, 500,
        at: t3, counterparty: 'SALOM', category: 'Income', balance: 4390.50);
    await db.setBudget('Groceries', 2000);

    await _pumpHome(tester, db, profile);

    expect(find.text('M-Pesa balance'), findsOneWidget);
    expect(find.textContaining(ksh(4390.50)), findsWidgets);
    expect(find.text('This month at a glance'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.textContaining('KSh 1,500'), findsWidgets);
    expect(find.textContaining('KSh 1,200 of KSh 2,000'), findsOneWidget);
    expect(find.textContaining('KSh 800 left of KSh 2,000'), findsOneWidget);
    expect(find.textContaining('Top category'), findsOneWidget);
    expect(find.textContaining('Groceries · KSh 1,200'), findsOneWidget);
    // Top category is 80% of spending, so the deterministic insight fires.
    expect(find.text('Biggest category: Groceries'), findsOneWidget);
    expect(find.textContaining('80% of this month'), findsOneWidget);
    // The insight is labelled local: no AI/network path is involved.
    expect(find.text('Local'), findsOneWidget);
  });

  testWidgets('delta chip compares the balance with the start of the month',
      (tester) async {
    final now = DateTime.now();
    await _tx(db, 'P1', TxType.sent, 100,
        at: DateTime(now.year, now.month).subtract(const Duration(days: 2)),
        counterparty: 'A',
        balance: 1000);
    await _tx(db, 'C1', TxType.received, 100,
        at: now.subtract(const Duration(minutes: 1)),
        counterparty: 'B',
        category: 'Income',
        balance: 1100);

    await _pumpHome(tester, db, profile);

    expect(find.text('▲ 10.0% this month'), findsOneWidget);
  });

  testWidgets('hero reports an over-budget month from the local insight',
      (tester) async {
    final now = DateTime.now();
    final t1 = now.subtract(const Duration(minutes: 30));

    await _tx(db, 'C1', TxType.sent, 1200,
        at: t1,
        counterparty: 'NAIVAS SUPERMARKET',
        category: 'Groceries',
        balance: 3000);
    await db.setBudget('Groceries', 1000);

    await _pumpHome(tester, db, profile);

    expect(find.text("You're over budget"), findsOneWidget);
    expect(find.textContaining('KSh 200 over KSh 1,000'), findsOneWidget);
    expect(find.textContaining('KSh 1,200 of KSh 1,000'), findsOneWidget);
  });

  testWidgets('hero falls back gracefully with income but no spending',
      (tester) async {
    final now = DateTime.now();

    await _tx(db, 'I1', TxType.received, 500,
        at: now.subtract(const Duration(minutes: 30)),
        counterparty: 'SALOM',
        category: 'Income',
        balance: 500);

    await _pumpHome(tester, db, profile);

    expect(find.text('A clean slate'), findsOneWidget);
    expect(
        find.textContaining('No expenses recorded this month'), findsOneWidget);
    expect(find.textContaining('No budget set'), findsOneWidget);
    expect(find.textContaining('Top category'), findsOneWidget);
    expect(find.textContaining('KSh 500'), findsWidgets);
  });

  testWidgets('hero shows the setup prompt when there is no balance yet',
      (tester) async {
    await _pumpHome(tester, db, profile);

    expect(find.text('Let’s get you set up'), findsOneWidget);
    expect(find.text('Import M-Pesa messages'), findsOneWidget);
    expect(find.text('This month at a glance'), findsNothing);
  });
}

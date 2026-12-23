import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/home/home_screen.dart';

Widget _harness(AppDb db, ProfileController profile) => MaterialApp(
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
    WidgetTester tester, AppDb db, ProfileController profile) async {
  await tester.pumpWidget(_harness(db, profile));
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.byType(HomeScreen).evaluate().isNotEmpty) break;
  }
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

  testWidgets('Home recent tiles show tags for tagged rows in one lookup',
      (tester) async {
    final now = DateTime.now();

    await _tx(db, 'C1', TxType.sent, 100,
        at: now.subtract(const Duration(minutes: 20)),
        counterparty: 'NAIVAS',
        balance: 1000);
    await _tx(db, 'C2', TxType.sent, 200,
        at: now.subtract(const Duration(minutes: 10)),
        counterparty: 'KPLC',
        balance: 800);
    await _tx(db, 'C3', TxType.sent, 300,
        at: now.subtract(const Duration(minutes: 5)),
        counterparty: 'SAFARICOM',
        balance: 500);

    final side = await db.addTag('SideHustle', 0xFF2F6FED);
    await db.addTagToTransaction('C1', side);
    final work = await db.addTag('Work', 0xFFE4572E);
    await db.addTagToTransaction('C2', work);

    await _pumpHome(tester, db, profile);
    final scrollables = find.byType(Scrollable);
    expect(scrollables, findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.drag(scrollables, const Offset(0, -1200));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('#SideHustle').evaluate().isNotEmpty) break;
    }
    expect(find.text('#SideHustle'), findsOneWidget);
    expect(find.text('#Work'), findsOneWidget);
    expect(find.textContaining('NAIVAS'), findsOneWidget);
    expect(find.textContaining('KPLC'), findsOneWidget);
    expect(find.textContaining('SAFARICOM'), findsOneWidget);
  });
}

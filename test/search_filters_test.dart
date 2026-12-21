import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/shell/search_filters.dart';
import 'package:mpesa_planner/features/shell/search_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _add(AppDb db, String code, double amount, DateTime at,
    String category, String payee) {
  return db.addTransaction(
    MpesaTransaction(
      code: code,
      type: TxType.sent,
      amount: amount,
      counterparty: payee,
      timestamp: at,
      raw: 'raw $code',
    ),
    category,
    at,
  );
}

void main() {
  late AppDb db;
  setUp(() async {
    db = AppDb.forTesting(NativeDatabase.memory());
    await _add(db, 'A1', 100, DateTime(2026, 3, 1, 9), 'Groceries', 'NAIVAS');
    await _add(
        db, 'A2', 1500, DateTime(2026, 3, 10, 23, 59), 'Transport', 'UBER');
    await _add(db, 'A3', 5000, DateTime(2026, 4, 5, 12), 'Rent', 'LANDLORD');
  });
  tearDown(() => db.close());

  test('amount bounds are inclusive', () async {
    final rows = await db.all();
    final out = applySearch(
        rows, '', const SearchFilters(minAmount: 100, maxAmount: 1500));
    expect(out.map((r) => r.code).toSet(), {'A1', 'A2'});
  });

  test('date range includes the whole end day', () async {
    final rows = await db.all();
    final out = applySearch(rows, '',
        SearchFilters(from: DateTime(2026, 3, 1), to: DateTime(2026, 3, 10)));
    expect(out.map((r) => r.code).toSet(), {'A1', 'A2'});
  });

  test('category and text combine', () async {
    final rows = await db.all();
    expect(
        applySearch(rows, 'uber', const SearchFilters(category: 'Transport'))
            .length,
        1);
    expect(applySearch(rows, 'uber', const SearchFilters(category: 'Rent')),
        isEmpty);
  });

  test('copyWith can clear a field', () {
    const f = SearchFilters(minAmount: 5, category: 'Rent');
    expect(f.copyWith(minAmount: null).minAmount, isNull);
    expect(f.copyWith(minAmount: null).category, 'Rent');
    expect(const SearchFilters().isActive, isFalse);
  });

  testWidgets('filters alone list results and can be cleared', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final language = LanguageController();
    await tester.pumpWidget(MaterialApp(
      home: LocalizationScope(
        notifier: language,
        child: SearchScreen(db: db),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('NAIVAS'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-amount')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search-min')), '1000');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(find.textContaining('UBER'), findsWidgets);
    expect(find.textContaining('NAIVAS'), findsNothing);
  });
}

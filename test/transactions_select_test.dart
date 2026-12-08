import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/transactions/transactions_screen.dart';

MpesaTransaction tx(String code, String who) {
  return MpesaTransaction(
    code: code,
    type: TxType.till,
    amount: 100,
    counterparty: who,
    timestamp: DateTime(2026, 12, 10, 12),
    raw: 'raw $code',
  );
}

void main() {
  testWidgets(
      'bulk selection re-categorises unlocked rows and keeps locked ones',
      (tester) async {
    final db = AppDb(executor: NativeDatabase.memory());
    await db.addTransaction(
        tx('A', 'NAIVAS'), 'Uncategorized', DateTime(2026, 12, 10));
    await db.addTransaction(
        tx('B', 'KPLC'), 'Uncategorized', DateTime(2026, 12, 10));
    await db.addTransaction(
        tx('C', 'SAFARICOM'), 'Uncategorized', DateTime(2026, 12, 10));
    await db.setCategory('C', 'Utilities', learn: false);

    await tester.pumpWidget(MaterialApp(home: TransactionsScreen(db: db)));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.checklist_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Checkbox).at(0));
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();

    expect(find.text('2 selected'), findsNWidgets(2));

    await tester.tap(find.text('Categorize'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transport').last);
    await tester.pumpAndSettle();

    final rows = {for (final r in await db.all()) r.code: r};
    expect(rows['A']!.category, 'Transport');
    expect(rows['B']!.category, 'Transport');
    expect(rows['C']!.category, 'Utilities');
    expect(rows['C']!.categoryLocked, isTrue);

    await tester.pumpWidget(const SizedBox());
    await db.close();
  });
}

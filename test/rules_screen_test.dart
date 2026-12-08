import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/rules/rules_screen.dart';

void main() {
  testWidgets('rules screen lists a saved rule and opens the editor',
      (tester) async {
    final db = AppDb(executor: NativeDatabase.memory());
    await db.addTransaction(
      MpesaTransaction(
        code: 'ABC1234567',
        type: TxType.till,
        amount: 100,
        counterparty: 'NAIVAS',
        timestamp: DateTime(2026, 12, 10),
        raw: 'raw',
      ),
      'Uncategorized',
      DateTime(2026, 12, 10),
    );
    await db.setCategory('ABC1234567', 'Groceries');

    await tester.pumpWidget(MaterialApp(home: RulesScreen(db: db)));
    await tester.pumpAndSettle();

    expect(find.text('naivas'), findsOneWidget);
    expect(find.textContaining('Groceries'), findsOneWidget);

    await tester.tap(find.text('naivas'));
    await tester.pumpAndSettle();
    expect(find.text('Edit rule'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await db.close();
  });
}

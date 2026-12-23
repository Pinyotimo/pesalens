import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/ai/ai_insights_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // The app always has a LocalizationScope above its screens. Reading it from
  // initState throws, which once left this screen on its spinner for good.
  testWidgets('finishes loading under the app language scope', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(LocalizationScope(
      notifier: LanguageController(),
      child: MaterialApp(home: AiInsightsScreen(db: db)),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Summary for a period'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

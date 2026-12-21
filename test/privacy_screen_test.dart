import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/features/privacy/privacy_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester tester, Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: LocalizationScope(
      notifier: LanguageController(),
      child: const PrivacyScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fresh install: AI off, nothing configured, local NSE default',
      (tester) async {
    await _pump(tester, {});
    expect(find.text('Stays on this phone'), findsOneWidget);
    expect(find.text('Cloud backup is off'), findsOneWidget);
    expect(find.text('Off, nothing is sent'), findsOneWidget);
    expect(find.text('Not set up'), findsOneWidget); // categorisation
    expect(find.textContaining('Sends to http://10.0.2.2:3000/api/nse'),
        findsOneWidget);
  });

  testWidgets('shows the saved endpoints and warns about remote http',
      (tester) async {
    await _pump(tester, {
      'ai_proxy_endpoint': 'http://example.com/categorize',
      'ai_insights_opt_in': true,
      'nse_feed_url': 'https://data.example.com/nse.json',
    });
    expect(find.textContaining('remote address on plain http'), findsWidgets);
    expect(find.textContaining('Sends to https://data.example.com/nse.json'),
        findsOneWidget);
    expect(find.textContaining('On ·'), findsOneWidget);
  });
}

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/holding_value.dart';
import 'package:mpesa_planner/core/models/nse_quote.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/assets/assets_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('HoldingValue gainPercent is relative to cost and safe at zero cost',
      () {
    const up = HoldingValue(
        id: 1, symbol: 'A', shares: 10, avgBuyPrice: 10, price: 12);
    const none =
        HoldingValue(id: 2, symbol: 'B', shares: 10, avgBuyPrice: 0, price: 5);
    expect(up.gainPercent, closeTo(20, 1e-9));
    expect(none.gainPercent, 0);
  });

  for (final dark in [false, true]) {
    for (final reduce in [false, true]) {
      testWidgets(
          'assets holdings show arrow + text (dark=$dark, reduce=$reduce)',
          (tester) async {
        final handle = tester.ensureSemantics();
        final db = AppDb.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        tester.view.physicalSize = const Size(400, 2400);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.view.reset);
        addTearDown(
            () => tester.platformDispatcher.textScaleFactorTestValue = 1.0);
        await db.replaceTickers([
          NseQuote(
              symbol: 'SCOM',
              name: 'Safaricom',
              price: 30,
              change: 1,
              changePercent: 1,
              dividendYield: 0,
              updatedAt: DateTime.now()),
          NseQuote(
              symbol: 'EABL',
              name: 'EABL',
              price: 80,
              change: -1,
              changePercent: -1,
              dividendYield: 0,
              updatedAt: DateTime.now()),
        ]);
        await db.saveHolding(null, 'SCOM', 100, 20);
        await db.saveHolding(null, 'EABL', 10, 100);

        await tester.pumpWidget(MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            home: AssetsScreen(db: db),
          ),
        ));
        await tester.pumpAndSettle();

        expect(find.textContaining('+1000 (+50.0%)'), findsOneWidget);
        expect(find.textContaining('\u2212200 (\u221220.0%)'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_upward_rounded), findsWidgets);
        expect(find.byIcon(Icons.arrow_downward_rounded), findsWidgets);
        expect(
            find.byWidgetPredicate((w) =>
                w is Semantics &&
                (w.properties.label ?? '').startsWith('Gain. ')),
            findsOneWidget);
        expect(
            find.byWidgetPredicate((w) =>
                w is Semantics &&
                (w.properties.label ?? '').startsWith('Loss. ')),
            findsOneWidget);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  }
}

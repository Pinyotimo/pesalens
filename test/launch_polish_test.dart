import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/ai/insight_cards.dart';
import 'package:mpesa_planner/features/ai/insight_models.dart';
import 'package:mpesa_planner/features/more/nse_market_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a saved Swahili choice is ignored while Swahili is hidden', () async {
    SharedPreferences.setMockInitialValues({'app_language': 'sw'});
    final language = LanguageController();
    await language.load();
    expect(language.language, LanguageController.english);
  });

  test('the wallet balance ignores balances reported by banks', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    Future<void> add(String code, double balance, int day, String source) =>
        db.addTransaction(
          MpesaTransaction(
            code: code,
            type: TxType.received,
            amount: 10,
            balance: balance,
            timestamp: DateTime(2026, 12, day),
            raw: code,
          ),
          'Income',
          DateTime(2026, 12, day),
          source: source,
        );
    await add('M', 500, 1, 'mpesa');
    await add('B', 90000, 2, 'equity');
    expect((await db.latestBalance())!.balance, 500);
  });

  testWidgets('hero text is light in dark mode in the original theme',
      (tester) async {
    late Color colour;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Builder(builder: (context) {
        colour = AppColors.onHero(context);
        return const SizedBox();
      }),
    ));
    expect(colour, Colors.white);
  });

  testWidgets('insight cards fit a narrow phone with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 800), textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: InsightCard(
              insight: Insight(
                id: 'x',
                kind: InsightKind.values.first,
                title: 'A fairly long insight title about spending',
                body: 'Body',
                amount: 12345678,
                date: DateTime(2026, 12, 30),
                tone: InsightTone.values.last,
                aiGenerated: true,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('NSE without a quotes address says so and fetches nothing',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: NseMarketScreen(
        db: db,
        defaultUrl: '',
        pollInterval: const Duration(hours: 1),
        fetcher: (uri, key) async {
          calls++;
          return '{}';
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Live prices are not set up'), findsOneWidget);
    expect(calls, 0);
    await tester.pumpWidget(const SizedBox());
  });
}

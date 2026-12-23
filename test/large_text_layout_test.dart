import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/charts/chart_data.dart';
import 'package:mpesa_planner/features/charts/donut_chart.dart';
import 'package:mpesa_planner/features/charts/holdings_chart.dart';
import 'package:mpesa_planner/features/charts/income_expense_bars.dart';
import 'package:mpesa_planner/features/charts/merchants_chart.dart';
import 'package:mpesa_planner/features/charts/net_worth_chart.dart';
import 'package:mpesa_planner/features/charts/spend_trend_chart.dart';
import 'package:mpesa_planner/features/home/home_screen.dart';
import 'package:mpesa_planner/features/shell/app_shell.dart';
import 'package:mpesa_planner/features/settings/settings_screen.dart';
import 'package:mpesa_planner/features/transactions/transactions_screen.dart';

void main() {
  late AppDb db;

  setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> seed() async {
    final at = DateTime(2026, 12, 8, 10);
    await db.addTransaction(
      MpesaTransaction(
        code: 'LARGE-1',
        type: TxType.sent,
        amount: 1200,
        counterparty: 'NAIVAS SUPERMARKET',
        timestamp: at,
        raw: 'test',
      ),
      'Groceries',
      at,
    );
    await db.setBudget('Groceries', 3000);
  }

  Future<void> surface(
    WidgetTester tester,
    Size size,
    double scale,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(() => tester.platformDispatcher.textScaleFactorTestValue = 1.0);
  }

  void expectNoLayoutError(WidgetTester tester, String label) {
    final e = tester.takeException();
    expect(e, isNull, reason: 'Layout exception on $label: $e');
  }

  Widget buildApp({
    required Widget home,
    required ThemeController theme,
    bool dark = false,
  }) =>
      MaterialApp(
        theme: buildTheme(Brightness.light, theme: theme.theme),
        darkTheme: buildTheme(Brightness.dark, theme: theme.theme),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: home,
      );

  testWidgets(
      'Home and shell survive 1.5x/2x text at small, normal and tablet sizes',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await seed();
    final theme = ThemeController();
    final profile = ProfileController();
    addTearDown(theme.dispose);
    addTearDown(profile.dispose);

    for (final size in const [
      Size(320, 568),
      Size(430, 932),
      Size(800, 1200),
    ]) {
      for (final scale in const [1.0, 1.5, 2.0]) {
        await surface(tester, size, scale);

        await tester.pumpWidget(MaterialApp(
          home: HomeScreen(
            db: db,
            profile: profile,
            onGoTo: (_) {},
            onOpenSettings: () {},
          ),
        ));
        await tester.pumpAndSettle();
        expectNoLayoutError(tester, 'Home ${size}x$scale');

        await tester.pumpWidget(MaterialApp(
          home: AppShell(
            db: db,
            themeController: theme,
            profile: profile,
          ),
        ));
        // The shell mounts every tab and some of them poll/network; pump a
        // bounded number of frames instead of waiting for a fully settled tree.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expectNoLayoutError(tester, 'AppShell ${size}x$scale');
      }
    }
  });

  testWidgets(
      'Settings and Transactions survive 1.5/2x small in light and dark',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await seed();
    final theme = ThemeController();
    final profile = ProfileController();
    addTearDown(theme.dispose);
    addTearDown(profile.dispose);
    await theme.load();

    for (final scale in const [1.5, 2.0]) {
      for (final dark in const [false, true]) {
        for (final size in const [Size(320, 568), Size(800, 1200)]) {
          await surface(tester, size, scale);
          await tester.pumpWidget(buildApp(
            dark: dark,
            theme: theme,
            home: SettingsScreen(db: db, controller: theme, profile: profile),
          ));
          await tester.pumpAndSettle();
          expectNoLayoutError(tester, 'Settings ${size}x$scale$dark');

          await tester.pumpWidget(buildApp(
            dark: dark,
            theme: theme,
            home: TransactionsScreen(db: db),
          ));
          await tester.pumpAndSettle();
          expectNoLayoutError(tester, 'Transactions ${size}x$scale$dark');
        }
      }
    }
  });

  testWidgets('Home and shell survive 1.5/2x in dark at small and tablet',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await seed();
    final theme = ThemeController();
    final profile = ProfileController();
    addTearDown(theme.dispose);
    addTearDown(profile.dispose);
    await theme.load();

    for (final scale in const [1.5, 2.0]) {
      for (final size in const [Size(320, 568), Size(800, 1200)]) {
        await surface(tester, size, scale);
        await tester.pumpWidget(buildApp(
          dark: true,
          theme: theme,
          home: HomeScreen(
            db: db,
            profile: profile,
            onGoTo: (_) {},
            onOpenSettings: () {},
          ),
        ));
        await tester.pumpAndSettle();
        expectNoLayoutError(tester, 'Home dark ${size}x$scale');

        await tester.pumpWidget(buildApp(
          dark: true,
          theme: theme,
          home: AppShell(
            db: db,
            themeController: theme,
            profile: profile,
          ),
        ));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expectNoLayoutError(tester, 'AppShell dark ${size}x$scale');
      }
    }
  });

  testWidgets('income raw chart and card separately at 2x small',
      (tester) async {
    final buckets = [
      ChartBucket(
        label: 'Mon',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 2),
        days: 1,
        income: 500,
        expenses: 100,
        fees: 5,
        count: 1,
        budget: 500,
      ),
      ChartBucket(
        label: 'Tue',
        start: DateTime(2026, 12, 2),
        end: DateTime(2026, 12, 3),
        days: 1,
        income: 0,
        expenses: 250,
        fees: 0,
        count: 1,
        budget: 500,
      ),
    ];
    await surface(tester, const Size(320, 568), 2.0);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SingleChildScrollView(
        child: IncomeExpenseBars(buckets: buckets),
      )),
    ));
    await tester.pumpAndSettle();
    expectNoLayoutError(tester, 'income raw 320x2.0');

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: IncomeExpenseBarsCard(buckets: buckets),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expectNoLayoutError(tester, 'income card 320x2.0');
  });

  testWidgets('spend raw chart and card separately at 2x small',
      (tester) async {
    final buckets = [
      ChartBucket(
        label: 'Mon',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 2),
        days: 1,
        income: 500,
        expenses: 100,
        fees: 5,
        count: 1,
        budget: 500,
      ),
      ChartBucket(
        label: 'Tue',
        start: DateTime(2026, 12, 2),
        end: DateTime(2026, 12, 3),
        days: 1,
        income: 0,
        expenses: 250,
        fees: 0,
        count: 1,
        budget: 500,
      ),
    ];
    await surface(tester, const Size(320, 568), 2.0);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SingleChildScrollView(
        child: SpendTrendChart(buckets: buckets),
      )),
    ));
    await tester.pumpAndSettle();
    expectNoLayoutError(tester, 'spend raw 320x2.0');

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SpendTrendChartCard(buckets: buckets, hasBudget: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expectNoLayoutError(tester, 'spend card 320x2.0');
  });

  testWidgets('all six chart cards survive 2x text at small and tablet sizes',
      (tester) async {
    final theme = ThemeController();
    addTearDown(theme.dispose);
    final buckets = [
      ChartBucket(
        label: 'Mon',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 2),
        days: 1,
        income: 500,
        expenses: 100,
        fees: 5,
        count: 1,
        budget: 500,
      ),
      ChartBucket(
        label: 'Tue',
        start: DateTime(2026, 12, 2),
        end: DateTime(2026, 12, 3),
        days: 1,
        income: 0,
        expenses: 250,
        fees: 0,
        count: 1,
        budget: 500,
      ),
    ];

    final cards = <String, Widget>{
      'spend': SpendTrendChartCard(buckets: buckets, hasBudget: true),
      'income': IncomeExpenseBarsCard(buckets: buckets),
      'merchants': MerchantsChartCard(
        merchants: const [
          ChartMerchant('NAIVAS', 1200, 1),
          ChartMerchant('KENYA POWER', 300, 2),
        ],
      ),
      'categories': CategoryDonutCard(
        categories: const [
          ChartCategory('Groceries', 1200),
          ChartCategory('Transport', 300),
        ],
      ),
      'netWorth': NetWorthChartCard(points: const [
        NetWorthPoint(
          label: '1 Dec',
          wallet: 1000,
          assets: 200,
          liabilities: 50,
        ),
      ]),
      'holdings': HoldingsChartCard(
        holdings: const [
          HoldingRow(
            symbol: 'EQFY',
            name: 'EastAfrica!',
            shares: 100,
            price: 50,
            value: 5000,
            cost: 4000,
            pl: 1000,
          ),
        ],
      ),
    };

    for (final size in const [Size(320, 568), Size(800, 1200)]) {
      for (final scale in const [1.0, 1.5, 2.0]) {
        await surface(tester, size, scale);
        for (final entry in cards.entries) {
          await tester.pumpWidget(buildApp(
            dark: false,
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(child: entry.value),
            ),
          ));
          await tester.pumpAndSettle();
          expectNoLayoutError(tester, '${entry.key} ${size}x$scale');
        }
      }
    }
  });
}

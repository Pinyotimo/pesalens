import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/assets/assets_screen.dart';
import 'package:mpesa_planner/features/budget/budget_screen.dart';
import 'package:mpesa_planner/features/charts/chart_data.dart';
import 'package:mpesa_planner/features/charts/chart_range.dart';
import 'package:mpesa_planner/features/charts/chart_range_selector.dart';
import 'package:mpesa_planner/features/charts/donut_chart.dart';
import 'package:mpesa_planner/features/charts/holdings_chart.dart';
import 'package:mpesa_planner/features/charts/income_expense_bars.dart';
import 'package:mpesa_planner/features/charts/merchants_chart.dart';
import 'package:mpesa_planner/features/charts/net_worth_chart.dart';
import 'package:mpesa_planner/features/charts/spend_trend_chart.dart';
import 'package:mpesa_planner/features/reports/reports_screen.dart';
import 'package:mpesa_planner/features/transactions/tx_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _harness(
  Widget child,
  LanguageController language, {
  bool scroll = false,
}) {
  return ListenableBuilder(
    listenable: language,
    builder: (_, __) => LocalizationScope(
      notifier: language,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: scroll ? SingleChildScrollView(child: child) : child,
        ),
      ),
    ),
  );
}

Widget _screenHarness(Widget child, LanguageController language) {
  return ListenableBuilder(
    listenable: language,
    builder: (_, __) => LocalizationScope(
      notifier: language,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: child,
      ),
    ),
  );
}

Future<LanguageController> _language(String code) async {
  SharedPreferences.setMockInitialValues({});
  final controller = LanguageController();
  await controller.load();
  await controller.setLanguage(code);
  return controller;
}

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $finder');
}

Future<AppDb> _db() async {
  final db = AppDb.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

ChartBucket _bucket(String label, double expenses, {double income = 0}) {
  final start = DateTime(2026, 12, 1);
  return ChartBucket(
    label: label,
    start: start,
    end: start.add(const Duration(days: 1)),
    days: 1,
    income: income,
    expenses: expenses,
    fees: 0,
    count: 0,
    budget: 0,
  );
}

void main() {
  group('Swahili on three screens', () {
    testWidgets('ReportsScreen shows Swahili headings, period chips and KES', (
      tester,
    ) async {
      final db = await _db();
      final at = DateTime.now();
      await db.addTransaction(
        MpesaTransaction(
          code: 'SW1',
          type: TxType.sent,
          amount: 1200,
          counterparty: 'NAIVAS SUPERMARKET',
          timestamp: at,
          raw: 'SW1',
        ),
        'Groceries',
        at,
      );

      final language = await _language(LanguageController.swahili);
      await tester.pumpWidget(
        _screenHarness(ReportsScreen(db: db), language),
      );
      await _pumpUntil(tester, find.text('Matumizi kwa kundi'));

      // Period chips come from the reports keys.
      expect(find.text('Kila siku'), findsWidgets);
      expect(find.text('Kwa mwezi'), findsWidgets);
      // Card titles and the data-table toggle come from AppStrings.
      expect(find.text('Matumizi kwa kundi'), findsOneWidget);
      expect(find.text('Jedwali ya data'), findsWidgets);
      // KES formatting survives the switch.
      expect(find.textContaining('KSh 1,200'), findsWidgets);

      await tester.tap(find.text('Jedwali ya data').first);
      await tester.pump();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Kundi'), findsOneWidget);
      expect(find.text('Kiasi'), findsOneWidget);
      expect(find.text('Asilimia'), findsOneWidget);
    });

    testWidgets('AssetsScreen shows Swahili headings and KES', (tester) async {
      final db = await _db();
      final language = await _language(LanguageController.swahili);

      await tester.pumpWidget(
        _screenHarness(AssetsScreen(db: db), language),
      );
      await _pumpUntil(tester, find.text('Thabati'));

      expect(find.text('Mali'), findsWidgets);
      expect(find.text('Dhamana'), findsWidgets);
      // Zero-valued hero totals still render through the KES formatter.
      expect(find.text('KSh 0'), findsWidgets);
    });

    testWidgets('BudgetScreen shows Swahili empty state and actions', (
      tester,
    ) async {
      final db = await _db();
      final language = await _language(LanguageController.swahili);

      await tester.pumpWidget(
        _screenHarness(BudgetScreen(db: db), language),
      );
      await _pumpUntil(tester, find.text('Bado hakuna bajeti'));

      expect(find.text('Bajeti'), findsOneWidget);
      expect(find.text('Ongeza bajeti'), findsOneWidget);
    });
  });

  group('Swahili chart widgets', () {
    testWidgets('donut, bars, merchants, trend, holdings and net worth cards', (
      tester,
    ) async {
      final language = await _language(LanguageController.swahili);

      await tester.pumpWidget(
        _harness(
          CategoryDonutCard(
            categories: const [
              ChartCategory('Groceries', 1200),
              ChartCategory('Transport', 300),
            ],
          ),
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Matumizi kwa kundi'));
      expect(find.text('Jumla ya metomwa'), findsOneWidget);
      expect(find.text('2 vikundi'), findsOneWidget);

      await tester.tap(find.text('Jedwali ya data').first);
      await tester.pump();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Kundi'), findsOneWidget);
      expect(find.text('Kiasi'), findsOneWidget);
      expect(find.text('Asilimia'), findsOneWidget);
      expect(find.text('KSh 1,200'), findsWidgets);

      await tester.pumpWidget(
        _harness(
          IncomeExpenseBarsCard(
            buckets: [_bucket('Mon', 100, income: 500), _bucket('Tue', 250)],
          ),
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Pato dhidi ya matumizi'));
      expect(find.text('Pato'), findsWidgets);
      expect(find.text('Metomwa'), findsWidgets);
      expect(find.textContaining('Jumla KSh'), findsWidgets);

      await tester.tap(find.text('Jedwali ya data').first);
      await tester.pump();
      expect(find.text('Kipindi'), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('Jumla'), findsWidgets);

      await tester.pumpWidget(
        _harness(
          MerchantsChartCard(
            merchants: const [
              ChartMerchant('NAIVAS SUPERMARKET', 1200, 1),
              ChartMerchant('KENYA POWER', 300, 2),
            ],
            total: 1500,
          ),
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Wawindaji wa kwanza'));
      await tester.tap(find.text('Jedwali ya data').first);
      await tester.pump();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Mpato'), findsOneWidget);
      expect(find.text('Kiasi'), findsOneWidget);
      expect(find.text('Asilimia'), findsOneWidget);

      await tester.pumpWidget(
        _harness(
          SpendTrendChartCard(
            buckets: [_bucket('Mon', 100), _bucket('Tue', 200)],
            hasBudget: true,
          ),
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Mwashikaji wa matumizi'));
      expect(find.text('Matumizi ya kila siku'), findsOneWidget);
      expect(find.text('Kikomo cha bajeti'), findsOneWidget);

      await tester.tap(find.text('Jedwali ya data').first);
      await tester.pump();
      expect(find.text('Bajeti'), findsOneWidget);

      await tester.pumpWidget(
        _harness(
          HoldingsChartCard(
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
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Hifadhi za NSE'));
      await tester.tap(find.text('Jedwali ya data').first);
      await tester.pump();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Alama'), findsOneWidget);
      expect(find.text('Mapato/upoza'), findsOneWidget);
      expect(find.text('Mapato/upoza %'), findsOneWidget);
      expect(find.text('Pawingu'), findsOneWidget);

      await tester.pumpWidget(
        _harness(
          NetWorthChartCard(
            points: const [
              NetWorthPoint(
                label: '1 Dec',
                wallet: 1000,
                assets: 200,
                liabilities: 50,
              ),
            ],
          ),
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Thabati kwa wakati'));
      await tester.tap(find.text('Jedwali ya data').first);
      await tester.pump();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('Tarehe'), findsOneWidget);
      expect(find.text('Pfuddo'), findsOneWidget);
      expect(find.text('Dhamana'), findsOneWidget);
      expect(find.text('Thabati'), findsWidgets);
    });

    testWidgets('range selector chips translate', (tester) async {
      final language = await _language(LanguageController.swahili);
      await tester.pumpWidget(
        _harness(
          ChartRangeBar(value: ChartRange.week, onChanged: (_) {}),
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Wiki'));
      expect(find.text('Miezi 3'), findsOneWidget);
      expect(find.text('Mwaka'), findsOneWidget);
      expect(find.text('Kipihimo'), findsOneWidget);
    });
  });

  group('English unchanged', () {
    testWidgets('English cards keep their exact labels', (tester) async {
      final language = await _language(LanguageController.english);
      await tester.pumpWidget(
        _harness(
          CategoryDonutCard(
            categories: const [ChartCategory('Groceries', 1200)],
          ),
          language,
        ),
      );
      await _pumpUntil(tester, find.text('Spending by category'));
      expect(find.text('Data table'), findsOneWidget);
      expect(find.text('Total spent'), findsOneWidget);

      await tester.pumpWidget(
        _harness(
          SpendTrendChartCard(buckets: const [], hasBudget: false),
          language,
        ),
      );
      expect(find.text('No data in this period'), findsOneWidget);
      expect(find.text('Spending trend'), findsOneWidget);
    });
  });

  group('time and money formatting are language-independent', () {
    testWidgets('TxTile shows the same clock time and KES in EN and SW', (
      tester,
    ) async {
      final row = TxRow(
        code: 'T1',
        type: 'paybill',
        amount: 1200,
        fee: 0,
        counterparty: 'NAIVAS SUPERMARKET',
        timestamp: DateTime(2026, 12, 8, 9, 41),
        category: 'Groceries',
        categoryLocked: false,
        source: 'manual',
        bucket: 'expense',
        raw: 'T1',
      );

      for (final code in [
        LanguageController.english,
        LanguageController.swahili,
      ]) {
        final language = await _language(code);
        await tester.pumpWidget(_harness(TxTile(row: row), language));
        await _pumpUntil(tester, find.textContaining('Groceries ·'));
        // The tile renders the bare amount; the KSh prefix lives in other surfaces.
        expect(find.textContaining('1,200'), findsWidgets);
        // 12-hour clock with AM/PM is not translated.
        expect(find.textContaining('9:41 AM'), findsOneWidget);
      }
    });
  });
}

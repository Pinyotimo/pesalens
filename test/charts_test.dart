import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/charts/chart_data.dart';
import 'package:mpesa_planner/features/reports/reports_screen.dart';
import 'package:mpesa_planner/features/charts/chart_range.dart';
import 'package:mpesa_planner/features/charts/chart_range_selector.dart';
import 'package:mpesa_planner/features/charts/donut_chart.dart';
import 'package:mpesa_planner/features/charts/holdings_chart.dart';
import 'package:mpesa_planner/features/charts/income_expense_bars.dart';
import 'package:mpesa_planner/features/charts/merchants_chart.dart';
import 'package:mpesa_planner/features/charts/net_worth_chart.dart';
import 'package:mpesa_planner/features/charts/spend_trend_chart.dart';

ChartBucket _bucket(
  String label,
  double expenses, {
  double income = 0,
  double budget = 0,
}) {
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
    budget: budget,
  );
}

Widget _harness(Widget child) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void _setSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $finder');
}

void main() {
  group('windowFor', () {
    test('week is the Monday-start week containing the anchor', () {
      final anchor = DateTime(2026, 12, 9, 15); // Wednesday
      final w = windowFor(ChartRange.week, anchor);
      expect(w.start, DateTime(2026, 12, 7));
      expect(w.end, DateTime(2026, 12, 14));
      expect(w.dayCount, 7);
      expect(w.label, 'Week of 7 Dec');
      expect(w.previous.start, DateTime(2026, 11, 30));
      expect(w.previous.end, DateTime(2026, 12, 7));
    });

    test('three months covers the current month plus the two before', () {
      final w = windowFor(ChartRange.threeMonths, DateTime(2026, 12, 9));
      expect(w.start, DateTime(2026, 10, 1));
      expect(w.end, DateTime(2027, 1, 1));
      expect(w.dayCount, 92);
      expect(w.label, 'Oct 2026 – Dec 2026');
    });

    test('year is the calendar year', () {
      final w = windowFor(ChartRange.year, DateTime(2026, 12, 9));
      expect(w.start, DateTime(2026, 1, 1));
      expect(w.end, DateTime(2027, 1, 1));
      expect(w.label, '2026');
      expect(w.previous.start, DateTime(2025, 1, 1));
    });

    test('custom inclusive dates become a half-open window', () {
      final w = windowFor(
        ChartRange.custom,
        DateTime(2026, 12, 9),
        customStart: DateTime(2026, 1, 10),
        customEnd: DateTime(2026, 1, 20),
      );
      expect(w.kind, ChartRange.custom);
      expect(w.start, DateTime(2026, 1, 10));
      expect(w.end, DateTime(2026, 1, 21)); // exclusive
      expect(w.dayCount, 11);
      expect(w.label, '10 Jan 2026 – 20 Jan 2026');
      // The previous window keeps the same length and ends where this one begins.
      expect(w.previous.start, DateTime(2025, 12, 30));
      expect(w.previous.end, DateTime(2026, 1, 10));
      expect(w.previous.dayCount, 11);
    });

    test('custom dates are validated and fall back to three months', () {
      final fallback = windowFor(ChartRange.threeMonths, DateTime(2026, 12, 9));
      final reversed = windowFor(
        ChartRange.custom,
        DateTime(2026, 12, 9),
        customStart: DateTime(2026, 2, 1),
        customEnd: DateTime(2026, 1, 1),
      );
      expect(reversed.kind, ChartRange.threeMonths);
      expect(reversed.start, fallback.start);
      expect(reversed.end, fallback.end);

      final missing = windowFor(ChartRange.custom, DateTime(2026, 12, 9));
      expect(missing.kind, ChartRange.threeMonths);
      expect(missing.start, fallback.start);
    });

    test('custom ranges longer than 92 days bucket by month', () {
      final w = windowFor(
        ChartRange.custom,
        DateTime(2026, 6, 1),
        customStart: DateTime(2026, 1, 1),
        customEnd: DateTime(2026, 6, 30),
      );
      expect(w.dayCount, 181);
      final data = buildChartData(
        window: w,
        rows: const [],
        previousRows: const [],
      );
      expect(data.buckets.length, 6);
      expect(data.buckets.map((b) => b.label).toList(),
          ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun']);
    });
  });

  group('buildChartData', () {
    late AppDb db;

    setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<void> seed(
      String code,
      TxType type,
      double amount, {
      required DateTime at,
      String? counterparty,
      String category = 'Groceries',
      double fee = 0,
    }) async {
      await db.addTransaction(
        MpesaTransaction(
          code: code,
          type: type,
          amount: amount,
          fee: fee,
          counterparty: counterparty,
          timestamp: at,
          raw: 'test $code',
        ),
        category,
        at,
      );
    }

    test('aggregates buckets, categories, merchants and the previous window',
        () async {
      final week = windowFor(ChartRange.week, DateTime(2026, 12, 9));
      await seed('C1', TxType.sent, 1200,
          at: DateTime(2026, 12, 8, 10),
          counterparty: 'NAIVAS SUPERMARKET',
          category: 'Groceries',
          fee: 10);
      await seed('C2', TxType.sent, 300,
          at: DateTime(2026, 12, 9, 9),
          counterparty: 'MATUSHKI',
          category: 'Transport');
      // Older duplicate spelling: the newest spelling wins the display name.
      await seed('C3', TxType.sent, 500,
          at: DateTime(2026, 12, 8, 9),
          counterparty: ' naivas  supermarket ',
          category: 'Groceries');
      await seed('I1', TxType.received, 800,
          at: DateTime(2026, 12, 1, 12),
          counterparty: 'SALOM',
          category: 'Income');
      // A previous-week expense for the delta.
      await seed('P1', TxType.sent, 400,
          at: DateTime(2026, 12, 1, 8),
          counterparty: 'WATER&POWER',
          category: 'Utilities');

      final rows = await db.between(
          week.start, week.end.subtract(const Duration(milliseconds: 1)));
      final previousRows = await db.between(week.previous.start,
          week.previous.end.subtract(const Duration(milliseconds: 1)));

      final data = buildChartData(
        window: week,
        rows: rows,
        previousRows: previousRows,
        monthlyBudget: 3000,
      );

      expect(data.income, 0);
      expect(data.expenses, 2000);
      expect(data.fees, 10);
      expect(data.count, 3);
      expect(data.hasSpending, isTrue);
      expect(data.net, -2010);
      expect(data.previousIncome, 800);
      expect(data.previousExpenses, 400);
      expect(data.netDelta,
          data.net - (data.previousIncome - data.previousExpenses));

      // Categories sorted largest first.
      expect(data.categories.map((c) => c.name).toList(),
          ['Groceries', 'Transport']);
      expect(data.categories.first.value, 1700);

      // Merchants merged by normalised payee, ranked, capped at 6.
      expect(data.merchants, hasLength(2));
      expect(data.merchants.first.name, 'NAIVAS SUPERMARKET');
      expect(data.merchants.first.value, 1700);
      expect(data.merchants.first.rank, 1);
      expect(data.merchants[1].name, 'MATUSHKI');
      expect(data.merchants[1].rank, 2);

      // Daily buckets: 7 days, spend on the 8th and 9th only, budget prorated.
      expect(data.buckets, hasLength(7));
      expect(data.buckets.first.label, 'Mon');
      expect(data.buckets.first.expenses, 0);
      expect(data.buckets[1].expenses, 1700); // 1200 + 500
      expect(data.buckets[2].expenses, 300);
      expect(data.buckets[1].fees, 10);
      expect(data.buckets.first.budget,
          closeTo(3000 / 31, 0.001)); // one day of a 31-day month
      expect(data.buckets.map((b) => b.budget).reduce((a, b) => a + b),
          closeTo(3000 * 7 / 31, 0.01)); // the week's allowance in total
      expect(data.buckets.every((b) => b.budget > 0), isTrue);
      expect(data.monthlyBudget, 3000);
      expect(data.hasBudget, isTrue);
    });

    test('no rows produces an empty series rather than an exception', () {
      final w = windowFor(ChartRange.threeMonths, DateTime(2026, 12, 9));
      final data = buildChartData(
        window: w,
        rows: const [],
        previousRows: const [],
        monthlyBudget: 1000,
      );
      expect(data.income, 0);
      expect(data.expenses, 0);
      expect(data.count, 0);
      expect(data.categories, isEmpty);
      expect(data.merchants, isEmpty);
      expect(data.hasSpending, isFalse);
      expect(data.hasBudget, isTrue);
      expect(data.buckets, hasLength(3));
      expect(data.buckets.map((b) => b.expenses).every((v) => v == 0), isTrue);
    });

    test('fees are tracked separately from spending', () async {
      final w = windowFor(ChartRange.week, DateTime(2026, 12, 9));
      await seed('F1', TxType.sent, 100,
          at: DateTime(2026, 12, 8, 12), fee: 25, category: 'Fees');
      final rows = await db.between(
          w.start, w.end.subtract(const Duration(milliseconds: 1)));
      final data =
          buildChartData(window: w, rows: rows, previousRows: const []);
      expect(data.expenses, 100);
      expect(data.fees, 25);
      expect(data.net, -125); // income - expenses - fees
      expect(data.categories.single.value, 100);
    });
  });

  group('chart range selector', () {
    testWidgets('custom range applies the picked start and end',
        (tester) async {
      ChartRangeWindow? picked;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ChartRangeBar(
            value: ChartRange.week,
            customStart: DateTime(2026, 1, 10),
            customEnd: DateTime(2026, 1, 20),
            onChanged: (window) => picked = window,
          ),
        ),
      ));
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();

      // First picker: keep its initial start date.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      // Second picker: keep its initial end date.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(picked, isNotNull);
      expect(picked!.kind, ChartRange.custom);
      expect(picked!.start, DateTime(2026, 1, 10));
      expect(picked!.end, DateTime(2026, 1, 21)); // exclusive
      expect(picked!.dayCount, 11);
      expect(picked!.label, '10 Jan 2026 – 20 Jan 2026');
    });
  });

  group('reports integration', () {
    testWidgets('reports wraps each chart in a card with a data table',
        (tester) async {
      _setSurface(tester);
      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final at = DateTime(2026, 12, 5, 10);
      await db.addTransaction(
        MpesaTransaction(
          code: 'R1',
          type: TxType.sent,
          amount: 1200,
          counterparty: 'NAIVAS',
          timestamp: at,
          raw: 'r1',
        ),
        'Groceries',
        at,
      );

      await tester.pumpWidget(MaterialApp(home: ReportsScreen(db: db)));
      await pumpUntil(tester, find.text('Spending by category'));
      // Let the count-up animations finish before toggling a card to its table.
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Spending trend'), findsOneWidget);
      expect(find.text('Top payees'), findsOneWidget);
      expect(find.text('Data table'), findsNWidgets(3));

      await tester.tap(find.text('Data table').first);
      await tester.pump();
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('KSh 1,200'), findsWidgets);
    });
  });

  group('chart cards', () {
    testWidgets('spend trend shows the empty state and an accessible table',
        (tester) async {
      _setSurface(tester);
      await tester.pumpWidget(_harness(SpendTrendChartCard(buckets: const [])));
      expect(find.text('No data in this period'), findsOneWidget);
      expect(find.text('Data table'), findsNothing); // nothing to tabulate

      await tester.pumpWidget(_harness(SpendTrendChartCard(
        buckets: [
          _bucket('Mon', 100, budget: 500),
          _bucket('Tue', 200, budget: 500),
          _bucket('Wed', 300, budget: 500),
        ],
        hasBudget: true,
      )));
      expect(find.text('Spending trend'), findsOneWidget);
      expect(find.text('Data table'), findsOneWidget);
      expect(find.text('Daily spend'), findsOneWidget);
      expect(find.text('Budget limit'), findsOneWidget);

      // Let the count-up animation finish before swapping the chart for the
      // table, otherwise its ticker is disposed mid-flight.
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Data table'));
      await tester.pump();
      expect(find.text('Chart'), findsOneWidget);
      expect(find.text('Period'), findsOneWidget);
      expect(find.text('Spent'), findsOneWidget);
      expect(find.text('Budget'), findsOneWidget);
      expect(find.text('KSh 300'), findsOneWidget);
      // The chart itself is excluded from semantics when the table is shown.
      expect(find.byType(DataTable), findsOneWidget);
    });

    testWidgets('merchants card shows empty state and a ranked table',
        (tester) async {
      _setSurface(tester);
      await tester
          .pumpWidget(_harness(const MerchantsChartCard(merchants: [])));
      expect(find.text('No spending in this period'), findsOneWidget);
      expect(find.text('Data table'), findsNothing);

      await tester.pumpWidget(_harness(MerchantsChartCard(
        merchants: const [
          ChartMerchant('NAIVAS SUPERMARKET', 1200, 1),
          ChartMerchant('KENYA POWER', 300, 2),
        ],
        total: 1500,
      )));
      expect(find.text('Top payees'), findsOneWidget);
      await tester.tap(find.text('Data table'));
      await tester.pump();
      expect(find.text('#'), findsOneWidget);
      expect(find.text('Payee'), findsOneWidget);
      expect(find.text('Amount'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('NAIVAS SUPERMARKET'), findsOneWidget);
      expect(find.text('KSh 1,200'), findsOneWidget);
      expect(find.text('80.0%'), findsOneWidget);
      expect(find.byType(DataTable), findsOneWidget);
    });

    testWidgets('category donut shows empty state and an accessible table',
        (tester) async {
      _setSurface(tester);
      await tester
          .pumpWidget(_harness(const CategoryDonutCard(categories: [])));
      expect(find.text('No spending in this period'), findsOneWidget);
      expect(find.text('Data table'), findsNothing);

      await tester.pumpWidget(_harness(CategoryDonutCard(
        categories: const [
          ChartCategory('Groceries', 1200),
          ChartCategory('Transport', 300),
        ],
      )));
      expect(find.text('Spending by category'), findsOneWidget);
      await tester.tap(find.text('Data table'));
      await tester.pump();
      expect(find.text('Category'), findsOneWidget);
      expect(find.text('KSh 1,200'), findsOneWidget);
      expect(find.text('80.0%'), findsOneWidget);
      expect(find.byType(DataTable), findsOneWidget);
    });

    testWidgets('net worth card shows empty state and a per-date table',
        (tester) async {
      _setSurface(tester);
      await tester.pumpWidget(_harness(const NetWorthChartCard(points: [])));
      expect(find.text('No net worth history yet'), findsOneWidget);
      expect(find.text('Data table'), findsNothing);

      await tester.pumpWidget(_harness(const NetWorthChartCard(points: [
        NetWorthPoint(
          label: '1 Dec',
          wallet: 1000,
          assets: 200,
          liabilities: 50,
        ),
      ])));
      expect(find.text('Net worth over time'), findsOneWidget);
      await tester.tap(find.text('Data table'));
      await tester.pump();
      expect(find.text('Net worth'), findsOneWidget);
      expect(find.text('KSh 1,150'), findsOneWidget);
      expect(find.byType(DataTable), findsOneWidget);
    });

    testWidgets('income vs spending card shows empty state and a table',
        (tester) async {
      _setSurface(tester);
      await tester
          .pumpWidget(_harness(const IncomeExpenseBarsCard(buckets: [])));
      expect(find.text('No data in this period'), findsOneWidget);

      await tester.pumpWidget(_harness(IncomeExpenseBarsCard(
        buckets: [
          _bucket('Mon', 100, income: 500),
          _bucket('Tue', 250, income: 0),
        ],
      )));
      expect(find.text('Income vs spending'), findsOneWidget);
      await tester.tap(find.text('Data table'));
      await tester.pump();
      expect(find.text('Fees'), findsOneWidget);
      expect(find.text('KSh 500'), findsOneWidget);
      expect(find.byType(DataTable), findsOneWidget);
    });

    testWidgets('holdings card shows empty state and a detailed table',
        (tester) async {
      _setSurface(tester);
      await tester.pumpWidget(_harness(const HoldingsChartCard(holdings: [])));
      expect(find.text('No NSE holdings yet'), findsOneWidget);

      await tester.pumpWidget(_harness(const HoldingsChartCard(holdings: [
        HoldingRow(
          symbol: 'EQFY',
          name: 'EastAfrica!',
          shares: 100,
          price: 50,
          value: 5000,
          cost: 4000,
          pl: 1000,
        ),
      ])));
      expect(find.text('NSE holdings'), findsOneWidget);
      await tester.tap(find.text('Data table'));
      await tester.pump();
      expect(find.text('Symbol'), findsOneWidget);
      expect(find.text('Gain/loss %'), findsOneWidget);
      expect(find.text('EQFY'), findsOneWidget);
      expect(find.byType(DataTable), findsOneWidget);
    });
  });
}

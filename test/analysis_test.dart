import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/bucket.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/charts/analysis_data.dart';
import 'package:mpesa_planner/features/charts/analysis_screen.dart';
import 'package:mpesa_planner/features/charts/category_detail_screen.dart';
import 'package:mpesa_planner/features/charts/chart_data.dart';
import 'package:mpesa_planner/features/charts/chart_range.dart';
import 'package:mpesa_planner/features/charts/donut_chart.dart';
import 'package:mpesa_planner/features/reports/report_service.dart';

var _n = 0;
TxRow tx(
  double amount,
  DateTime at, {
  String type = 'till',
  String category = 'Groceries',
  double fee = 0,
  String? bucket,
}) =>
    TxRow(
      code: 'C${_n++}',
      type: type,
      amount: amount,
      fee: fee,
      timestamp: at,
      category: category,
      categoryLocked: false,
      source: 'mpesa',
      bucket: bucket ?? defaultBucketForType(type),
      raw: '',
    );

final now = DateTime(2026, 12, 10, 12);

List<TxRow> sample() => [
      tx(1000, DateTime(2026, 12, 2), category: 'Groceries', fee: 5),
      tx(500, DateTime(2026, 12, 3), category: 'Transport'),
      tx(200, DateTime(2026, 12, 4), type: 'withdraw', category: 'Cash', fee: 28),
      tx(50000, DateTime(2026, 12, 1),
          type: 'received', category: 'Salary'),
      // Excluded from spend and income.
      tx(3000, DateTime(2026, 12, 5), type: 'deposit', category: 'Cash'),
      tx(2000, DateTime(2026, 12, 6), type: 'fuliza', category: 'Loans', fee: 30),
      tx(800, DateTime(2026, 11, 5), category: 'Groceries'),
      tx(500, DateTime(2026, 11, 8), category: 'Transport', fee: 10),
      tx(40000, DateTime(2026, 11, 1), type: 'received', category: 'Salary'),
      tx(999, DateTime(2026, 5, 1), category: 'Groceries'), // outside window
    ];

void main() {
  group('buildAnalysis reconciliation', () {
    final data = buildAnalysis(rows: sample(), now: now);

    test('category sums equal total spend; transfers and drains excluded', () {
      final cur = data.current;
      final sum = cur.spendByCategory.values.fold<double>(0, (a, b) => a + b);
      expect(sum, cur.expenses);
      expect(cur.expenses, 1700);
      expect(cur.income, 50000);
      expect(data.spendDeltas.fold<double>(0, (a, d) => a + d.current),
          cur.expenses);
      expect(data.spendDeltas.fold<double>(0, (a, d) => a + d.previous),
          data.previous.expenses);
    });

    test('fees are separate, never in categories, and include fuliza', () {
      expect(data.current.fees, 63);
      expect(data.current.net, 50000 - 1700 - 63);
      expect(data.fees.percentOfSpend, closeTo(63 / 1700 * 100, 1e-9));
    });

    test('category matrix columns equal monthly spend', () {
      final m = data.categoryMatrix;
      for (var i = 0; i < data.months.length; i++) {
        expect(m.fold<double>(0, (a, c) => a + c.values[i]),
            closeTo(data.months[i].expenses, 1e-9));
      }
    });

    test('deltas, trend direction and percent', () {
      final groc =
          data.spendDeltas.firstWhere((d) => d.name == 'Groceries');
      expect(groc.delta, 200);
      expect(groc.percent, 25);
      expect(groc.trend, Trend.up);
      final transport =
          data.spendDeltas.firstWhere((d) => d.name == 'Transport');
      expect(transport.trend, Trend.flat);
      expect(const CategoryDelta('x', 5, 0).trend, Trend.fresh);
      expect(const CategoryDelta('x', 0, 5).trend, Trend.down);
      expect(const CategoryDelta('x', 5, 0).percent, isNull);
    });

    test('savings rate and previous savings rate', () {
      expect(data.savingsRate, closeTo((50000 - 1700 - 63) / 50000 * 100, 1e-9));
      expect(data.previousSavingsRate,
          closeTo((40000 - 1300 - 10) / 40000 * 100, 1e-9));
      final none = buildAnalysis(rows: const [], now: now);
      expect(none.savingsRate, isNull);
      expect(none.isEmpty, isTrue);
    });

    test('movers sorted by absolute change', () {
      final d = buildAnalysis(rows: [
        tx(100, DateTime(2026, 12, 2), category: 'A'),
        tx(1000, DateTime(2026, 11, 2), category: 'B'),
        tx(500, DateTime(2026, 12, 2), category: 'C'),
        tx(450, DateTime(2026, 11, 2), category: 'C'),
      ], now: now);
      expect(d.movers.first.name, 'B');
      expect(d.movers.map((m) => m.name), isNot(contains('Z')));
    });

    test('trends keep top categories with one value per month', () {
      expect(data.trends.first.name, 'Groceries');
      expect(data.trends.first.values.length, 6);
      expect(data.trends.first.values.last, 1000);
    });
  });

  test('projection uses average daily spend and budget', () {
    final d = buildAnalysis(
        rows: [tx(1000, DateTime(2026, 12, 2))], now: now, monthlyBudget: 2000);
    final p = d.projection;
    expect(p.daysElapsed, 10);
    expect(p.averageDaily, 100);
    expect(p.projected, 3100);
    expect(p.overBudget, isTrue);
    expect(p.overBy, 1100);
    expect(p.daysLeft, 21);
    final noBudget = buildAnalysis(rows: const [], now: now).projection;
    expect(noBudget.hasBudget, isFalse);
    expect(noBudget.overBudget, isFalse);
  });

  group('fee hints', () {
    FeeHintKind hintFor(List<TxRow> r) =>
        buildAnalysis(rows: r, now: now).fees.hint;
    test('none, fuliza, withdrawals, small transfers, general', () {
      expect(hintFor([tx(100, DateTime(2026, 12, 2))]), FeeHintKind.none);
      expect(
          hintFor([
            tx(100, DateTime(2026, 12, 2), type: 'fuliza', fee: 20),
            tx(100, DateTime(2026, 12, 2), fee: 5),
          ]),
          FeeHintKind.fuliza);
      expect(
          hintFor([tx(100, DateTime(2026, 12, 2), type: 'withdraw', fee: 30)]),
          FeeHintKind.withdrawals);
      expect(
          hintFor([
            for (var i = 0; i < 5; i++)
              tx(100, DateTime(2026, 12, 2), type: 'sent', fee: 7),
          ]),
          FeeHintKind.smallTransfers);
      expect(
          hintFor([
            tx(100, DateTime(2026, 12, 2), type: 'sent', fee: 7),
            tx(100, DateTime(2026, 12, 2), type: 'paybill', fee: 5),
            tx(100, DateTime(2026, 12, 2), type: 'airtime', fee: 5),
            tx(100, DateTime(2026, 12, 2), type: 'till', fee: 5),
          ]),
          FeeHintKind.general);
    });
  });

  group('category drill', () {
    test('only that category, expense bucket, newest first', () {
      final d = buildCategoryDrill(
          rows: sample(), category: 'Groceries', now: now);
      expect(d.currentSpend, 1000);
      expect(d.previousSpend, 800);
      expect(d.spend.length, 6);
      expect(d.fees.last, 5);
      expect(d.transactions.length, 2);
      expect(d.transactions.first.timestamp.isAfter(d.transactions.last.timestamp),
          isTrue);
      expect(d.total, 1800);
    });
  });

  group('groupSmallCategories', () {
    final cats = [
      for (var i = 0; i < 10; i++) ChartCategory('C$i', 100.0 * (10 - i)),
      const ChartCategory('Other', 25),
    ];
    test('caps slices, sorts, reconciles to total', () {
      final g = groupSmallCategories(cats, 'Other');
      expect(g.length, 7);
      expect(g.last.grouped, isTrue);
      expect(g.first.name, 'C0');
      expect(g.fold<double>(0, (a, c) => a + c.value),
          cats.fold<double>(0, (a, c) => a + c.value));
      for (var i = 1; i < g.length - 1; i++) {
        expect(g[i - 1].value >= g[i].value, isTrue);
      }
    });
    test('real Other folds into the merged slice; small lists untouched', () {
      final g = groupSmallCategories(const [
        ChartCategory('A', 10),
        ChartCategory('Other', 5),
        ChartCategory('B', 20),
      ], 'Other');
      expect(g.map((c) => c.name), ['B', 'A', 'Other']);
      expect(g.last.value, 5);
      final small = groupSmallCategories(const [
        ChartCategory('A', 10),
        ChartCategory('B', 5),
      ], 'Other');
      expect(small.length, 2);
      expect(small.any((c) => c.grouped), isFalse);
    });
    test('zero values dropped', () {
      expect(
          groupSmallCategories(const [ChartCategory('A', 0)], 'Other'), isEmpty);
    });
  });

  group('chart and report totals agree', () {
    final rows = sample().where((t) => t.timestamp.month == 12).toList();
    test('buildChartData categories sum to expenses; summarize matches', () {
      final window = windowFor(ChartRange.threeMonths, now);
      final cd = buildChartData(
          window: window, rows: rows, previousRows: const []);
      final sum = cd.categories.fold<double>(0, (a, c) => a + c.value);
      expect(sum, cd.expenses);
      final rs = summarize(rows);
      expect(rs.expenses, cd.expenses);
      expect(rs.income, cd.income);
      expect(rs.fees, cd.fees);
      expect(rs.byCategory.values.fold<double>(0, (a, b) => a + b),
          rs.expenses);
    });
    test('net delta compares like with like (fees in both periods)', () {
      final window = windowFor(ChartRange.threeMonths, now);
      final prev = [tx(100, DateTime(2026, 11, 2), fee: 10)];
      final cd = buildChartData(
          window: window, rows: const [], previousRows: prev);
      expect(cd.previousNet, -110);
      expect(cd.netDelta, 110);
    });
  });

  group('widgets', () {
    Widget host(Widget child, {double scale = 1, Brightness b = Brightness.light}) =>
        MaterialApp(
          theme: ThemeData(brightness: b),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
                disableAnimations: true, textScaler: TextScaler.linear(scale)),
            child: w!,
          ),
          home: Scaffold(body: SingleChildScrollView(child: child)),
        );

    for (final (scale, b) in [
      (1.0, Brightness.light),
      (2.0, Brightness.dark),
    ]) {
      testWidgets('AnalysisView renders at ${scale}x $b', (tester) async {
        tester.view.physicalSize = const Size(900, 3000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        String? tapped;
        await tester.pumpWidget(host(
            AnalysisView(
                data: buildAnalysis(
                    rows: sample(), now: now, monthlyBudget: 5000),
                onCategoryTap: (c) => tapped = c),
            scale: scale,
            b: b));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Biggest movers'), findsOneWidget);
        expect(find.text('M-Pesa fees'), findsOneWidget);
        expect(find.textContaining('Up 25%'), findsWidgets);
        await tester.tap(find.text('Groceries').first);
        expect(tapped, 'Groceries');
      });
    }

    testWidgets('AnalysisView empty state', (tester) async {
      await tester.pumpWidget(
          host(AnalysisView(data: buildAnalysis(rows: const [], now: now))));
      await tester.pump();
      expect(find.text('Not enough data yet'), findsOneWidget);
    });

    testWidgets('donut card groups to 7 rows with percentages', (tester) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(CategoryDonutCard(categories: [
        for (var i = 0; i < 10; i++) ChartCategory('Cat$i', 100.0 * (10 - i)),
      ])));
      await tester.pump();
      expect(find.text('Cat5'), findsOneWidget);
      expect(find.text('Cat6'), findsNothing);
      expect(find.text('Other'), findsOneWidget);
      expect(find.text('16%'), findsOneWidget); // Cat1 = 900 / 5500
      expect(find.text('18%'), findsNWidgets(2)); // Cat0 and Other
    });

    testWidgets('CategoryDrillView renders', (tester) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(CategoryDrillView(
          drill: buildCategoryDrill(
              rows: sample(), category: 'Groceries', now: now))));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Spent this month'), findsOneWidget);
    });
  });
}

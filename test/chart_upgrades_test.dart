import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/format.dart';
import 'package:mpesa_planner/core/bucket.dart';
import 'package:mpesa_planner/core/models/nse_quote.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/charts/analysis_screen.dart';
import 'package:mpesa_planner/features/charts/candle_chart.dart';
import 'package:mpesa_planner/features/charts/chart_range.dart';
import 'package:mpesa_planner/features/charts/charts_tab.dart';
import 'package:mpesa_planner/features/charts/heatmap_calendar.dart';

var _n = 0;
TxRow tx(double amount, DateTime at,
        {double? balance, String type = 'till', String source = 'mpesa'}) =>
    TxRow(
      code: 'U${_n++}',
      type: type,
      amount: amount,
      fee: 5,
      balance: balance,
      timestamp: at,
      category: 'Groceries',
      categoryLocked: false,
      source: source,
      bucket: defaultBucketForType(type),
      raw: '',
    );

NseQuote quote(double price, DateTime at) => NseQuote(
      symbol: 'SCOM',
      name: 'Safaricom',
      price: price,
      change: 0.5,
      changePercent: 1,
      dividendYield: 4,
      updatedAt: at,
    );

final now = DateTime(2026, 12, 10, 12);

void main() {
  test('month candles open at the previous close and skip bank balances', () {
    final candles = monthCandles([
      tx(1, DateTime(2026, 11, 2), balance: 500),
      tx(1, DateTime(2026, 11, 20), balance: 900),
      tx(1, DateTime(2026, 12, 3), balance: 200),
      tx(1, DateTime(2026, 12, 4), balance: 400),
      tx(1, DateTime(2026, 12, 5), balance: 99999, source: 'bank'),
    ]);
    expect(candles, hasLength(2));
    final dec = candles.last;
    expect((dec.open, dec.high, dec.low, dec.close), (900, 900, 200, 400));
  });

  test('percent changes always carry an arrow', () {
    expect(percentChange(2.4), '▲ 2.4%');
    expect(percentChange(-1.1), '▼ 1.1%');
    expect(percentChange(-0.01), '0.0%');
    expect(compact(1200000), '1.2M');
    expect(compact(45000), '45K');
  });

  test('every theme asks for tabular figures', () {
    for (final id in AppThemeId.values) {
      final text = buildTheme(Brightness.light, theme: id).textTheme;
      for (final style in [text.bodyMedium, text.titleLarge]) {
        expect(
            style!.fontFeatures, contains(const FontFeature.tabularFigures()));
      }
    }
  });

  test('daily spend adds up expenses only', () {
    final spend = dailySpend([
      tx(100, DateTime(2026, 12, 1, 9)),
      tx(50, DateTime(2026, 12, 1, 18)),
      tx(9000, DateTime(2026, 12, 1), type: 'received'),
    ]);
    expect(spend, {DateTime(2026, 12, 1): 150});
  });

  test('month and all ranges', () {
    final month = windowFor(ChartRange.month, now);
    expect(
        (month.start, month.end), (DateTime(2026, 12), DateTime(2027, 1, 1)));
    expect(month.previous.start, DateTime(2026, 11));

    final all = fitToData(
        windowFor(ChartRange.all, now), [tx(1, DateTime(2026, 3, 17))], now);
    expect(all.start, DateTime(2026, 3));
    expect(all.previous.dayCount, 0);
  });

  test('each feed refresh keeps one price per symbol per day', () async {
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.replaceTickers([quote(20, DateTime(2026, 12, 8, 10))]);
    await db.replaceTickers([quote(21, DateTime(2026, 12, 8, 15))]);
    await db.replaceTickers([quote(23, DateTime(2026, 12, 9, 10))]);
    final history = (await db.priceHistory())['SCOM']!;
    expect([for (final p in history) p.price], [21, 23]);
  });

  for (final (label, scale, theme) in [
    ('default', 1.0, AppThemeId.mpesa),
    ('large text, terminal theme', 2.0, AppThemeId.terminal),
  ]) {
    testWidgets('Charts tab lays out on a phone: $label', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      for (var i = 0; i < 60; i++) {
        final at = now.subtract(Duration(days: i));
        await db.into(db.transactions).insert(tx(100.0 + i, at,
            balance: 5000.0 + i * 37, type: i % 9 == 0 ? 'received' : 'till'));
      }
      await db.replaceTickers([quote(20, DateTime(2026, 12, 8))]);
      await db.replaceTickers([quote(23, DateTime(2026, 12, 9))]);
      await db.into(db.budgets).insert(
          BudgetsCompanion.insert(category: 'Groceries', monthlyLimit: 500));

      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light, theme: theme),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: AnalysisScreen(db: db, now: now),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final title in [
        'Net worth over time',
        'Cash flow',
        'NSE share price',
        'Budget progress',
        'Daily spending',
        'Monthly balance range',
      ]) {
        expect(find.text(title, skipOffstage: false), findsOneWidget,
            reason: title);
      }

      // Every range reloads without errors, including the busiest ones.
      for (final chip in ['1M', 'All', '1W']) {
        final finder = find.text(chip, skipOffstage: false);
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: chip);
      }
    });
  }
}

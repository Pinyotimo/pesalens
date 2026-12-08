import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/nse_quote.dart';
import 'package:mpesa_planner/data/database.dart';

NseQuote quote(String symbol, double price, double change) => NseQuote(
      symbol: symbol,
      name: symbol,
      price: price,
      change: change,
      changePercent: change,
      volume: 1000,
      dividendYield: 3,
      updatedAt: DateTime(2026, 12, 9, 12),
    );

void main() {
  late AppDb db;

  setUp(() => db = AppDb(executor: NativeDatabase.memory()));
  tearDown(() => db.close());

  test('replaceTickers stores the quote book', () async {
    await db.replaceTickers([
      quote('SCOM', 100, 2),
      quote('EABL', 95, -1.5),
    ]);

    final rows = await db.tickers();
    expect(rows.map((r) => r.symbol).toList(), ['EABL', 'SCOM']);
    expect(rows.first.price, 95);
    expect(rows.first.changePercent, -1.5);
    expect(rows.first.volume, 1000);
    expect(rows.first.dividendYield, 3);
  });

  test('replaceTickers replaces instead of appending', () async {
    await db.replaceTickers([quote('SCOM', 100, 0)]);
    await db.replaceTickers([quote('SCOM', 101, 1)]);

    final rows = await db.tickers();
    expect(rows, hasLength(1));
    expect(rows.single.price, 101);
  });

  test('holdings can be added, updated and removed', () async {
    final id = await db.addHolding('SCOM', 10, 90);
    expect((await db.holdings()).single.shares, 10);

    await db.saveHolding(id, 'SCOM', 12, 95);
    expect((await db.holdings()).single.shares, 12);
    expect((await db.holdings()).single.avgBuyPrice, 95);

    expect(await db.deleteHolding(id), 1);
    expect(await db.holdings(), isEmpty);
  });

  test('saveHolding inserts when no id is given', () async {
    final id = await db.saveHolding(null, 'EABL', 4, 80);
    expect(id, isA<int>());
    expect(id > 0, isTrue);
    expect((await db.holdings()).single.symbol, 'EABL');
  });

  test('holdingsWithPrices joins the latest quote', () async {
    await db.replaceTickers([quote('SCOM', 110, 1)]);
    await db.addHolding('SCOM', 10, 100);

    final rows = await db.holdingsWithPrices();
    expect(rows.single.price, 110);
    expect(rows.single.value, 1100);
    expect(rows.single.cost, 1000);
    expect(rows.single.pl, 100);
  });

  test('a holding without a quote prices at zero', () async {
    await db.addHolding('NOPE', 5, 10);
    expect((await db.holdingsWithPrices()).single.price, 0);
  });
}

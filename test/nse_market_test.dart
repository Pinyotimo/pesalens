import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/market_status.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/more/nse_market_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _feed = '''
{
  "updatedAt": "2026-12-09T09:30:00Z",
  "source": "live",
  "quotes": [
    {
      "symbol": "SCOM",
      "name": "Safaricom",
      "price": 100.5,
      "change": 1.5,
      "changePercent": 1.52,
      "volume": 1250000,
      "dividendYield": 4.2,
      "updatedAt": "2026-12-09T09:29:00Z"
    },
    {
      "symbol": "EABL",
      "name": "East Africa Breweries",
      "price": 95,
      "change": -1.25,
      "changePercent": -1.3,
      "volume": 80000,
      "dividendYield": 3.1,
      "updatedAt": "2026-12-09T09:29:00Z"
    }
  ]
}
''';

NseTicker _ticker(
  String symbol,
  DateTime updatedAt, {
  double price = 100,
  double? change = 0,
}) =>
    NseTicker(
      symbol: symbol,
      name: symbol,
      price: price,
      change: change,
      changePercent: change,
      volume: 1000,
      dividendYield: 3,
      updatedAt: updatedAt,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('NseFeedPayload parsing', () {
    test('parses a proxy-style payload with quotes, time and source', () {
      final payload = NseFeedPayload.parse(_feed);

      expect(payload.quotes, hasLength(2));
      expect(payload.quotes.map((q) => q.symbol).toList(), ['SCOM', 'EABL']);
      expect(payload.quotes.first.price, 100.5);
      expect(payload.quotes.first.change, 1.5);
      expect(payload.quotes.first.changePercent, 1.52);
      expect(payload.quotes.first.volume, 1250000);
      expect(payload.quotes.first.dividendYield, 4.2);
      expect(payload.quotes.first.updatedAt, DateTime.utc(2026, 12, 9, 9, 29));
      expect(payload.updatedAt, DateTime.utc(2026, 12, 9, 9, 30));
      expect(payload.source, 'live');
      expect(payload.isSample, isFalse);
    });

    test('flags MyStocks sandbox data as non-live', () {
      final payload = NseFeedPayload.parse(
        '{"source":"mystocks-sandbox","updatedAt":"2026-12-09T09:30:00Z",'
        '"quotes":[{"symbol":"SCOM","name":"Safaricom","price":100}]}',
      );
      expect(payload.isSandbox, isTrue);
      expect(payload.isSample, isFalse);
    });

    test('parses a bare JSON array', () {
      final payload = NseFeedPayload.parse(
        '[{"symbol":"KCB","price":32,"change":0.4,"changePercent":1.27,'
        '"volume":980000,"dividendYield":5.4}]',
      );

      expect(payload.quotes, hasLength(1));
      expect(payload.quotes.single.symbol, 'KCB');
      expect(payload.quotes.single.price, 32);
      expect(payload.quotes.single.changePercent, 1.27);
      expect(payload.source, 'unknown');
    });

    test('rejects malformed JSON', () {
      expect(() => NseFeedPayload.parse('{ not json'), throwsFormatException);
      expect(() => NseFeedPayload.parse(''), throwsFormatException);
    });

    test('rejects JSON without a quotes list', () {
      expect(() => NseFeedPayload.parse('{"foo":1}'), throwsFormatException);
      expect(
          () => NseFeedPayload.parse('{"quotes":{}}'), throwsFormatException);
    });

    test('treats an empty quote list as empty rather than an error', () {
      final payload = NseFeedPayload.parse(
        '{"quotes":[],"updatedAt":"2026-12-09T09:30:00Z","source":"live"}',
      );

      expect(payload.quotes, isEmpty);
      expect(payload.updatedAt, DateTime.utc(2026, 12, 9, 9, 30));
    });

    test('skips entries without a usable symbol or price', () {
      final payload = NseFeedPayload.parse(
        '[{"symbol":"SCOM","price":10},{"name":"No symbol"},'
        '{"symbol":"BAD","price":"nope"},42]',
      );

      expect(payload.quotes, hasLength(1));
      expect(payload.quotes.single.symbol, 'SCOM');
      expect(payload.quotes.single.price, 10);
    });

    test('falls back to the newest quote time when updatedAt is missing', () {
      final payload = NseFeedPayload.parse(
        '[{"symbol":"AAA","price":1,"updatedAt":"2026-12-09T08:00:00Z"},'
        '{"symbol":"BBB","price":2,"updatedAt":"2026-12-09T08:05:00Z"}]',
      );

      expect(payload.updatedAt, DateTime.utc(2026, 12, 9, 8, 5));
    });
  });

  group('classifyFeed', () {
    // Wednesday 2026-12-09: 09:35 UTC = 12:35 EAT (open), 13:30 UTC = 16:30
    // EAT (closed).
    final openNow = DateTime.utc(2026, 12, 9, 9, 35);
    final closedNow = DateTime.utc(2026, 12, 9, 13, 30);

    test('reports loading before the first attempt', () {
      expect(
        classifyFeed(
          cached: const <NseTicker>[],
          lastGoodAt: null,
          error: null,
          hasAttempted: false,
          isFetching: false,
          now: openNow,
        ),
        NseFeedState.loading,
      );
    });

    test('reports live for fresh quotes while the market is open', () {
      final fresh =
          _ticker('SCOM', openNow.subtract(const Duration(minutes: 2)));

      expect(
        classifyFeed(
          cached: [fresh],
          lastGoodAt: fresh.updatedAt,
          error: null,
          hasAttempted: true,
          isFetching: false,
          now: openNow,
        ),
        NseFeedState.live,
      );
    });

    test('reports stale when quotes are old while the market is open', () {
      final old =
          _ticker('SCOM', openNow.subtract(const Duration(minutes: 20)));

      expect(
        classifyFeed(
          cached: [old],
          lastGoodAt: old.updatedAt,
          error: null,
          hasAttempted: true,
          isFetching: false,
          now: openNow,
        ),
        NseFeedState.stale,
      );
    });

    test('allows quotes up to 24h old while the market is closed', () {
      final recent =
          _ticker('SCOM', closedNow.subtract(const Duration(hours: 2)));

      expect(
        classifyFeed(
          cached: [recent],
          lastGoodAt: recent.updatedAt,
          error: null,
          hasAttempted: true,
          isFetching: false,
          now: closedNow,
        ),
        NseFeedState.live,
      );

      final ancient = _ticker(
        'SCOM',
        closedNow.subtract(const Duration(hours: 25)),
      );
      expect(
        classifyFeed(
          cached: [ancient],
          lastGoodAt: ancient.updatedAt,
          error: null,
          hasAttempted: true,
          isFetching: false,
          now: closedNow,
        ),
        NseFeedState.stale,
      );
    });

    test('reports offline when a refresh fails but quotes are cached', () {
      final fresh =
          _ticker('SCOM', openNow.subtract(const Duration(minutes: 1)));

      expect(
        classifyFeed(
          cached: [fresh],
          lastGoodAt: fresh.updatedAt,
          error: StateError('offline'),
          hasAttempted: true,
          isFetching: false,
          now: openNow,
        ),
        NseFeedState.offline,
      );
    });

    test('reports offline when nothing is cached and the first fetch failed',
        () {
      expect(
        classifyFeed(
          cached: const <NseTicker>[],
          lastGoodAt: null,
          error: StateError('offline'),
          hasAttempted: true,
          isFetching: false,
          now: openNow,
        ),
        NseFeedState.offline,
      );
    });

    test('reports empty when the feed succeeds with no quotes', () {
      expect(
        classifyFeed(
          cached: const <NseTicker>[],
          lastGoodAt: null,
          error: null,
          hasAttempted: true,
          isFetching: false,
          now: openNow,
        ),
        NseFeedState.empty,
      );
    });
  });

  group('market hours', () {
    test('follows weekdays 09:00-15:00 EAT (UTC+3)', () {
      // 06:00 UTC is 09:00 EAT; 12:00 UTC is 15:00 EAT.
      expect(isMarketOpen(DateTime.utc(2026, 12, 9, 6, 0)), isTrue);
      expect(isMarketOpen(DateTime.utc(2026, 12, 9, 5, 59)), isFalse);
      expect(isMarketOpen(DateTime.utc(2026, 12, 9, 11, 59)), isTrue);
      expect(isMarketOpen(DateTime.utc(2026, 12, 9, 12, 0)), isFalse);
      // Saturday and Sunday are closed
      expect(isMarketOpen(DateTime.utc(2026, 12, 13, 8, 0)), isFalse); // Sun
      expect(isMarketOpen(DateTime.utc(2026, 12, 12, 8, 0)), isFalse); // Sat
      expect(isMarketOpen(DateTime.utc(2026, 12, 10, 8, 0)), isTrue); // Thu
    });
  });

  group('database cache', () {
    test('replaces the cached book with the parsed feed', () async {
      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await db.replaceTickers(NseFeedPayload.parse(_feed).quotes);

      final rows = await db.tickers();
      expect(rows, hasLength(2));
      final scom = rows.firstWhere((r) => r.symbol == 'SCOM');
      expect(scom.price, 100.5);
      expect(scom.change, 1.5);
      expect(scom.changePercent, 1.52);
      expect(scom.volume, 1250000);
      expect(scom.dividendYield, 4.2);
      expect(scom.updatedAt.toUtc(), DateTime.utc(2026, 12, 9, 9, 29));
      expect(rows.map((r) => r.symbol).toList(), ['EABL', 'SCOM']);
    });

    test('a later feed replaces instead of appending', () async {
      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await db.replaceTickers(NseFeedPayload.parse(_feed).quotes);
      await db.replaceTickers(
        NseFeedPayload.parse(
          '[{"symbol":"SCOM","price":101,"change":1,"changePercent":1,'
          '"dividendYield":4}]',
        ).quotes,
      );

      final rows = await db.tickers();
      expect(rows, hasLength(1));
      expect(rows.single.symbol, 'SCOM');
      expect(rows.single.price, 101);
    });
  });

  group('NseMarketScreen', () {
    testWidgets('caches a successful fetch and shows the quotes',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: NseMarketScreen(
            db: db,
            fetcher: (uri, apiKey) async => _feed,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Safaricom'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);
      expect(find.textContaining('OFFLINE'), findsNothing);

      final rows = await db.tickers();
      expect(rows, hasLength(2));
      expect(rows.map((r) => r.symbol).toSet(), {'SCOM', 'EABL'});
      expect(rows.first.price, 95); // sorted by symbol

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('shows cached quotes and an offline banner when the feed fails',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await db.replaceTickers(NseFeedPayload.parse(_feed).quotes);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: NseMarketScreen(
            db: db,
            fetcher: (uri, apiKey) async =>
                throw StateError('NSE feed responded 503'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('OFFLINE'), findsWidgets);
      expect(find.text('Safaricom'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);
      expect(find.textContaining('Showing the last cached quotes'),
          findsOneWidget);

      // The failed refresh did not wipe the cache.
      expect(await db.tickers(), hasLength(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('shows a placeholder until the first fetch completes',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final completer = Completer<String>();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: NseMarketScreen(
            db: db,
            fetcher: (uri, apiKey) => completer.future,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('LOADING'), findsOneWidget);
      expect(find.text('Waiting for quotes'), findsOneWidget);
      expect(await db.tickers(), isEmpty);

      completer.complete(_feed);
      await tester.pumpAndSettle();

      expect(find.text('Safaricom'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('saves a configured feed URL and polls it', (tester) async {
      final db = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final used = <String>[];
      var calls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: NseMarketScreen(
            db: db,
            pollInterval: const Duration(seconds: 1),
            fetcher: (uri, _) async {
              calls += 1;
              used.add(uri.toString());
              return _feed;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);

      await tester.enterText(
          find.byType(TextField).first, 'https://feed.test/quotes');
      await tester.ensureVisible(find.text('Save & refresh'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save & refresh'));
      await tester.pumpAndSettle();

      expect(used.last, 'https://feed.test/quotes');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(kNseFeedUrlKey), 'https://feed.test/quotes');

      // The configured URL is polled again on the next tick.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(calls, greaterThan(1));
      expect(used.last, 'https://feed.test/quotes');
      expect(await db.tickers(), hasLength(2));

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}

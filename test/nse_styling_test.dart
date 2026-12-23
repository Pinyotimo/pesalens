import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/more/nse_market_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wednesday 2026-12-09: 09:35 UTC is 12:35 EAT (open), 13:30 UTC is
/// 16:30 EAT (closed).
final _open = DateTime.utc(2026, 12, 9, 9, 35);
final _closed = DateTime.utc(2026, 12, 9, 13, 30);

Map<String, Object?> _quote({
  required String symbol,
  required String name,
  required double price,
  required double change,
  required double changePercent,
  required DateTime at,
  int? volume = 1000,
  double dividendYield = 3,
}) =>
    {
      'symbol': symbol,
      'name': name,
      'price': price,
      'change': change,
      'changePercent': changePercent,
      if (volume != null) 'volume': volume,
      'dividendYield': dividendYield,
      'updatedAt': at.toUtc().toIso8601String(),
    };

List<Map<String, Object?>> _defaultQuotes(DateTime at) => [
      _quote(
        symbol: 'SCOM',
        name: 'Safaricom',
        price: 100.5,
        change: 1.5,
        changePercent: 1.52,
        at: at.subtract(const Duration(minutes: 1)),
        volume: 1250000,
        dividendYield: 4.2,
      ),
      _quote(
        symbol: 'EABL',
        name: 'East Africa Breweries',
        price: 95,
        change: -1.25,
        changePercent: -1.3,
        at: at.subtract(const Duration(minutes: 1)),
        volume: 80000,
        dividendYield: 3.1,
      ),
    ];

String _feed({
  required String source,
  required DateTime updatedAt,
  List<Map<String, Object?>>? quotes,
}) =>
    jsonEncode({
      'source': source,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'quotes': quotes ?? _defaultQuotes(updatedAt),
    });

Future<void> _pump(
  WidgetTester tester, {
  required AppDb db,
  String body = '',
  required DateTime clock,
  Brightness brightness = Brightness.light,
  double scale = 1.0,
  Size size = const Size(430, 2400),
  NseQuoteFetcher? fetcher,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(() => tester.platformDispatcher.textScaleFactorTestValue = 1.0);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode:
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      home: NseMarketScreen(
        db: db,
        clock: () => clock,
        fetcher: fetcher ?? (uri, apiKey) async => body,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<AppDb> _newDb() async {
  final db = AppDb.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('NSE quote list', () {
    testWidgets('populated light shows signed moves, arrows and provenance',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _open,
        body: _feed(source: 'live', updatedAt: _open),
      );

      expect(find.text('Safaricom'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);
      // The move is text, not colour alone: signed value plus percentage.
      expect(find.textContaining('+1.50 (+1.52%)'), findsOneWidget);
      expect(find.textContaining('-1.25 (-1.30%)'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsWidgets);
      expect(find.byIcon(Icons.arrow_downward_rounded), findsWidgets);

      // Provenance: live state, market open, delayed/informational label.
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('OPEN'), findsOneWidget);
      expect(find.text('Delayed, informational'), findsOneWidget);
      expect(find.textContaining('Updated '), findsWidgets);

      expect(tester.takeException(), isNull);
      expect(await db.tickers(), hasLength(2));
    });

    testWidgets('populated dark keeps values and provenance readable',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _open,
        brightness: Brightness.dark,
        body: _feed(source: 'live', updatedAt: _open),
      );

      expect(find.textContaining('KSh 100.50'), findsWidgets);
      expect(find.textContaining('+1.50 (+1.52%)'), findsOneWidget);
      expect(find.text('Delayed, informational'), findsOneWidget);
      expect(find.text('OPEN'), findsOneWidget);
      expect(find.text('LIVE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('market closed shows CLOSED and the next open time',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _closed,
        body: _feed(source: 'live', updatedAt: _closed),
      );

      expect(find.text('Market is closed'), findsOneWidget);
      expect(find.text('CLOSED'), findsOneWidget);
      expect(find.text('Reopens 09:00 EAT'), findsOneWidget);
      expect(find.text('LIVE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stale feed shows STALE with quotes and Retry recovers',
        (tester) async {
      final db = await _newDb();
      var body = _feed(
        source: 'live',
        updatedAt: _open.subtract(const Duration(minutes: 30)),
      );

      // The fetcher reads `body` on every call, so reassigning it below changes
      // what Retry receives.
      await _pump(tester,
          db: db, clock: _open, fetcher: (uri, apiKey) async => body);

      expect(find.text('STALE'), findsOneWidget);
      expect(find.text('Safaricom'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);
      expect(find.textContaining('Stale —'), findsOneWidget);

      body = _feed(source: 'live', updatedAt: _open);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('STALE'), findsNothing);
      expect(find.textContaining('Stale —'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('offline with cache shows OFFLINE and Retry restores quotes',
        (tester) async {
      final db = await _newDb();
      await db.replaceTickers(
        NseFeedPayload.parse(
          _feed(
            source: 'live',
            updatedAt: _open.subtract(const Duration(minutes: 5)),
          ),
        ).quotes,
      );

      var attempts = 0;
      await _pump(
        tester,
        db: db,
        clock: _open,
        fetcher: (uri, apiKey) async {
          attempts += 1;
          if (attempts == 1) throw StateError('NSE feed responded 503');
          return _feed(source: 'live', updatedAt: _open);
        },
      );

      expect(find.text('OFFLINE'), findsOneWidget);
      expect(find.text('Safaricom'), findsWidgets);
      expect(find.textContaining('Showing the last cached quotes'),
          findsOneWidget);
      expect(find.text('Retry'), findsWidgets);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('OFFLINE'), findsNothing);
      expect(attempts, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'offline with no cache offers Check feed settings and focuses it',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _open,
        fetcher: (uri, apiKey) async =>
            throw StateError('NSE feed responded 503'),
      );

      expect(find.text('OFFLINE'), findsOneWidget);
      expect(find.text('No cached quotes'), findsOneWidget);
      expect(find.text('Check feed settings'), findsWidgets);

      // The empty state and the settings card can both offer this action.
      await tester
          .tap(find.widgetWithText(FilledButton, 'Check feed settings').first);
      await tester.pumpAndSettle();

      final urlField = tester.widget<TextField>(find.byType(TextField).first);
      expect(urlField.focusNode?.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an empty feed is reported as offline with a next action',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _open,
        body: jsonEncode({
          'source': 'live',
          'updatedAt': _open.toUtc().toIso8601String(),
          'quotes': <Map<String, Object?>>[],
        }),
      );

      expect(find.text('OFFLINE'), findsOneWidget);
      expect(find.text('No cached quotes'), findsOneWidget);
      expect(find.textContaining('Feed returned no quotes'), findsOneWidget);
      expect(find.text('Check feed settings'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sandbox feed keeps the sandbox provenance pill',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _open,
        body: _feed(source: 'mystocks-sandbox', updatedAt: _open),
      );

      expect(find.text('Sandbox data'), findsOneWidget);
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('Safaricom'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);
      expect(find.text('OFFLINE'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('large text', () {
    testWidgets('populated 2x text on a small phone lays out without overflow',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _open,
        scale: 2.0,
        size: const Size(320, 6000),
        body: _feed(source: 'live', updatedAt: _open),
      );

      expect(find.text('SCOM'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);
      expect(find.text('Delayed, informational'), findsOneWidget);
      expect(find.text('OPEN'), findsOneWidget);
      expect(find.text('LIVE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'stale 2x dark text on a small phone keeps the action reachable',
        (tester) async {
      final db = await _newDb();
      await _pump(
        tester,
        db: db,
        clock: _open,
        brightness: Brightness.dark,
        scale: 2.0,
        size: const Size(320, 6000),
        body: _feed(
          source: 'live',
          updatedAt: _open.subtract(const Duration(minutes: 30)),
        ),
      );

      expect(find.text('STALE'), findsOneWidget);
      expect(find.text('Retry'), findsWidgets);
      expect(find.textContaining('KSh 100.50'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}

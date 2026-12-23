import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/ai/ai_insights_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppDb> _db() async {
  final db = AppDb.forTesting(NativeDatabase.memory());
  Future<void> add(String code, double amount, DateTime at) =>
      db.addTransaction(
        MpesaTransaction(
          code: code,
          type: TxType.till,
          amount: amount,
          counterparty: 'SHOP $code',
          timestamp: at,
          raw: 'raw $code',
        ),
        'Groceries',
        at,
      );
  await add('NOV', 700, DateTime(2026, 11, 20));
  for (var i = 0; i < 90; i++) {
    await add('D$i', 100.0 + i, DateTime(2026, 12, 3));
  }
  return db;
}

Future<void> _pump(WidgetTester tester, AppDb db, http.Client client,
    {Size size = const Size(1200, 2600)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: AiInsightsScreen(
        db: db, httpClient: client, now: DateTime(2026, 12, 15)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({
        'ai_proxy_secret': 'test-secret',
        'ai_insights_opt_in': true,
      }));

  testWidgets('summarises the chosen period on device and moves between them',
      (tester) async {
    final client = MockClient((_) async => fail('nothing may be sent'));
    final db = await _db();
    addTearDown(db.close);
    await _pump(tester, db, client);

    expect(find.textContaining('across 90 transactions'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.textContaining('across 1 transactions'), findsOneWidget);

    await tester.tap(find.text('Daily'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('No transactions in this period'), findsOneWidget);
    expect(find.text('Get AI summary'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('previews, sends a capped period request and shows the reply',
      (tester) async {
    Map<String, dynamic>? sent;
    final client = MockClient((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      expect(request.url.path, '/insights');
      return http.Response(jsonEncode({'summary': 'AI period text'}), 200);
    });
    final db = await _db();
    addTearDown(db.close);
    await _pump(tester, db, client);

    await tester.tap(find.text('Get AI summary'));
    await tester.pumpAndSettle();
    expect(find.text('What is sent to AI'), findsOneWidget);
    expect(sent, isNull);
    await tester.tap(find.text('Send to AI'));
    await tester.pumpAndSettle();

    expect(find.text('AI period text'), findsOneWidget);
    expect((sent!['totals'] as Map)['transactions'], 90);
    expect((sent!['previousTotals'] as Map)['expenses'], 700);
    expect(sent!['transactions'], hasLength(80));
    expect((sent!['period'] as Map)['from'], '2026-12-01');
    expect((sent!['period'] as Map)['to'], '2026-12-31');
    expect(jsonEncode(sent), isNot(contains('raw D1')));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the preview opens on a narrow phone', (tester) async {
    final errors = <String>[];
    final original = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d.toString());
    final client = MockClient((_) async => http.Response('{}', 500));
    final db = await _db();
    addTearDown(db.close);
    await _pump(tester, db, client, size: const Size(360, 800));
    await tester.ensureVisible(find.text('Get AI summary'));
    await tester.pumpAndSettle();
    errors.clear();
    await tester.tap(find.text('Get AI summary'));
    await tester.pumpAndSettle();
    final opened = find.text('Send to AI').evaluate().length;
    FlutterError.onError = original;
    expect(errors.map((e) => e.substring(0, e.length.clamp(0, 900))), isEmpty);
    expect(opened, 1);
    await tester.pumpWidget(const SizedBox());
  });
}

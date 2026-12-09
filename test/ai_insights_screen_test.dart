import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/ai/ai_insights_screen.dart';
import 'package:mpesa_planner/features/ai/insight_preview_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 15, 12);

class _Sent {
  _Sent(this.url, this.headers, this.body);

  final String url;
  final Map<String, String> headers;
  final String body;
}

class _FakeClient extends http.BaseClient {
  _FakeClient(this._handler);

  final Future<http.Response> Function(
    Map<String, dynamic> payload,
    Map<String, String> headers,
  ) _handler;

  final List<_Sent> sent = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request is http.Request ? request.body : '';
    final payload = jsonDecode(body) as Map<String, dynamic>;
    sent.add(_Sent(request.url.toString(), request.headers, body));
    final response = await _handler(payload, request.headers);
    final bytes = utf8.encode(response.body);
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      contentLength: bytes.length,
      request: request,
      headers: response.headers,
    );
  }

  @override
  void close() {}
}

Future<AppDb> _dbWithSeed() async {
  final db = AppDb.forTesting(NativeDatabase.memory());

  Future<void> add(
    String code,
    TxType type,
    double amount,
    String? counterparty,
    String category,
    DateTime at, {
    double fee = 0,
  }) {
    return db.addTransaction(
      MpesaTransaction(
        code: code,
        type: type,
        amount: amount,
        fee: fee,
        counterparty: counterparty,
        timestamp: at,
        raw: 'raw $code',
      ),
      category,
      at,
    );
  }

  await add('INC1', TxType.received, 5000, 'EMPLOYER', 'Income',
      DateTime(2026, 12, 1));
  await add(
      'T1', TxType.till, 100, 'SUPERSHOP', 'Groceries', DateTime(2026, 12, 2));
  await add(
      'T2', TxType.till, 110, 'SUPERSHOP', 'Groceries', DateTime(2026, 12, 3));
  await add(
      'T3', TxType.till, 120, 'SUPERSHOP', 'Groceries', DateTime(2026, 12, 4));
  await add('T4', TxType.till, 5000, 'SUPERSHOP', 'Groceries',
      DateTime(2026, 12, 10));
  await add('T5', TxType.paybill, 200, 'BETPLACE', 'Transport',
      DateTime(2026, 12, 12),
      fee: 100);
  await db.setBudget('Groceries', 1000);
  return db;
}

Future<AppDb> _dbSimple() async {
  final db = AppDb.forTesting(NativeDatabase.memory());
  await db.addTransaction(
    MpesaTransaction(
      code: 'S1',
      type: TxType.received,
      amount: 3000,
      counterparty: 'EMPLOYER',
      timestamp: DateTime(2026, 12, 2),
      raw: 'raw S1',
    ),
    'Income',
    DateTime(2026, 12, 2),
  );
  await db.addTransaction(
    MpesaTransaction(
      code: 'S2',
      type: TxType.till,
      amount: 400,
      counterparty: 'KPLC',
      timestamp: DateTime(2026, 12, 3),
      raw: 'raw S2',
    ),
    'Utilities',
    DateTime(2026, 12, 3),
  );
  return db;
}

Future<void> _pump(
  WidgetTester tester,
  AppDb db,
  http.Client client, {
  DateTime? now,
}) async {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: AiInsightsScreen(db: db, httpClient: client, now: now ?? _now),
    ),
  );
  await tester.pump();
  await tester.pumpAndSettle();
}

Future<void> _enable(WidgetTester tester) async {
  await tester.tap(find.text('Enable AI insights'));
  await tester.pumpAndSettle();
  expect(find.text('Turn on AI insights?'), findsOneWidget);
  await tester.tap(find.text('Turn on AI insights'));
  await tester.pumpAndSettle();
}

Future<Map<String, dynamic>> _reactions() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('ai_insights_reactions');
  return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({
        'ai_proxy_secret': 'test-secret',
      }));
  tearDown(() => SharedPreferences.setMockInitialValues({}));

  test('AiInsightsScreen is constructible with no arguments', () {
    const screen = AiInsightsScreen();
    expect(screen, isA<AiInsightsScreen>());
  });

  testWidgets('shows local insights with AI off and never contacts the proxy',
      (tester) async {
    final client = _FakeClient(
      (payload, headers) async => http.Response('{}', 500),
    );
    final db = await _dbWithSeed();
    addTearDown(db.close);

    await _pump(tester, db, client);

    expect(
        find.textContaining('Local insights · AI wording off'), findsOneWidget);
    expect(find.text('December 2026 at a glance'), findsOneWidget);
    expect(find.textContaining('Unusual payment to SUPERSHOP'), findsOneWidget);
    expect(client.sent, isEmpty);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('declining consent keeps AI off and sends nothing',
      (tester) async {
    final client = _FakeClient(
      (payload, headers) async => http.Response('{}', 500),
    );
    final db = await _dbWithSeed();
    addTearDown(db.close);

    await _pump(tester, db, client);
    await tester.tap(find.text('Enable AI insights'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.textContaining('AI wording off'), findsOneWidget);
    expect(client.sent, isEmpty);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('opts in, previews the exact payload, sends and labels AI text',
      (tester) async {
    final client = _FakeClient((payload, headers) async {
      final ids =
          (payload['insights'] as List).map((e) => e['id'] as String).toList();
      return http.Response(
        jsonEncode({
          'summary': 'AI monthly summary',
          'wording': {
            for (final id in ids) id: 'AI text for $id',
          },
        }),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });
    final db = await _dbWithSeed();
    addTearDown(db.close);

    await _pump(tester, db, client);
    await _enable(tester);

    expect(find.textContaining('AI wording opt-in'), findsOneWidget);

    await tester.tap(find.text('Ask AI to rewrite'));
    await tester.pumpAndSettle();

    expect(find.text('What is sent to AI'), findsOneWidget);
    final dialog =
        tester.widget<InsightPreviewDialog>(find.byType(InsightPreviewDialog));
    final shown =
        tester.widget<SelectableText>(find.byType(SelectableText)).data;

    // The preview shows the exact map that is sent.
    expect(jsonDecode(shown!), equals(dialog.payload));
    expect(shown, contains('"counterparty"'));
    expect(shown, contains('"bucket"'));
    expect(shown, isNot(contains('"code":')));
    expect(shown, isNot(contains('"balance":')));
    expect((dialog.payload['totals'] as Map)['transactions'], 6);

    await tester.tap(find.text('Send to AI'));
    await tester.pumpAndSettle();

    expect(client.sent, hasLength(1));
    expect(client.sent.single.url, endsWith('/insights'));
    expect(client.sent.single.headers['x-ai-key']!, 'test-secret');
    expect(jsonDecode(client.sent.single.body), dialog.payload);

    expect(find.text('AI monthly summary'), findsOneWidget);
    expect(find.textContaining('AI text for'), findsNWidgets(3));
    expect(find.text('AI-generated wording'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offline AI failure keeps local insights and shows degradation',
      (tester) async {
    final client = _FakeClient(
      (payload, headers) async => throw Exception('Connection refused'),
    );
    final db = await _dbWithSeed();
    addTearDown(db.close);

    await _pump(tester, db, client);
    await _enable(tester);

    await tester.tap(find.text('Ask AI to rewrite'));
    await tester.pumpAndSettle();
    expect(find.text('What is sent to AI'), findsOneWidget);

    await tester.tap(find.text('Send to AI'));
    await tester.pumpAndSettle();

    expect(find.textContaining('AI wording is unavailable'), findsOneWidget);
    expect(find.textContaining('Local insights are unchanged'), findsOneWidget);
    expect(find.textContaining('Unusual payment to SUPERSHOP'), findsOneWidget);
    expect(find.text('AI-generated wording'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cancelling the preview sends nothing', (tester) async {
    final client = _FakeClient(
      (payload, headers) async => http.Response('{}', 500),
    );
    final db = await _dbWithSeed();
    addTearDown(db.close);

    await _pump(tester, db, client);
    await _enable(tester);

    await tester.tap(find.text('Ask AI to rewrite'));
    await tester.pumpAndSettle();
    expect(find.text('What is sent to AI'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(client.sent, isEmpty);
    expect(find.textContaining('AI wording opt-in'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dismissing an insight persists it and Undo restores it',
      (tester) async {
    final client = _FakeClient(
      (payload, headers) async => http.Response('{}', 500),
    );
    final db = await _dbSimple();
    addTearDown(db.close);

    await _pump(tester, db, client);
    expect(find.text('December 2026 at a glance'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss insight').first);
    await tester.pumpAndSettle();

    expect(find.text('December 2026 at a glance'), findsNothing);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026 at a glance'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('thumbs persist and toggle', (tester) async {
    final client = _FakeClient(
      (payload, headers) async => http.Response('{}', 500),
    );
    final db = await _dbSimple();
    addTearDown(db.close);

    await _pump(tester, db, client);

    await tester.tap(find.byTooltip('Helpful'));
    await tester.pumpAndSettle();
    await tester.pump();
    expect((await _reactions()).values, ['up']);

    await tester.tap(find.byTooltip('Not helpful'));
    await tester.pumpAndSettle();
    await tester.pump();
    expect((await _reactions()).values, ['down']);

    await tester.tap(find.byTooltip('Helpful'));
    await tester.pumpAndSettle();
    await tester.pump();
    expect((await _reactions()).values, ['up']);

    // Clicking the active reaction clears it.
    await tester.tap(find.byTooltip('Helpful'));
    await tester.pumpAndSettle();
    await tester.pump();
    expect(await _reactions(), isEmpty);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('restores opt-in and reactions from preferences on load',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'ai_insights_opt_in': true,
      'ai_proxy_secret': 'test-secret',
      'ai_insights_reactions': '{"summary:2026-12":"up"}',
    });
    final client = _FakeClient(
      (payload, headers) async => http.Response('{}', 500),
    );
    final db = await _dbSimple();
    addTearDown(db.close);

    await _pump(tester, db, client);

    expect(find.textContaining('AI wording opt-in'), findsOneWidget);
    expect(find.text('Ask AI to rewrite'), findsOneWidget);
    // The summary id is stable: 'summary:2026-12'.
    expect(find.byTooltip('Helpful'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}

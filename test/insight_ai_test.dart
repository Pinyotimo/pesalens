import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/ai/insight_ai.dart';
import 'package:mpesa_planner/features/ai/insight_ai_apply.dart';
import 'package:mpesa_planner/features/ai/insight_models.dart';
import 'package:mpesa_planner/features/ai/insight_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 15, 12);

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

class _Sent {
  _Sent(this.url, this.headers, this.body);

  final String url;
  final Map<String, String> headers;
  final String body;
}

Future<AppDb> _dbWithRows() async {
  final db = AppDb.forTesting(NativeDatabase.memory());
  Future<void> add(
    String code,
    TxType type,
    double amount,
    String? counterparty,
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
      type == TxType.received ? 'Income' : 'Expenses',
      at,
    );
  }

  await add('I1', TxType.received, 5000, 'EMPLOYER', DateTime(2026, 12, 1));
  await add('E1', TxType.till, 1200, 'SUPERSHOP', DateTime(2026, 12, 2),
      fee: 30);
  await add('E2', TxType.till, 200, 'UBER', DateTime(2026, 12, 3));
  return db;
}

void main() {
  group('InsightAiClient.insightsEndpoint', () {
    test('maps the existing /categorize URL to /insights', () {
      expect(
        InsightAiClient.insightsEndpoint('http://10.0.2.2:3000/categorize'),
        'http://10.0.2.2:3000/insights',
      );
    });

    test('maps a custom path base to /insights', () {
      expect(
        InsightAiClient.insightsEndpoint('http://host:3000/v1/chat'),
        'http://host:3000/v1/insights',
      );
      expect(
        InsightAiClient.insightsEndpoint('http://host:3000/'),
        'http://host:3000/insights',
      );
    });
  });

  group('InsightAiPayload.build', () {
    late AppDb db;

    setUp(() async {
      db = await _dbWithRows();
    });
    tearDown(() => db.close());

    test('sends month totals and minimal transaction fields only', () async {
      final rows = await db.between(
        DateTime(2026, 12, 1),
        DateTime(2027, 1, 1),
      );
      final payload = InsightAiPayload.build(
        now: _now,
        rows: rows,
        insights: [
          Insight(
            id: 'summary:test',
            kind: InsightKind.summary,
            title: 'Summary',
            body: 'local',
            amount: 1400,
            date: _now,
          ),
        ],
      );

      final map = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
      expect(map['app'], 'Pesa Planner');
      expect(map['month'], '2026-12');
      expect(map['locale'], 'en-KE');
      expect(map['currency'], 'KES');
      expect(map['totals']['income'], 5000);
      expect(map['totals']['expenses'], 1400);
      expect(map['totals']['fees'], 30);
      expect(map['totals']['transactions'], 3);

      final transactions = map['transactions'] as List;
      expect(transactions, hasLength(3));
      // Newest first.
      expect(transactions.first['date'], '2026-12-03');
      final first = transactions.first as Map<String, dynamic>;
      expect(first.keys.toSet(), {
        'date',
        'type',
        'amount',
        'fee',
        'counterparty',
        'category',
        'bucket',
      });
      expect(first['counterparty'], 'UBER');
      expect(first['amount'], 200);
      expect(first['fee'], 0);
      expect(first.keys.toSet(), isNot(contains('code')));

      final insight = map['insights']!.single as Map<String, dynamic>;
      expect(insight['id'], 'summary:test');
      expect(insight['kind'], 'summary');
      expect(
          insight.keys.toSet(), {'id', 'kind', 'title', 'amount', 'category'});
      expect(insight.keys.toSet(), isNot(contains('body')));
      expect(insight.keys.toSet(), isNot(contains('detail')));
    });

    test('excludes previous months and non-month buckets from totals',
        () async {
      final rows = await db.between(
        DateTime(2026, 11, 1),
        DateTime(2026, 12, 31),
      );
      final payload = InsightAiPayload.build(
        now: _now,
        rows: rows,
        insights: const [],
      );
      final map = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;

      expect(map['totals']['transactions'], 3);
      expect(map['transactions'], hasLength(3));
    });
  });

  group('InsightAiResponse.parse', () {
    test('treats a plain string as the summary', () {
      final response = InsightAiResponse.parse('Plain monthly summary');
      expect(response.summary, 'Plain monthly summary');
      expect(response.wording, isEmpty);
    });

    test('reads a summary and per-id wording map', () {
      final response = InsightAiResponse.parse(jsonEncode({
        'summary': 'AI summary',
        'wording': {'unusual:U1': 'AI body'},
      }));

      expect(response.summary, 'AI summary');
      expect(response.wording, {'unusual:U1': 'AI body'});
    });

    test('accepts a bare id-keyed wording map', () {
      final response = InsightAiResponse.parse(
        jsonEncode({'unusual:U1': 'AI body'}),
      );

      expect(response.summary, isNull);
      expect(response.wording, {'unusual:U1': 'AI body'});
    });

    test('throws on empty or unusable responses', () {
      expect(
        () => InsightAiResponse.parse(''),
        throwsA(isA<InsightAiException>()),
      );
      expect(
        () => InsightAiResponse.parse(jsonEncode({'count': 3})),
        throwsA(isA<InsightAiException>()),
      );
    });
  });

  group('applyAiRewrites', () {
    final local = [
      Insight(
        id: 'summary:test',
        kind: InsightKind.summary,
        title: 'Summary',
        body: 'local summary',
        amount: 1400,
        date: _now,
      ),
      Insight(
        id: 'unusual:U1',
        kind: InsightKind.unusualTransaction,
        title: 'Unusual payment',
        body: 'local body',
        amount: 5000,
        date: _now,
        tone: InsightTone.warning,
      ),
    ];

    test('rewrites the summary and targeted ids, leaving the rest local', () {
      final response = InsightAiResponse(
        summary: 'AI summary',
        wording: const {'unusual:U1': 'AI body'},
        raw: '',
      );

      final rewritten = applyAiRewrites(local, response);

      expect(rewritten, hasLength(2));
      expect(rewritten[0].body, 'AI summary');
      expect(rewritten[0].aiGenerated, isTrue);
      expect(rewritten[1].body, 'AI body');
      expect(rewritten[1].aiGenerated, isTrue);
      expect(rewritten[1].tone, InsightTone.warning);
      expect(rewritten[1].id, 'unusual:U1');
    });

    test('keeps insights without wording local and marks nothing AI', () {
      final response =
          InsightAiResponse(wording: const {'other:id': 'AI body'}, raw: '');

      final rewritten = applyAiRewrites(local, response);

      expect(rewritten[0].body, 'local summary');
      expect(rewritten[0].aiGenerated, isFalse);
      expect(rewritten[1].body, 'local body');
      expect(rewritten[1].aiGenerated, isFalse);
      expect(hasAiGenerated(rewritten), isFalse);
    });

    test('an empty summary does not rewrite the summary insight', () {
      final response = InsightAiResponse(summary: '   ', raw: '');

      final rewritten = applyAiRewrites(local, response);

      expect(rewritten[0].body, 'local summary');
      expect(rewritten[0].aiGenerated, isFalse);
    });
  });

  group('InsightAiClient', () {
    test('sends the payload with the x-ai-key header to /insights', () async {
      final client = _FakeClient(
        (payload, headers) async => http.Response(
          jsonEncode({'summary': 'ok', 'wording': const {}}),
          200,
          headers: const {'content-type': 'application/json'},
        ),
      );
      final ai = InsightAiClient(
        endpoint: 'http://host/insights',
        apiKey: 'secret',
        client: client,
      );

      final response = await ai.send({'hello': 'world'});

      expect(response.summary, 'ok');
      expect(client.sent, hasLength(1));
      expect(client.sent.single.url, 'http://host/insights');
      expect(client.sent.single.headers['x-ai-key']!, 'secret');
      expect(client.sent.single.body, jsonEncode({'hello': 'world'}));
      ai.close();
    });

    test('maps HTTP errors to InsightAiException with a local-fallback hint',
        () async {
      final client = _FakeClient(
        (payload, headers) async => http.Response(
          jsonEncode({'error': 'provider down'}),
          503,
        ),
      );
      final ai = InsightAiClient(
        endpoint: 'http://host/insights',
        client: client,
      );

      await expectLater(
        ai.send(const {}),
        throwsA(
          isA<InsightAiException>().having(
            (e) => e.statusCode,
            'statusCode',
            503,
          ),
        ),
      );
      ai.close();
    });

    test('maps network failures to InsightAiException', () async {
      final client = _FakeClient(
        (payload, headers) async => throw Exception('Connection refused'),
      );
      final ai = InsightAiClient(
        endpoint: 'http://host/insights',
        client: client,
      );

      await expectLater(
        ai.send(const {}),
        throwsA(
          isA<InsightAiException>().having(
            (e) => e.message,
            'message',
            contains('Could not reach the AI proxy'),
          ),
        ),
      );
      ai.close();
    });
  });

  group('InsightStore', () {
    tearDown(() => SharedPreferences.setMockInitialValues({}));

    test('opt-in defaults to false and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await InsightStore.open();
      expect(store.optIn, isFalse);

      await store.setOptIn(true);
      expect(store.optIn, isTrue);
    });

    test('dismissals persist and undo removes them', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await InsightStore.open();

      await store.dismiss('summary:1');
      expect(store.dismissed, {'summary:1'});

      await store.undismiss('summary:1');
      expect(store.dismissed, isEmpty);
    });

    test('reactions upsert and clear', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await InsightStore.open();

      await store.setReaction('summary:1', 'up');
      expect(store.reactions, {'summary:1': 'up'});

      await store.setReaction('summary:1', 'down');
      expect(store.reactions, {'summary:1': 'down'});

      await store.setReaction('summary:1', null);
      expect(store.reactions, isEmpty);
    });

    test('corrupt persisted values are ignored instead of throwing', () async {
      SharedPreferences.setMockInitialValues({
        'ai_insights_dismissed': '{not json',
        'ai_insights_reactions': '[]',
      });
      final store = await InsightStore.open();

      expect(store.dismissed, isEmpty);
      expect(store.reactions, isEmpty);
    });
  });
}

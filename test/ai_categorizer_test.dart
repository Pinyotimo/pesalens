import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/categorize/llm_categorizer.dart';
import 'package:shared_preferences/shared_preferences.dart';

TxRow uncategorized(String counterparty, String code) => TxRow(
      code: code,
      type: 'till',
      amount: 100,
      fee: 0,
      timestamp: DateTime(2026, 12, 10, 12),
      category: 'Uncategorized',
      categoryLocked: false,
      source: 'mpesa',
      bucket: 'expense',
      raw: '',
      counterparty: counterparty,
    );

void main() {
  late AppDb db;

  setUp(() {
    db = AppDb.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() => db.close());

  test('sends the shared secret as x-ai-key and applies the mapping', () async {
    await db.into(db.transactions).insert(uncategorized('Safaricom', 'TX1'));

    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({'Safaricom': 'Transport'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final categorizer = LlmCategorizer(
      db,
      endpoint: 'http://localhost/categorize',
      apiKey: 'test-secret',
      client: client,
    );

    final applied = await categorizer.run();

    expect(applied, 1);
    expect(requests, hasLength(1));
    expect(requests.single.headers['x-ai-key'], 'test-secret');
    final payload = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(payload.keys, ['payees', 'categories']);
    expect(payload['payees'], ['Safaricom']);
    expect(payload['categories'], isA<List<dynamic>>());

    final rows = await db.select(db.transactions).get();
    expect(rows.single.category, 'Transport');
  });

  test('falls back to the persisted secret when apiKey is not supplied',
      () async {
    await db.into(db.transactions).insert(uncategorized('Nabeonko', 'TX2'));
    SharedPreferences.setMockInitialValues(
        {'ai_proxy_secret': 'persisted-secret'});

    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({'Nabeonko': 'Personal Transfers'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final categorizer = LlmCategorizer(
      db,
      endpoint: 'http://localhost/categorize',
      client: client,
    );

    await categorizer.run();

    expect(requests.single.headers['x-ai-key'], 'persisted-secret');
  });

  test('surfaces a 401 JSON error with the secret troubleshooting hint',
      () async {
    await db.into(db.transactions).insert(uncategorized('Safaricom', 'TX3'));
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({'error': 'unauthorized: missing or invalid x-ai-key'}),
        401,
        headers: {'content-type': 'application/json'},
      ),
    );

    final categorizer = LlmCategorizer(
      db,
      endpoint: 'http://localhost/categorize',
      apiKey: 'wrong-secret',
      client: client,
    );

    await expectLater(
      categorizer.run(),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains('AI proxy 401'), contains('AI_PROXY_SECRET')),
        ),
      ),
    );
  });

  test('does nothing when there are no uncategorised payees', () async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      return http.Response('{}', 200);
    });

    final categorizer = LlmCategorizer(
      db,
      endpoint: 'http://localhost/categorize',
      apiKey: 'test-secret',
      client: client,
    );

    expect(await categorizer.run(), 0);
    expect(calls, isEmpty);
  });
}

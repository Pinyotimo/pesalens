import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/backup/periodic_backup_service.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart' as m;
import 'package:mpesa_planner/core/notifications/notification_models.dart';
import 'package:mpesa_planner/core/notifications/notification_preferences.dart';
import 'package:mpesa_planner/core/notifications/notification_planner.dart';
import 'package:mpesa_planner/core/notifications/notification_service.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notifications_test_support.dart';

final DateTime _now = DateTime(2026, 12, 10, 10, 0);

NseWatchItem _ticker(
  String symbol,
  double changePercent, {
  DateTime? updatedAt,
  double dividendYield = 0,
}) {
  return NseWatchItem(
    symbol: symbol,
    name: 'Company $symbol',
    price: 100,
    changePercent: changePercent,
    dividendYield: dividendYield,
    updatedAt: updatedAt ?? _now.subtract(const Duration(hours: 1)),
  );
}

Future<AppDb> _dbWithBudgets() async {
  final db = AppDb.forTesting(NativeDatabase.memory());
  await db.setBudget('Groceries', 1000);
  await db.setBudget('Transport', 500);
  await db.addTransaction(
    m.MpesaTransaction(
      code: 'G1',
      type: m.TxType.sent,
      amount: 900,
      timestamp: _now,
      raw: 'Groceries 900',
    ),
    'Groceries',
    _now,
  );
  await db.addTransaction(
    m.MpesaTransaction(
      code: 'T1',
      type: m.TxType.sent,
      amount: 500,
      timestamp: _now,
      raw: 'Transport 500',
    ),
    'Transport',
    _now,
  );
  return db;
}

void main() {
  group('NotificationPlanner.nseAlerts', () {
    test('fires at exactly 5%, skips below, and ignores stale quotes', () {
      final alerts = NotificationPlanner.nseAlerts(<NseWatchItem>[
        _ticker('EQTY', 5.0),
        _ticker('KCB', 4.999),
        _ticker('UCA', 10, updatedAt: _now.subtract(const Duration(hours: 27))),
        _ticker('SCOM', 0, dividendYield: 3.5),
      ], now: _now);

      expect(alerts.map((a) => a.symbol).toList(), <String>['EQTY', 'SCOM']);
      expect(alerts.first.body, contains('+5.00%'));
      expect(alerts.last.body, contains('dividend yield 3.50%'));
    });

    test('keeps a quote exactly at the max-age boundary', () {
      final alerts = NotificationPlanner.nseAlerts(
        <NseWatchItem>[
          _ticker('EQTY', 6,
              updatedAt: _now.subtract(const Duration(hours: 26))),
        ],
        now: _now,
      );
      expect(alerts, hasLength(1));
    });

    test('drops a quote one second past the max age', () {
      final alerts = NotificationPlanner.nseAlerts(
        <NseWatchItem>[
          _ticker('EQTY', 6,
              updatedAt: _now.subtract(const Duration(hours: 26, seconds: 1))),
        ],
        now: _now,
      );
      expect(alerts, isEmpty);
    });
  });

  group('NotificationPlanner.budgetAlerts', () {
    test('uses the exact 80% boundary and one 100% alert per category', () {
      final alerts = NotificationPlanner.budgetAlerts(
        <BudgetUsage>[
          const BudgetUsage(category: 'At80', limit: 1000, spent: 800),
          const BudgetUsage(category: 'At100', limit: 1000, spent: 1000),
          const BudgetUsage(category: 'Below', limit: 1000, spent: 799.99),
        ],
        budget80: true,
        budget100: true,
        now: _now,
      );

      expect(alerts.map((a) => a.usage.category).toList(),
          <String>['At100', 'At80']);
      expect(alerts.map((a) => a.thresholdPercent).toList(), <int>[100, 80]);
    });

    test('a zero or negative limit never alerts', () {
      expect(
        NotificationPlanner.budgetAlerts(
          <BudgetUsage>[
            const BudgetUsage(category: 'None', limit: 0, spent: 500),
            const BudgetUsage(category: 'Negative', limit: -10, spent: 500),
          ],
          budget80: true,
          budget100: true,
          now: _now,
        ),
        isEmpty,
      );
    });
  });

  group('AlertLedger', () {
    test('skips corrupt values and prunes entries older than the retention',
        () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        AlertLedger.storageKey,
        jsonEncode(<String, String>{
          'old': _now
              .subtract(Duration(days: AlertLedger.retention.inDays + 1))
              .toIso8601String(),
          'bad': 'not-a-date',
          'recent': _now.toIso8601String(),
        }),
      );

      final ledger = AlertLedger.load(prefs);
      expect(ledger.containsKey('bad'), isFalse);
      expect(ledger.containsKey('recent'), isTrue);
      expect(ledger.containsKey('old'), isTrue,
          reason: 'loading alone does not prune; marking does');

      await AlertLedger.mark(prefs, 'new', _now);
      final pruned = AlertLedger.load(prefs);
      expect(pruned.containsKey('old'), isFalse);
      expect(pruned.containsKey('new'), isTrue);
      expect(AlertLedger.shouldSend(ledger, 'new', _now), isTrue);
      expect(
        AlertLedger.shouldSend(
          <String, DateTime>{'future': _now.add(const Duration(days: 1))},
          'future',
          _now,
        ),
        isFalse,
        reason: 'a future timestamp means the alert was already sent',
      );
    });

    test('caps the ledger at maxEntries and never drops the new entry',
        () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();

      final entries = <String, String>{
        for (var i = 0; i < 400; i++)
          'key$i': _now.subtract(Duration(minutes: 400 - i)).toIso8601String(),
      };
      await prefs.setString(AlertLedger.storageKey, jsonEncode(entries));

      await AlertLedger.mark(prefs, 'brand-new', _now);

      final loaded = AlertLedger.load(prefs);
      expect(loaded.length, lessThanOrEqualTo(AlertLedger.maxEntries));
      expect(loaded.containsKey('brand-new'), isTrue);
    });
  });

  group('BackupSchedule', () {
    test('is due exactly at the interval and before it is not', () {
      const interval = Duration(hours: 24);
      final last = DateTime(2026, 1, 1, 10);

      expect(
        BackupSchedule.due(last.subtract(const Duration(seconds: 1)),
            lastRunAt: last, interval: interval),
        isFalse,
      );
      expect(
        BackupSchedule.due(last.add(interval),
            lastRunAt: last, interval: interval),
        isTrue,
      );
      expect(
        BackupSchedule.due(last, lastRunAt: null, interval: interval),
        isTrue,
        reason: 'the first run is always due',
      );
    });
  });

  group('NotificationService on app open', () {
    test('posts budget alerts and the weekly summary and reschedules Monday',
        () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final db = await _dbWithBudgets();
      addTearDown(db.close);
      final gateway = FakeNotificationGateway();
      final service = NotificationService(
        db: db,
        gateway: gateway,
        prefs: prefs,
        clock: () => _now,
      );

      final dashboard = await service.dashboard();

      expect(dashboard.status.permission, NotificationPermissionStatus.granted);
      expect(dashboard.check.sent, contains('Groceries at 80%'));
      expect(dashboard.check.sent, contains('Over budget: Transport'));
      expect(dashboard.check.sent, contains('Weekly summary'));

      final weekly = gateway.scheduled.singleWhere((r) => r.id == 1001);
      expect(weekly.repeat, NotificationRepeat.weekly);
      expect(weekly.scheduledAt!.weekday, DateTime.monday);
      expect(weekly.scheduledAt!.hour, 9);
    });

    test('a second open does not resend the same month/week', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final db = await _dbWithBudgets();
      addTearDown(db.close);
      final gateway = FakeNotificationGateway();
      final service = NotificationService(
        db: db,
        gateway: gateway,
        prefs: prefs,
        clock: () => _now,
      );

      final first = await service.dashboard();
      expect(first.check.sent, isNotEmpty);

      final second = await service.dashboard();
      expect(second.check.sent, isEmpty);
      expect(gateway.shown.length, first.check.sent.length);
    });

    test('overlapping checks post only once', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final db = await _dbWithBudgets();
      addTearDown(db.close);
      final gateway = FakeNotificationGateway();
      final service = NotificationService(
        db: db,
        gateway: gateway,
        prefs: prefs,
        clock: () => _now,
      );

      final results = await Future.wait(<Future<NotificationCheckResult>>[
        service.checkNow(),
        service.checkNow(),
      ]);

      expect(results.where((r) => r.ran), hasLength(1));
      expect(
        results.where((r) => !r.ran).single.error,
        'A check is already running.',
      );
    });
  });
}

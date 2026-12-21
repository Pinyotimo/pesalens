import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/backup/periodic_backup_service.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart' as m;
import 'package:mpesa_planner/core/notifications/notification_models.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/notifications/notifications_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notifications_test_support.dart';

/// Fixed clock so budget months, weekly keys and next-reminders are exact.
final DateTime _now = DateTime(2026, 12, 10, 10, 0);

class NotificationsTestHarness {
  NotificationsTestHarness(
    this.tester,
    this.gateway,
    this.sink,
    this.prefs,
    this.db,
  );

  final WidgetTester tester;
  final FakeNotificationGateway gateway;
  final FakeBackupSink sink;
  final SharedPreferences prefs;
  final AppDb db;
}

/// Opens the settings screen with injected dependencies and seeds one category
/// at 90% of its limit and one exactly at its limit.
Future<NotificationsTestHarness> pumpScreen(
  WidgetTester tester, {
  FakeNotificationGateway? gateway,
  FakeBackupSink? sink,
  Map<String, Object> prefs = const {'notification_alert_ledger': '{}'},
  AppDb? db,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final shared = await SharedPreferences.getInstance();
  final appDb = db ?? AppDb.forTesting(NativeDatabase.memory());
  addTearDown(appDb.close);
  await appDb.setBudget('Groceries', 1000);
  await appDb.setBudget('Transport', 500);
  await appDb.addTransaction(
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
  await appDb.addTransaction(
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

  final fakeGateway = gateway ?? FakeNotificationGateway();
  final fakeSink = sink ?? FakeBackupSink(clock: () => _now);
  // The screen is long; a tall surface keeps every switch hit-testable.
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: NotificationsSettingsScreen(
        db: appDb,
        gateway: fakeGateway,
        prefs: shared,
        clock: () => _now,
        backupSink: fakeSink,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return NotificationsTestHarness(
    tester,
    fakeGateway,
    fakeSink,
    shared,
    appDb,
  );
}

Future<void> toggle(WidgetTester tester, String title) async {
  await tester.tap(find.widgetWithText(SwitchListTile, title));
  await tester.pumpAndSettle();
}

List<String> shownTitles(NotificationsTestHarness h) =>
    h.gateway.shown.map((r) => r.title).toList();

void main() {
  testWidgets('opens with 80/100 budget alerts and a Monday 9:00 reminder',
      (tester) async {
    final h = await pumpScreen(tester);

    expect(find.text('Notifications allowed'), findsOneWidget);
    expect(
        shownTitles(h),
        containsAll(<String>[
          'Groceries at 80%',
          'Over budget: Transport',
          'Weekly spending summary',
        ]));

    final weekly = h.gateway.scheduled.singleWhere((r) => r.id == 1001);
    expect(weekly.repeat, NotificationRepeat.weekly);
    expect(weekly.scheduledAt, DateTime(2026, 12, 14, 9)); // next Monday
    expect(find.textContaining('Weekly reminder: Mon 14 Dec'), findsOneWidget);
  });

  testWidgets('enabling NSE saves the key and schedules a daily nudge',
      (tester) async {
    final h = await pumpScreen(tester);

    await toggle(tester, 'NSE price & dividends');

    expect(h.prefs.getBool('alerts_nse_prices'), isTrue);
    final nse = h.gateway.scheduled.singleWhere((r) => r.id == 1002);
    expect(nse.repeat, NotificationRepeat.daily);
    expect(nse.scheduledAt, DateTime(2026, 12, 11, 9)); // tomorrow, 9:00
    expect(find.textContaining('NSE nudge: Fri 11 Dec'), findsOneWidget);
  });

  testWidgets(
      'denied permission saves choices but schedules nothing and '
      'shows an honest state', (tester) async {
    final h = await pumpScreen(
      tester,
      gateway: FakeNotificationGateway(
        permission: NotificationPermissionStatus.denied,
        requestResult: NotificationPermissionStatus.denied,
      ),
    );

    expect(find.text('Notifications not allowed'), findsOneWidget);
    expect(find.textContaining('Notification permission is not granted'),
        findsOneWidget);

    await toggle(tester, 'NSE price & dividends');

    expect(h.prefs.getBool('alerts_nse_prices'), isTrue);
    expect(
      h.gateway.scheduled.where((r) => r.id == 1002),
      isEmpty,
      reason: 'nothing should be scheduled without permission',
    );
    expect(
      find.textContaining(
          'Notifications are not allowed. Allow them in system settings'),
      findsOneWidget,
    );
    expect(find.textContaining('NSE nudge: off'), findsOneWidget);
  });

  testWidgets('unsupported permission is reported, not treated as success',
      (tester) async {
    await pumpScreen(
      tester,
      gateway: FakeNotificationGateway(
        permission: NotificationPermissionStatus.unsupported,
        requestResult: NotificationPermissionStatus.unsupported,
      ),
    );

    expect(find.text('Notifications unavailable'), findsOneWidget);
    expect(find.textContaining('Local notifications are not supported'),
        findsOneWidget);
  });

  testWidgets(
      'a scheduling failure is shown as an error and the toggle is '
      'still saved', (tester) async {
    final h = await pumpScreen(tester);

    h.gateway.scheduleFails = true;
    await toggle(tester, 'Budget at 100%');

    expect(h.prefs.getBool('alerts_budget_100'), isFalse);
    expect(
        find.textContaining('the schedule could not be saved'), findsOneWidget);
  });

  testWidgets('a failed test notification is shown as an error',
      (tester) async {
    final h = await pumpScreen(tester);
    h.gateway.showFails = true;

    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not send the test'), findsOneWidget);
  });

  testWidgets('check now does not resend the weekly summary in the same week',
      (tester) async {
    final h = await pumpScreen(tester);
    final before = h.gateway.shown.length;

    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();

    expect(h.gateway.shown.length, before);
  });

  testWidgets('turning every alert off clears the reminders and says so',
      (tester) async {
    final h = await pumpScreen(tester);

    await toggle(tester, 'Budget at 80%');
    await toggle(tester, 'Budget at 100%');
    await toggle(tester, 'Weekly spending summary');

    expect(h.prefs.getBool('alerts_budget_80'), isFalse);
    expect(h.prefs.getBool('alerts_budget_100'), isFalse);
    expect(h.prefs.getBool('alerts_weekly_summary'), isFalse);
    expect(
        find.textContaining('Weekly reminder: off or waiting for permission'),
        findsOneWidget);
    expect(find.textContaining('NSE nudge: off'), findsOneWidget);
    expect(find.textContaining('Alerts are off. Your choices are saved.'),
        findsOneWidget);
  });

  testWidgets('runs a due automatic backup on open and keeps the newest N',
      (tester) async {
    final sink = FakeBackupSink(
      clock: () => _now,
      seed: <BackupFile>[
        _backup(DateTime(2026, 12, 1)),
        _backup(DateTime(2026, 12, 2)),
        _backup(DateTime(2026, 12, 3)),
      ],
    );
    await pumpScreen(
      tester,
      sink: sink,
      prefs: <String, Object>{
        'notification_alert_ledger': '{}',
        'backup_auto_enabled': true,
        'backup_retention_count': 3,
        'backup_last_run_at': DateTime(2026, 12, 3).toUtc().toIso8601String(),
      },
    );

    expect(sink.writes, 1, reason: 'a due backup should run on open');
    expect(sink.items, hasLength(3));
    expect(
      sink.items.any((b) => b.createdAt.isBefore(DateTime(2026, 12, 2))),
      isFalse,
      reason: 'the oldest backup was pruned',
    );
    expect(find.textContaining('3 kept'), findsOneWidget);
  });

  testWidgets('does not run an automatic backup before the interval',
      (tester) async {
    final sink = FakeBackupSink(clock: () => _now);
    await pumpScreen(
      tester,
      sink: sink,
      prefs: <String, Object>{
        'notification_alert_ledger': '{}',
        'backup_auto_enabled': true,
        'backup_retention_count': 3, // the supported minimum
        'backup_last_run_at':
            _now.subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
      },
    );

    expect(sink.writes, 0);
    expect(find.textContaining('0 kept'), findsOneWidget);
  });

  testWidgets('Back up now keeps the configured retention and reports it',
      (tester) async {
    final sink = FakeBackupSink(
      clock: () => _now,
      seed: <BackupFile>[
        _backup(DateTime(2026, 12, 1)),
        _backup(DateTime(2026, 12, 2)),
        _backup(DateTime(2026, 12, 3)),
        _backup(DateTime(2026, 12, 4)),
      ],
    );
    await pumpScreen(
      tester,
      sink: sink,
      prefs: <String, Object>{
        'notification_alert_ledger': '{}',
        'backup_auto_enabled': true,
        'backup_retention_count': 3, // the supported minimum
        'backup_last_run_at':
            _now.subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
      },
    );

    await tester.tap(find.text('Back up now'));
    await tester.pumpAndSettle();

    expect(sink.writes, 1);
    expect(sink.items, hasLength(3));
    expect(
      sink.items.every((b) => !b.createdAt.isBefore(DateTime(2026, 12, 3))),
      isTrue,
      reason: 'only the three newest backups should remain',
    );
    expect(
      find.textContaining('Backup saved with 7 transactions; 3 kept.'),
      findsOneWidget,
    );
  });
}

BackupFile _backup(DateTime at) => BackupFile(
      database: File('/fake/${at.microsecondsSinceEpoch}.db'),
      csv: File('/fake/${at.microsecondsSinceEpoch}.csv'),
      createdAt: at,
      transactionCount: 7,
    );

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/strings/strings_en.dart';
import 'package:mpesa_planner/core/strings/strings_sw.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/help/help_screen.dart';
import 'package:mpesa_planner/features/home/data_health.dart';
import 'package:mpesa_planner/features/import/sms_auto_sync.dart';
import 'package:mpesa_planner/features/home/home_screen.dart';
import 'package:mpesa_planner/features/shell/guidance.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget home) => MaterialApp(
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: home,
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  late AppDb db;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDb.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  testWidgets('home shows checklist with progress and dismiss persists',
      (tester) async {
    tester.view.physicalSize = const Size(560, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {});
    await tester.pumpWidget(_app(HomeScreen(
      db: db,
      profile: ProfileController(),
      onGoTo: (_) {},
      onOpenSettings: () {},
    )));
    await _settle(tester);
    expect(find.text('Get set up'), findsOneWidget);
    expect(find.text('0 of 3 done'), findsWidgets);
    expect(find.byKey(const ValueKey('checklist-lock')), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss checklist'));
    await _settle(tester);
    expect(find.text('Get set up'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(GuidanceStore.checklistDismissedKey), isTrue);
  });

  testWidgets('dismissed checklist stays hidden after reload', (tester) async {
    SharedPreferences.setMockInitialValues(
        {GuidanceStore.checklistDismissedKey: true});
    await tester.pumpWidget(_app(HomeScreen(
      db: db,
      profile: ProfileController(),
      onGoTo: (_) {},
      onOpenSettings: () {},
    )));
    await _settle(tester);
    expect(find.text('Get set up'), findsNothing);
  });

  testWidgets('context tip is shown once then remembered', (tester) async {
    await tester.pumpWidget(_app(
        const Scaffold(body: ContextTip(id: 't1', messageKey: 'tip.budgets'))));
    await _settle(tester);
    expect(find.text('Got it'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await _settle(tester);
    expect(find.text('Got it'), findsNothing);
    expect(await GuidanceStore.tipDismissed('t1'), isTrue);
  });

  testWidgets('help screen lists restricted-settings steps and FAQ',
      (tester) async {
    tester.view.physicalSize = const Size(560, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(HelpScreen(db: db)));
    await _settle(tester);
    expect(find.text('SMS blocked on Android 13 and 14?'), findsOneWidget);
    expect(find.textContaining('Allow restricted settings'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('faq-1')));
    await _settle(tester);
    expect(find.textContaining('Parsing, budgets'), findsOneWidget);
  });

  testWidgets('data health strip flags review items and stale backups',
      (tester) async {
    SmsSyncStatus.last.value = null;
    final now = DateTime(2026, 6, 30);
    var reviewed = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: DataHealthStrip(
        health: DataHealth(
            unparsed: 3,
            lastBackup: now.subtract(const Duration(days: 45)),
            backupKnown: true),
        lockEnabled: false,
        now: now,
        onSync: () {},
        onReview: () => reviewed++,
        onBackup: () {},
        onLock: () {},
      ),
    )));
    expect(find.text('SMS not synced yet'), findsOneWidget);
    expect(find.text('3 to review'), findsOneWidget);
    expect(find.textContaining('refresh'), findsOneWidget);
    expect(find.text('App lock off'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('health-review')));
    expect(reviewed, 1);
    SmsSyncStatus.last.value = SmsSyncInfo(now, 2, 0);
    await tester.pump();
    expect(find.text('Synced just now, 2 new'), findsOneWidget);
    SmsSyncStatus.last.value = null;
  });

  test('backup staleness rules', () {
    final now = DateTime(2026, 6, 30);
    expect(
        const DataHealth(unparsed: 0, lastBackup: null, backupKnown: true)
            .backupStale(now),
        isTrue);
    expect(
        const DataHealth(unparsed: 0, lastBackup: null, backupKnown: false)
            .backupStale(now),
        isFalse);
    expect(
        DataHealth(
                unparsed: 0,
                lastBackup: now.subtract(const Duration(days: 5)),
                backupKnown: true)
            .backupStale(now),
        isFalse);
  });

  test('new guidance and help strings exist in Swahili', () {
    final keys = englishStrings.keys.where((k) =>
        k.startsWith('help.') ||
        k.startsWith('checklist.') ||
        k.startsWith('tip.') ||
        k.startsWith('more.sec.'));
    expect(keys, isNotEmpty);
    for (final k in keys) {
      expect(swahiliStrings[k], isNotNull, reason: k);
      expect(swahiliStrings[k], isNot(equals(englishStrings[k])), reason: k);
    }
  });
}

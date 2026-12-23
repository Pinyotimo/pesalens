import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/shell/app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _harness(AppDb db) => MaterialApp(
      home: AppShell(
        db: db,
        themeController: ThemeController(),
        profile: ProfileController(),
      ),
    );

Future<void> _openMoreTab(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
        of: find.byType(NavigationBar), matching: find.text('More')),
  );
  await tester.pumpAndSettle();
}

void main() {
  late AppDb db;

  setUp(() {
    // The Insights screen reads proxy settings from shared preferences.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    db = AppDb.forTesting(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  testWidgets(
      'bottom navigation is Home, Transactions, Insights, Budgets, More',
      (tester) async {
    // Tall so every More section is built (the hub is now grouped and lazy).
    tester.view.physicalSize = const Size(560, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(db));
    await tester.pumpAndSettle();

    final labels = find
        .byType(NavigationDestination)
        .evaluate()
        .map((e) => (e.widget as NavigationDestination).label)
        .toList();
    expect(labels, ['Home', 'Transactions', 'Insights', 'Budgets', 'More']);
    expect(find.byType(NavigationRail), findsNothing);

    // Assets is not a tab any more; it stays reachable from More.
    await _openMoreTab(tester);
    expect(find.text('Assets'), findsWidgets);
    expect(find.text('Reports'), findsWidgets);
    expect(find.text('AI Insights'), findsWidgets);
  });

  testWidgets('More lists all nine modules and opens their screens',
      (tester) async {
    // Tall viewport so the whole hub (including the lower groups) is built.
    tester.view.physicalSize = const Size(560, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(db));
    await tester.pumpAndSettle();

    await _openMoreTab(tester);

    final missing = <String>[];
    for (final label in const [
      'Reports',
      'AI Insights',
      'NSE Market Watchout',
      'Manage Categories',
      'Manage Tags',
      'M-Pesa Messages & Permissions',
      'Notifications',
      'Analysis',
      'Help & FAQ',
      'Backup & restore',
      'Share with Friends',
    ]) {
      if (find.text(label).evaluate().isEmpty) missing.add(label);
    }
    expect(missing, isEmpty, reason: 'missing hub items: $missing');

    // Reports is still reachable and the shell's bar is replaced by the screen.
    await tester.tap(find.text('Reports').first);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage Categories').first);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('M-Pesa Messages & Permissions').first);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
  });
}

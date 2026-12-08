import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/shell/app_shell.dart';

Widget _harness(AppDb db) => MaterialApp(
      home: AppShell(
        db: db,
        themeController: ThemeController(),
        profile: ProfileController(),
      ),
    );

void main() {
  late AppDb db;

  setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('bottom navigation keeps Home, Activity, More, Budget, Assets',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(db));
    await tester.pumpAndSettle();

    for (final label in const [
      'Home',
      'Activity',
      'More',
      'Budget',
      'Assets'
    ]) {
      expect(find.text(label), findsWidgets, reason: 'missing tab $label');
    }
    // More is the third tab, not Reports.
    expect(find.text('Reports'), findsNothing);
  });

  testWidgets('More lists all nine modules and opens their screens',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(db));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();

    final missing = <String>[];
    for (final label in const [
      'Reports',
      'AI Insights',
      'NSE Market Watchout',
      'Manage Categories',
      'Manage Tags',
      'M-Pesa Messages & Permissions',
      'Notifications',
      'Profile',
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

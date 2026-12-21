import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/goals/goal_math.dart';
import 'package:mpesa_planner/features/goals/goals_screen.dart';
import 'package:mpesa_planner/features/settings/json_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDb db;
  setUp(() => db = AppDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  group('goal math', () {
    test('progress is clamped and safe for a zero target', () {
      expect(goalProgress(50, 200), 0.25);
      expect(goalProgress(500, 200), 1);
      expect(goalProgress(10, 0), 0);
      expect(goalRemaining(500, 200), 0);
    });

    test('monthly amount rounds months up and handles edge cases', () {
      final now = DateTime(2026, 1, 1);
      expect(goalMonthlyNeeded(0, 3000, DateTime(2026, 4, 1), now), 1000);
      // 10 days left: whole remainder now.
      expect(goalMonthlyNeeded(0, 900, DateTime(2026, 1, 11), now), 900);
      expect(goalMonthlyNeeded(0, 900, null, now), isNull);
      expect(goalMonthlyNeeded(900, 900, DateTime(2026, 6, 1), now), isNull);
      expect(goalMonthlyNeeded(0, 900, DateTime(2025, 12, 1), now), isNull);
      expect(goalDaysLeft(DateTime(2026, 1, 11), now), 10);
    });
  });

  group('database', () {
    test('add, adjust (never below zero), edit, delete, unique name', () async {
      expect(await db.addGoal('Laptop', 60000), isTrue);
      expect(await db.addGoal('Laptop', 1), isFalse);
      var g = (await db.goals()).single;
      await db.adjustGoalSaved(g.id, 5000);
      await db.adjustGoalSaved(g.id, -9000);
      g = (await db.goals()).single;
      expect(g.savedAmount, 0);
      await db.adjustGoalSaved(g.id, 1500);
      await db.updateGoal(g.id,
          name: 'Gaming laptop', target: 80000, deadline: DateTime(2027, 6, 1));
      g = (await db.goals()).single;
      expect((g.name, g.targetAmount, g.savedAmount),
          ('Gaming laptop', 80000, 1500));
      await db.deleteGoal(g.id);
      expect(await db.goals(), isEmpty);
    });
  });

  group('JSON backup', () {
    test('goals round-trip, merge by name and overwrite replaces', () async {
      await db.addGoal('Rent buffer', 40000,
          saved: 12000, deadline: DateTime(2027, 3, 1));
      final root = await const JsonBackupBuilder().buildRoot(db);
      expect(root['goals'], hasLength(1));
      final decoded = await const JsonBackupDecoder()
          .decode(await const JsonBackupBuilder().encode(root));

      final target = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(target.close);
      await target.addGoal('Other', 100);
      final merged =
          await applyJsonBackup(target, decoded, mode: RestoreMode.merge);
      expect(merged.addedGoals, 1);
      expect((await target.goals()).map((g) => g.name).toSet(),
          {'Other', 'Rent buffer'});
      final again =
          await applyJsonBackup(target, decoded, mode: RestoreMode.merge);
      expect(again.addedGoals, 0);

      await applyJsonBackup(target, decoded, mode: RestoreMode.overwrite);
      final goals = await target.goals();
      expect(goals.map((g) => g.name), ['Rent buffer']);
      expect(goals.single.savedAmount, 12000);
    });

    test('a backup without a goals section still restores', () async {
      final root = await const JsonBackupBuilder().buildRoot(db);
      root.remove('goals');
      final decoded = await const JsonBackupDecoder()
          .decode(await const JsonBackupBuilder().encode(root));
      final r = await applyJsonBackup(db, decoded, mode: RestoreMode.merge);
      expect(r.addedGoals, 0);
    });
  });

  testWidgets('screen adds a goal and tops it up', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: LocalizationScope(
        notifier: LanguageController(),
        child: GoalsScreen(db: db),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('No savings goals yet'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('goal-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('goal-name')), 'Trip');
    await tester.enterText(find.byKey(const ValueKey('goal-target')), '10000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Trip'), findsOneWidget);

    final id = (await db.goals()).single.id;
    await tester.tap(find.byKey(ValueKey('goal-plus-$id')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('goal-amount')), '2500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await db.goals()).single.savedAmount, 2500);
    expect(find.textContaining('25%'), findsOneWidget);
  });
}

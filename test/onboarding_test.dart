import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/welcome/onboarding_controller.dart';
import 'package:mpesa_planner/features/welcome/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Ctx {
  _Ctx(this.profile, this.theme, this.onboarding);

  final ProfileController profile;
  final ThemeController theme;
  final OnboardingController onboarding;
}

/// Switches to the shell once onboarding is finished, like [main] does.
class _Harness extends StatefulWidget {
  const _Harness({
    required this.db,
    required this.profile,
    required this.theme,
    required this.onboarding,
  });

  final AppDb db;
  final ProfileController profile;
  final ThemeController theme;
  final OnboardingController onboarding;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.profile,
      builder: (context, _) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: AnimatedSwitcher(
          duration: Duration.zero,
          child: widget.profile.onboarded
              ? const Scaffold(body: Center(child: Text('Home shell')))
              : WelcomeScreen(
                  key: const ValueKey('home'),
                  db: widget.db,
                  profile: widget.profile,
                  themeController: widget.theme,
                  onboarding: widget.onboarding,
                ),
        ),
      ),
    );
  }
}

Future<_Ctx> _newCtx(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final profile = ProfileController();
  final theme = ThemeController();
  await Future.wait([profile.load(), theme.load()]);
  final onboarding = OnboardingController(profile: profile);
  await onboarding.load();
  return _Ctx(profile, theme, onboarding);
}

/// Advances the frame clock so the async `_load` (categories + SMS status)
/// and any animation have settled without waiting on a lingering ticker.
Future<void> _pump(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _advanceToStep4(WidgetTester tester) async {
  // Three advances: step 1 -> 2 -> 3 -> 4. The primary button changes label
  // on the SMS step ("Continue without SMS"), so tap the button itself.
  for (var i = 0; i < 3; i++) {
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
  }
}

void main() {
  late AppDb db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDb.forTesting(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  testWidgets('onboarding walks four steps, goes back and skips through',
      (tester) async {
    final ctx = await _newCtx({});
    addTearDown(ctx.theme.dispose);
    addTearDown(ctx.onboarding.dispose);

    await tester.pumpWidget(_Harness(
      db: db,
      profile: ctx.profile,
      theme: ctx.theme,
      onboarding: ctx.onboarding,
    ));
    await _pump(tester);

    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(find.text('Your money, understood.'), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(find.text('Your data stays on this phone.'), findsOneWidget);

    // Back returns to step 1 and keeps the flow open.
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(ctx.profile.onboarded, isFalse);

    // Skip from step 1 finishes onboarding and persists both flags.
    await tester.tap(find.text('Skip for now'));
    await tester.pump();
    await _pump(tester);

    expect(find.text('Home shell'), findsOneWidget);
    expect(ctx.profile.onboarded, isTrue);
    expect(ctx.profile.name, isEmpty);
    expect(ctx.onboarding.completed, isTrue);
    expect(ctx.onboarding.showOnboarding, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('onboarded'), isTrue);
    expect(prefs.getBool('onboarding_completed'), isTrue);
    expect(prefs.getBool('onboarding_show'), isFalse);
  });

  testWidgets('finish saves name and budget and rejects an invalid amount',
      (tester) async {
    final ctx = await _newCtx({});
    addTearDown(ctx.theme.dispose);
    addTearDown(ctx.onboarding.dispose);

    await tester.pumpWidget(_Harness(
      db: db,
      profile: ctx.profile,
      theme: ctx.theme,
      onboarding: ctx.onboarding,
    ));
    await _pump(tester);
    await _advanceToStep4(tester);

    expect(find.text('Step 4 of 4'), findsOneWidget);
    expect(find.text('Monthly budget (optional)'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'Jane Doe');
    await tester.enterText(fields.at(1), '0');
    await tester.tap(find.text('Finish'));
    await tester.pump();

    // Validation: stays on the last step, shows the error, nothing saved.
    expect(find.text('Enter an amount above 0'), findsOneWidget);
    expect(find.text('Step 4 of 4'), findsOneWidget);
    expect(ctx.profile.onboarded, isFalse);
    expect(await db.budgetMap(), isEmpty);

    await tester.enterText(fields.at(1), '2,500');
    await tester.tap(find.text('Finish'));
    await tester.pump();
    await _pump(tester);

    expect(find.text('Home shell'), findsOneWidget);
    expect(ctx.profile.name, 'Jane Doe');
    expect((await db.budgetMap())['Groceries'], 2500);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('user_name'), 'Jane Doe');
  });

  testWidgets('replay from About shows the flow and finishing keeps data',
      (tester) async {
    final ctx = await _newCtx({
      'onboarded': true,
      'onboarding_completed': true,
      'onboarding_show': false,
      'user_name': 'Jane',
    });
    addTearDown(ctx.theme.dispose);
    addTearDown(ctx.onboarding.dispose);
    await db.setBudget('Groceries', 1000);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => WelcomeScreen(
                    db: db,
                    profile: ctx.profile,
                    themeController: ctx.theme,
                    onboarding: ctx.onboarding,
                    replay: true,
                  ),
                ),
              ),
              child: const Text('Open onboarding'),
            ),
          ),
        ),
      ),
    ));
    await _pump(tester);

    await tester.tap(find.text('Open onboarding'));
    await tester.pump();
    await _pump(tester);
    expect(find.text('Step 1 of 4'), findsOneWidget);

    // Skip on the first step of a replay still finishes and pops.
    await tester.tap(find.text('Skip for now'));
    await tester.pump();
    await _pump(tester);

    expect(find.text('Open onboarding'), findsOneWidget);
    expect(ctx.onboarding.showOnboarding, isFalse);
    expect(ctx.onboarding.completed, isTrue);
    expect(ctx.profile.onboarded, isTrue);
    // Replay keeps the existing name and budget.
    expect(ctx.profile.name, 'Jane');
    expect((await db.budgetMap())['Groceries'], 1000);
  });

  testWidgets('reopening after completion shows a complete page, not a spinner',
      (tester) async {
    final ctx = await _newCtx({
      'onboarded': true,
      'onboarding_completed': true,
      'onboarding_show': false,
      'user_name': 'Jane',
    });
    addTearDown(ctx.theme.dispose);
    addTearDown(ctx.onboarding.dispose);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WelcomeScreen(
          db: db,
          profile: ctx.profile,
          themeController: ctx.theme,
          onboarding: ctx.onboarding,
        ),
      ),
    ));
    await _pump(tester);

    expect(find.text('Onboarding complete'), findsOneWidget);
    expect(find.text('Step 1 of 4'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Replay onboarding'));
    await tester.pump();
    await _pump(tester);

    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(ctx.onboarding.showOnboarding, isTrue);
  });
}

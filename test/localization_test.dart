import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/localization.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/home/home_screen.dart';
import 'package:mpesa_planner/features/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Swahili is hidden in the app for now; these keep it working.
  setUp(() => LanguageController.offerSwahili = true);
  tearDown(() => LanguageController.offerSwahili = false);

  testWidgets(
      'AppStrings falls back to English without a scope and Swahili with one',
      (tester) async {
    late String withoutScope;
    late String withScope;

    SharedPreferences.setMockInitialValues({});
    final english = LanguageController();
    await english.load();
    expect(english.language, LanguageController.english);

    SharedPreferences.setMockInitialValues({'app_language': 'sw'});
    final swahili = LanguageController();
    await swahili.load();
    expect(swahili.language, LanguageController.swahili);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            withoutScope = AppStrings.of(context).t('nav.transactions');
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    await tester.pumpWidget(
      LocalizationScope(
        notifier: swahili,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              withScope = AppStrings.of(context).t('nav.transactions');
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(withoutScope, 'Transactions');
    expect(withScope, 'Mishapoko');
  });

  testWidgets('Home follows the language switch', (tester) async {
    // Tall so the lazily built Home list includes the recent-activity header.
    tester.view.physicalSize = const Size(600, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'app_language': 'sw'});
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final theme = ThemeController();
    final profile = ProfileController();
    final language = LanguageController();
    addTearDown(theme.dispose);
    addTearDown(profile.dispose);
    addTearDown(language.dispose);
    await theme.load();
    await language.load();

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: language,
        builder: (_, __) => LocalizationScope(
          notifier: language,
          child: MaterialApp(
            theme: buildTheme(Brightness.light, theme: theme.theme),
            darkTheme: buildTheme(Brightness.dark, theme: theme.theme),
            themeMode: ThemeMode.light,
            home: HomeScreen(
              db: db,
              profile: profile,
              onGoTo: (_) {},
              onOpenSettings: () {},
            ),
          ),
        ),
      ),
    );

    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('Tuweze kupakua').evaluate().isNotEmpty) break;
    }
    // Let the animated counters settle before the test tears the tree down.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Tuweze kupakua'), findsOneWidget);
    expect(find.text('Shughali za hivi karibuni'), findsOneWidget);
  });

  testWidgets('Settings language switch persists and changes copy',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final theme = ThemeController();
    final profile = ProfileController();
    final language = LanguageController();
    addTearDown(theme.dispose);
    addTearDown(profile.dispose);
    addTearDown(language.dispose);
    await theme.load();
    await language.load();

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: language,
        builder: (_, __) => LocalizationScope(
          notifier: language,
          child: MaterialApp(
            theme: buildTheme(Brightness.light, theme: theme.theme),
            darkTheme: buildTheme(Brightness.dark, theme: theme.theme),
            themeMode: ThemeMode.light,
            home: SettingsScreen(
              db: db,
              controller: theme,
              profile: profile,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Language'), findsWidgets);

    await tester.ensureVisible(find.text('Kiswahili').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kiswahili').first);
    await tester.pumpAndSettle();

    expect(language.language, LanguageController.swahili);
    expect(find.text('Lugha'), findsWidgets);
    expect((await SharedPreferences.getInstance()).getString('app_language'),
        LanguageController.swahili);

    await tester.ensureVisible(find.text('English').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').first);
    await tester.pumpAndSettle();

    expect(language.language, LanguageController.english);
    expect(find.text('Language'), findsWidgets);
    expect((await SharedPreferences.getInstance()).getString('app_language'),
        LanguageController.english);
  });
}

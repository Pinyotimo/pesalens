import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/core/theme_picker.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _luminance(Color c) {
  double channel(int v) {
    final s = v / 255.0;
    return s <= 0.04045
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(c.red) +
      0.7152 * channel(c.green) +
      0.0722 * channel(c.blue);
}

/// WCAG 2.x contrast ratio between two colours.
double contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('palette registry', () {
    test('exposes nine themes, each with light and dark schemes', () {
      expect(appThemes, hasLength(9));
      // The preference is stored as an index, so order must match the enum
      // and existing entries must not move.
      expect(appThemes.map((t) => t.id), AppThemeId.values);
      expect(AppThemeId.values.indexOf(AppThemeId.mono), 4);

      for (final t in appThemes) {
        expect(t.light.brightness, Brightness.light, reason: t.id.label);
        expect(t.dark.brightness, Brightness.dark, reason: t.id.label);
        expect(t.light.primary, isNot(t.light.surface), reason: t.id.label);
        expect(t.dark.primary, isNot(t.dark.surface), reason: t.id.label);
        expect(t.lightSemantic.income, isNotNull);
        expect(t.darkSemantic.warning, isNotNull);
      }
    });

    test('every theme keeps text and primary/background pairings legible', () {
      for (final t in appThemes) {
        for (final b in const [Brightness.light, Brightness.dark]) {
          final cs = t.scheme(b);
          final surfaces = <Color>{
            cs.surface,
            cs.surfaceContainer,
            cs.surfaceContainerHigh,
            cs.surfaceContainerHighest,
          };
          for (final s in surfaces) {
            expect(contrast(cs.onSurface, s), greaterThanOrEqualTo(4.5),
                reason: '${t.id.label}/${b.name} onSurface on $s');
            expect(contrast(cs.onSurfaceVariant, s), greaterThanOrEqualTo(4.5),
                reason: '${t.id.label}/${b.name} onSurfaceVariant on $s');
          }
          expect(contrast(cs.onPrimary, cs.primary), greaterThanOrEqualTo(4.5),
              reason: '${t.id.label}/${b.name} onPrimary');
          expect(contrast(cs.primary, cs.surface), greaterThanOrEqualTo(3.0),
              reason: '${t.id.label}/${b.name} primary as UI boundary');
        }
      }
    });
  });

  group('semantic contrast', () {
    test('income/expense/warning clear 4.5:1 on every surface', () {
      for (final t in appThemes) {
        for (final (b, safe) in const [
          (Brightness.light, false),
          (Brightness.dark, false),
          (Brightness.light, true),
          (Brightness.dark, true),
        ]) {
          final cs = t.scheme(b);
          final sem = t.semantic(b, colorBlindSafe: safe);
          final surfaces = <Color>{
            cs.surface,
            cs.surfaceContainerLow,
            cs.surfaceContainer,
            cs.surfaceContainerHigh,
            cs.surfaceContainerHighest,
          };
          for (final s in surfaces) {
            expect(contrast(sem.income, s), greaterThanOrEqualTo(4.5),
                reason: '${t.id.label}/${b.name} income on $s');
            expect(contrast(sem.expense, s), greaterThanOrEqualTo(4.5),
                reason: '${t.id.label}/${b.name} expense on $s');
            expect(contrast(sem.warning, s), greaterThanOrEqualTo(4.5),
                reason: '${t.id.label}/${b.name} warning on $s');
          }
        }
      }
    });

    test('semantic colours resolve per role per brightness', () {
      for (final t in appThemes) {
        expect(t.color(Brightness.light, SemanticRole.income),
            t.lightSemantic.income);
        expect(t.color(Brightness.dark, SemanticRole.expense),
            t.darkSemantic.expense);
        expect(t.color(Brightness.dark, SemanticRole.warning),
            t.darkSemantic.warning);
      }
    });
  });

  test('every hero gradient keeps white text legible', () {
    for (final t in appThemes) {
      for (final c in t.heroColors ?? const <Color>[]) {
        expect(contrast(Colors.white, c), greaterThanOrEqualTo(4.5),
            reason: '${t.id.label} hero $c');
      }
    }
  });

  test('every theme has six distinct chart colours in each mode', () {
    for (final t in appThemes) {
      for (final b in Brightness.values) {
        expect(t.chart(b).toSet(), hasLength(6), reason: '${t.id.label} $b');
      }
    }
  });

  test('cards are 16px, shadowed in light and outlined in dark', () {
    for (final b in Brightness.values) {
      final card = buildTheme(b).cardTheme;
      final shape = card.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(16));
      expect(card.elevation! > 0, b == Brightness.light);
      expect(shape.side == BorderSide.none, b == Brightness.light);
    }
  });

  group('ThemeController', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('loads defaults and persists mode and theme', () async {
      final controller = ThemeController();
      await controller.load();
      expect(controller.mode, ThemeMode.system);
      expect(controller.theme, AppThemeId.mpesa);

      await controller.setMode(ThemeMode.dark);
      await controller.setTheme(AppThemeId.savannah);

      final reloaded = ThemeController();
      await reloaded.load();
      expect(reloaded.mode, ThemeMode.dark);
      expect(reloaded.theme, AppThemeId.savannah);
      expect(activeThemeId, AppThemeId.savannah);
    });

    test('colour-blind choice persists and recolours every theme', () async {
      final controller = ThemeController();
      await controller.load();
      expect(controller.colorBlindSafe, isFalse);
      await controller.setColorBlindSafe(true);
      addTearDown(() => controller.setColorBlindSafe(false));

      final reloaded = ThemeController();
      await reloaded.load();
      expect(reloaded.colorBlindSafe, isTrue);

      for (final t in appThemes) {
        final style =
            buildTheme(Brightness.light, theme: t.id).extension<AppStyle>()!;
        expect(style.semantic.income,
            t.semantic(Brightness.light, colorBlindSafe: true).income);
        expect(style.semantic.expense, isNot(t.lightSemantic.expense));
      }
    });

    test('ignores corrupted preference values', () async {
      SharedPreferences.setMockInitialValues(
          {'theme_mode': 99, 'theme_id': 42});
      final controller = ThemeController();
      await controller.load();
      expect(controller.mode, ThemeMode.system);
      expect(controller.theme, AppThemeId.mpesa);
    });

    test('buildTheme applies the requested palette and brightness', () {
      final light = buildTheme(Brightness.light, theme: AppThemeId.coral);
      final dark = buildTheme(Brightness.dark, theme: AppThemeId.coral);

      expect(light.colorScheme.surface, const Color(0xFFFFF7F5));
      expect(dark.colorScheme.surface, const Color(0xFF1A1013));
      expect(dark.colorScheme.primary, const Color(0xFFFFA08E));

      // Default (no explicit palette) is Mpesa Green.
      expect(buildTheme(Brightness.light).colorScheme.surface,
          appThemes.first.light.surface);
      expect(buildTheme(Brightness.dark).colorScheme.surface,
          appThemes.first.dark.surface);
    });

    test('dynamic colour is an optional override and is off by default', () {
      expect(dynamicColorScheme(), isNull);
      final base = buildTheme(Brightness.light).colorScheme;
      final override = base.copyWith(
          primary: const Color(0xFF123456), onPrimary: Colors.white);
      expect(
          buildTheme(Brightness.light, dynamicScheme: override)
              .colorScheme
              .primary,
          const Color(0xFF123456));
    });
  });

  testWidgets('ThemePicker previews every theme and applies instantly',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeController();
    await controller.load();

    Widget app() => MaterialApp(
          theme: buildTheme(Brightness.light, theme: controller.theme),
          darkTheme: buildTheme(Brightness.dark, theme: controller.theme),
          themeMode: ThemeMode.light,
          home: Scaffold(
              body: SingleChildScrollView(
                  child: ThemePicker(controller: controller))),
        );

    await tester.pumpWidget(ListenableBuilder(
      listenable: controller,
      builder: (_, __) => app(),
    ));
    await tester.pumpAndSettle();

    for (final t in appThemes) {
      expect(find.text(t.id.label), findsWidgets, reason: t.id.label);
    }

    await tester.tap(find.text('Savannah').first);
    await tester.pumpAndSettle();

    expect(controller.theme, AppThemeId.savannah);
    final material = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(material.theme!.colorScheme.surface, appThemes[1].light.surface);
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(1));
  });

  testWidgets('Settings screen includes the picker and persists a choice',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDb.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final controller = ThemeController();
    await controller.load();

    await tester.pumpWidget(ListenableBuilder(
      listenable: controller,
      builder: (_, __) => MaterialApp(
        theme: buildTheme(Brightness.light, theme: controller.theme),
        darkTheme: buildTheme(Brightness.dark, theme: controller.theme),
        themeMode: ThemeMode.light,
        home: SettingsScreen(
          db: db,
          controller: controller,
          profile: ProfileController(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Colour theme'), findsOneWidget);
    expect(find.text('Coral'), findsWidgets);

    await tester.scrollUntilVisible(find.text('Coral').first, 400);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coral').first);
    await tester.pumpAndSettle();

    expect(controller.theme, AppThemeId.coral);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('theme_id'),
        appThemes.indexWhere((t) => t.id == AppThemeId.coral));
  });
}

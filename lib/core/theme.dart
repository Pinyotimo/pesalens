import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'styling.dart';

/// Width breakpoints used across the app.
class Breakpoints {
  static const double compact = 600; // phones: bottom navigation bar
  static const double medium = 840; // tablets: rail + 2-column content
  static const double maxContent = 900; // content never stretches past this
}

/// Semantic colour roles that stay legible on every palette.
enum SemanticRole { income, expense, warning }

/// One colour per semantic role, for a single brightness.
@immutable
class SemanticColors {
  const SemanticColors({
    required this.income,
    required this.expense,
    required this.warning,
  });

  final Color income;
  final Color expense;
  final Color warning;

  Color resolve(SemanticRole role) => switch (role) {
        SemanticRole.income => income,
        SemanticRole.expense => expense,
        SemanticRole.warning => warning,
      };
}

/// Chart hues, each with a step for light and dark cards. The per-theme orders
/// keep neighbouring series distinguishable with colour-blindness; red is left
/// out so no series reads as a loss. Re-validate if an order changes.
enum ChartHue {
  blue(Color(0xFF257DE0), Color(0xFF338CED)),
  orange(Color(0xFFF47230), Color(0xFFE76624)),
  aqua(Color(0xFF00B894), Color(0xFF00A888)),
  yellow(Color(0xFFF2A600), Color(0xFFD28E05)),
  magenta(Color(0xFFEE7FAC), Color(0xFFE24D8B)),
  green(Color(0xFF008A17), Color(0xFF0AAC23)),
  violet(Color(0xFF6A4CE2), Color(0xFF9887EF));

  const ChartHue(this.light, this.dark);

  final Color light;
  final Color dark;
}

/// The selectable colour palettes. Each carries a complete light and dark
/// [ColorScheme] plus semantic colours that are checked for WCAG AA in
/// test/theme_test.dart.
enum AppThemeId {
  mpesa(
      'Mpesa Green', 'M-Pesa green with cool teal accents', Color(0xFF0FA968)),
  savannah('Savannah', 'Warm sand, clay and burnt sienna', Color(0xFFC77B3F)),
  midnight('Midnight', 'Deep navy with a cool blue glow', Color(0xFF4C6EF5)),
  coral('Coral', 'Soft coral, blush and deep rose', Color(0xFFF26B5E)),
  mono('Mono', 'Greyscale, calm and low-chroma', Color(0xFF3F3F46)),
  // The saved preference is an index into [appThemes], so only ever append.
  terminal('Bloomberg Terminal', 'Near-black, amber and monospace numbers',
      Color(0xFFFFB000)),
  bullBear('Bull & Bear', 'Clean trading look, green gains and red losses',
      Color(0xFF00C805)),
  ledger('Ledger Paper', 'Cream paper, ink blue and serif headings',
      Color(0xFF1E3A8A)),
  wealth('Wealth Gold', 'Navy and gold for investments', Color(0xFFC9A227));

  const AppThemeId(this.label, this.blurb, this.seed);

  final String label;
  final String blurb;
  final Color seed;
}

@immutable
class AppThemeDefinition {
  const AppThemeDefinition({
    required this.id,
    required this.light,
    required this.dark,
    required this.lightSemantic,
    required this.darkSemantic,
    required this.chartHues,
    this.heroColors,
    this.headingFont,
    this.numberFont,
  });

  final AppThemeId id;
  final ColorScheme light;
  final ColorScheme dark;
  final SemanticColors lightSemantic;
  final SemanticColors darkSemantic;

  /// Hero card gradient, dark enough for white text. Null keeps the M-Pesa
  /// green hero.
  final List<Color>? heroColors;

  /// Six categorical chart colours, in the order series take them.
  final List<ChartHue> chartHues;

  List<Color> chart(Brightness brightness) => [
        for (final h in chartHues)
          brightness == Brightness.dark ? h.dark : h.light
      ];

  /// Font family for headings and titles; null keeps the platform default.
  final String? headingFont;

  /// Font family for money amounts; null keeps the platform default.
  final String? numberFont;

  ColorScheme scheme(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  SemanticColors semantic(Brightness brightness,
      {bool colorBlindSafe = false}) {
    final isDark = brightness == Brightness.dark;
    if (colorBlindSafe) {
      return isDark ? _colorBlindDark : _colorBlindLight;
    }
    return isDark ? darkSemantic : lightSemantic;
  }

  Color color(Brightness brightness, SemanticRole role) =>
      semantic(brightness).resolve(role);
}

/// Blue for gains and orange for losses, replacing green/red in every theme.
/// Warning moves to purple so it cannot be mistaken for the orange.
const _colorBlindLight = SemanticColors(
  income: Color(0xFF005A9E),
  expense: Color(0xFFA34100),
  warning: Color(0xFF7B3A82),
);
const _colorBlindDark = SemanticColors(
  income: Color(0xFF7CC4FF),
  expense: Color(0xFFFFA04D),
  warning: Color(0xFFE5A8E0),
);

/// The theme-specific values that [ColorScheme] has no slot for. Carried on
/// [ThemeData] so widgets rebuild when any of them changes.
@immutable
class AppStyle extends ThemeExtension<AppStyle> {
  const AppStyle({
    required this.semantic,
    required this.chart,
    this.heroColors,
    this.numberFont,
  });

  final SemanticColors semantic;
  final List<Color> chart;
  final List<Color>? heroColors;
  final String? numberFont;

  @override
  AppStyle copyWith({
    SemanticColors? semantic,
    List<Color>? chart,
    List<Color>? heroColors,
    String? numberFont,
  }) =>
      AppStyle(
        semantic: semantic ?? this.semantic,
        chart: chart ?? this.chart,
        heroColors: heroColors ?? this.heroColors,
        numberFont: numberFont ?? this.numberFont,
      );

  @override
  AppStyle lerp(AppStyle? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppStyle(
      semantic: SemanticColors(
        income: mix(semantic.income, other.semantic.income),
        expense: mix(semantic.expense, other.semantic.expense),
        warning: mix(semantic.warning, other.semantic.warning),
      ),
      chart: [
        for (var i = 0; i < chart.length; i++) mix(chart[i], other.chart[i])
      ],
      heroColors: t < 0.5 ? heroColors : other.heroColors,
      numberFont: t < 0.5 ? numberFont : other.numberFont,
    );
  }
}

/// All selectable palettes, in picker order.
final List<AppThemeDefinition> appThemes = [
  AppThemeDefinition(
    id: AppThemeId.mpesa,
    chartHues: const [
      ChartHue.aqua,
      ChartHue.blue,
      ChartHue.orange,
      ChartHue.violet,
      ChartHue.magenta,
      ChartHue.yellow
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFF0FA968),
      surface: const Color(0xFFF4F9F6),
      surfaceAlt: Colors.white,
      primary: const Color(0xFF0B7A45),
      onPrimary: Colors.white,
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFF0FA968),
      surface: const Color(0xFF0C1210),
      surfaceAlt: const Color(0xFF16201C),
      primary: const Color(0xFF5BE3A0),
      onPrimary: const Color(0xFF06210F),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF0B6E3F),
      expense: Color(0xFFC62839),
      warning: Color(0xFF9A5B00),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFF7CF0B4),
      expense: Color(0xFFFF9AA4),
      warning: Color(0xFFFFD27A),
    ),
  ),
  AppThemeDefinition(
    id: AppThemeId.savannah,
    chartHues: const [
      ChartHue.orange,
      ChartHue.blue,
      ChartHue.aqua,
      ChartHue.yellow,
      ChartHue.magenta,
      ChartHue.violet
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFFC77B3F),
      surface: const Color(0xFFFBF6EE),
      surfaceAlt: Colors.white,
      primary: const Color(0xFF8A4B1F),
      onPrimary: Colors.white,
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFFC77B3F),
      surface: const Color(0xFF17120E),
      surfaceAlt: const Color(0xFF241C16),
      primary: const Color(0xFFE8A87C),
      onPrimary: const Color(0xFF241208),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF1D6B47),
      expense: Color(0xFFB3261E),
      warning: Color(0xFF8A5300),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFF8FE3B8),
      expense: Color(0xFFFF9D9E),
      warning: Color(0xFFFFD08A),
    ),
  ),
  AppThemeDefinition(
    id: AppThemeId.midnight,
    chartHues: const [
      ChartHue.violet,
      ChartHue.orange,
      ChartHue.blue,
      ChartHue.aqua,
      ChartHue.yellow,
      ChartHue.magenta
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFF4C6EF5),
      surface: const Color(0xFFF4F7FC),
      surfaceAlt: Colors.white,
      primary: const Color(0xFF2B4BC8),
      onPrimary: Colors.white,
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFF4C6EF5),
      surface: const Color(0xFF0B1020),
      surfaceAlt: const Color(0xFF151C2E),
      primary: const Color(0xFF93A9FF),
      onPrimary: const Color(0xFF0B1020),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF1B6B47),
      expense: Color(0xFFB3261E),
      warning: Color(0xFF8A5300),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFF8FE3B8),
      expense: Color(0xFFFF9D9E),
      warning: Color(0xFFFFD08A),
    ),
  ),
  AppThemeDefinition(
    id: AppThemeId.coral,
    chartHues: const [
      ChartHue.magenta,
      ChartHue.blue,
      ChartHue.orange,
      ChartHue.aqua,
      ChartHue.yellow,
      ChartHue.violet
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFFF26B5E),
      surface: const Color(0xFFFFF7F5),
      surfaceAlt: Colors.white,
      primary: const Color(0xFFC2412F),
      onPrimary: Colors.white,
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFFF26B5E),
      surface: const Color(0xFF1A1013),
      surfaceAlt: const Color(0xFF2A1B1E),
      primary: const Color(0xFFFFA08E),
      onPrimary: const Color(0xFF2A0F0B),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF1B6B47),
      expense: Color(0xFFB3261E),
      warning: Color(0xFF8A5300),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFFA8DDBE),
      expense: Color(0xFFFFA8A8),
      warning: Color(0xFFFCD48A),
    ),
  ),
  AppThemeDefinition(
    id: AppThemeId.mono,
    chartHues: const [
      ChartHue.blue,
      ChartHue.orange,
      ChartHue.aqua,
      ChartHue.yellow,
      ChartHue.magenta,
      ChartHue.green
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFF3F3F46),
      surface: const Color(0xFFFAFAF9),
      surfaceAlt: Colors.white,
      primary: const Color(0xFF3F3F46),
      onPrimary: Colors.white,
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFF3F3F46),
      surface: const Color(0xFF111111),
      surfaceAlt: const Color(0xFF1C1C1C),
      primary: const Color(0xFFD4D4D8),
      onPrimary: const Color(0xFF111111),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF2F6B4F),
      expense: Color(0xFF9E2B2B),
      warning: Color(0xFF8A6100),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFFA7D8BC),
      expense: Color(0xFFF0A8A8),
      warning: Color(0xFFE8C88A),
    ),
  ),
  AppThemeDefinition(
    id: AppThemeId.terminal,
    chartHues: const [
      ChartHue.yellow,
      ChartHue.blue,
      ChartHue.orange,
      ChartHue.aqua,
      ChartHue.violet,
      ChartHue.magenta
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFFFFB000),
      surface: const Color(0xFFF7F3E8),
      surfaceAlt: const Color(0xFFFFFDF6),
      primary: const Color(0xFF8A5000),
      onPrimary: const Color(0xFFFFFFFF),
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFFFFB000),
      surface: const Color(0xFF050505),
      surfaceAlt: const Color(0xFF121212),
      primary: const Color(0xFFFFB000),
      onPrimary: const Color(0xFF1A1000),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF146C2E),
      expense: Color(0xFFB3261E),
      warning: Color(0xFF7A5200),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFF4ADE80),
      expense: Color(0xFFFF7A7A),
      warning: Color(0xFFFFD54A),
    ),
    heroColors: const [Color(0xFF5C3D00), Color(0xFF141100)],
    numberFont: 'monospace',
  ),
  AppThemeDefinition(
    id: AppThemeId.bullBear,
    chartHues: const [
      ChartHue.green,
      ChartHue.blue,
      ChartHue.orange,
      ChartHue.aqua,
      ChartHue.yellow,
      ChartHue.magenta
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFF00C805),
      surface: const Color(0xFFFFFFFF),
      surfaceAlt: const Color(0xFFF5F7F6),
      primary: const Color(0xFF00703C),
      onPrimary: const Color(0xFFFFFFFF),
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFF00C805),
      surface: const Color(0xFF000000),
      surfaceAlt: const Color(0xFF16181A),
      primary: const Color(0xFF2EE06B),
      onPrimary: const Color(0xFF00210D),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF006B35),
      expense: Color(0xFFC0271A),
      warning: Color(0xFF8A5300),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFF2EE06B),
      expense: Color(0xFFFF6F5C),
      warning: Color(0xFFFFC94D),
    ),
    heroColors: const [Color(0xFF0B5D33), Color(0xFF07140D)],
  ),
  AppThemeDefinition(
    id: AppThemeId.ledger,
    chartHues: const [
      ChartHue.blue,
      ChartHue.orange,
      ChartHue.aqua,
      ChartHue.yellow,
      ChartHue.magenta,
      ChartHue.green
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFF1E3A8A),
      surface: const Color(0xFFF5EFDC),
      surfaceAlt: const Color(0xFFFBF7EA),
      primary: const Color(0xFF1E3A8A),
      onPrimary: const Color(0xFFFFFFFF),
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFF1E3A8A),
      surface: const Color(0xFF12141C),
      surfaceAlt: const Color(0xFF1C1F2B),
      primary: const Color(0xFFA9BCF5),
      onPrimary: const Color(0xFF0E1428),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF1B5E3A),
      expense: Color(0xFF9E1F1F),
      warning: Color(0xFF7A4E00),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFF8FD6AE),
      expense: Color(0xFFFF9E94),
      warning: Color(0xFFF2CC80),
    ),
    heroColors: const [Color(0xFF2A4A8A), Color(0xFF14264A)],
    headingFont: 'serif',
  ),
  AppThemeDefinition(
    id: AppThemeId.wealth,
    chartHues: const [
      ChartHue.yellow,
      ChartHue.blue,
      ChartHue.orange,
      ChartHue.aqua,
      ChartHue.violet,
      ChartHue.magenta
    ],
    light: _scheme(
      brightness: Brightness.light,
      seed: const Color(0xFFC9A227),
      surface: const Color(0xFFFAF8F2),
      surfaceAlt: const Color(0xFFFFFFFF),
      primary: const Color(0xFF14285A),
      onPrimary: const Color(0xFFFFFFFF),
    ),
    dark: _scheme(
      brightness: Brightness.dark,
      seed: const Color(0xFFC9A227),
      surface: const Color(0xFF0A1128),
      surfaceAlt: const Color(0xFF131C3A),
      primary: const Color(0xFFE3BC5C),
      onPrimary: const Color(0xFF1A1400),
    ),
    lightSemantic: const SemanticColors(
      income: Color(0xFF1B6B47),
      expense: Color(0xFFB3261E),
      warning: Color(0xFF8A5300),
    ),
    darkSemantic: const SemanticColors(
      income: Color(0xFF8FE3B8),
      expense: Color(0xFFFF9D9E),
      warning: Color(0xFFFFC46B),
    ),
    heroColors: const [Color(0xFF1B2F5C), Color(0xFF6B5310)],
  ),
];

AppThemeDefinition themeById(AppThemeId id) => appThemes.firstWhere(
      (t) => t.id == id,
      orElse: () => appThemes.first,
    );

/// Brand colour and semantic colours that adapt to light/dark/theme.
///
/// [brand] and [chart] are fixed brand assets (the M-Pesa green sign-off and
/// the categorical palette); [income]/[expense]/[warning] follow the selected
/// [AppThemeId] so screens keep their meaning in every palette.
class AppColors {
  static const brand = Color(0xFF0FA968);

  static bool _dark(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark;

  static AppStyle _style(BuildContext c) {
    final theme = Theme.of(c);
    return theme.extension<AppStyle>() ??
        AppStyle(
          semantic: themeById(activeThemeId)
              .semantic(theme.brightness, colorBlindSafe: _colorBlindSafe),
          chart: themeById(activeThemeId).chart(theme.brightness),
        );
  }

  static Color income(BuildContext c) => _style(c).semantic.income;
  static Color expense(BuildContext c) => _style(c).semantic.expense;
  static Color fees(BuildContext c) => _style(c).semantic.warning;
  static Color warning(BuildContext c) => _style(c).semantic.warning;

  /// Font family for money amounts, or null for the default. Safe to pass to
  /// [TextStyle.copyWith], which ignores null.
  static String? numberFont(BuildContext c) => _style(c).numberFont;

  /// Text and icon colour on [hero].
  static Color onHero(BuildContext c) =>
      // Without its own gradient a theme uses the green one below, which is
      // dark in dark mode, where onPrimary is dark too.
      _style(c).heroColors == null && !_dark(c)
          ? Theme.of(c).colorScheme.onPrimary
          : Colors.white;

  /// Label colour for a button filled with [onHero].
  static Color heroAction(BuildContext c) =>
      _style(c).heroColors?.first ??
      (_dark(c) ? const Color(0xFF0A3F44) : Theme.of(c).colorScheme.primary);

  /// Glow under hero surfaces.
  static Color heroShadow(BuildContext c) =>
      _style(c).heroColors?.first ?? brand;

  /// Colour of the [i]-th series or slice in a chart, from the theme's
  /// palette. Anything past the palette is neutral rather than a repeat.
  static Color series(BuildContext c, int i) {
    final palette = _style(c).chart;
    return i < palette.length ? palette[i] : Theme.of(c).colorScheme.outline;
  }

  /// Fixed colours for category icons and other non-chart accents.
  static const chart = [
    Color(0xFF12B886), // emerald
    Color(0xFFFF9F1C), // orange
    Color(0xFF4C6EF5), // indigo
    Color(0xFFF06595), // pink
    Color(0xFF7950F2), // violet
    Color(0xFF15AABF), // cyan
    Color(0xFFFAB005), // amber
    Color(0xFF82C91E), // lime
    Color(0xFFFF6B6B), // coral
    Color(0xFF868E96), // slate
  ];

  static LinearGradient hero(BuildContext c) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _style(c).heroColors ??
            (_dark(c)
                ? const [Color(0xFF0E7A52), Color(0xFF0A3F44)]
                : const [Color(0xFF14C27A), Color(0xFF0B7C80)]),
      );
}

/// Builds a Material 3 scheme around a palette seed, with hand-picked surface
/// tones so every theme keeps its own character in light and dark.
ColorScheme _scheme({
  required Brightness brightness,
  required Color seed,
  required Color surface,
  required Color surfaceAlt,
  required Color primary,
  required Color onPrimary,
}) {
  final base = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final dark = brightness == Brightness.dark;
  final onSurface = dark ? const Color(0xFFE7EBE8) : const Color(0xFF101B17);
  final onSurfaceVariant =
      dark ? const Color(0xFFB6C1BB) : const Color(0xFF4A5750);
  final outline = dark ? const Color(0xFF4A554F) : const Color(0xFF78847D);
  final outlineVariant =
      dark ? const Color(0xFF2C3530) : const Color(0xFFD5DDD7);
  final container = Color.lerp(primary, surface, dark ? 0.86 : 0.90)!;

  return base.copyWith(
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: container,
    onPrimaryContainer: dark ? const Color(0xFFE7EBE8) : primary,
    surface: surface,
    surfaceContainerLowest: surface,
    surfaceContainerLow: surfaceAlt,
    surfaceContainer: surfaceAlt,
    surfaceContainerHigh: surfaceAlt,
    surfaceContainerHighest: surfaceAlt,
    onSurface: onSurface,
    onSurfaceVariant: onSurfaceVariant,
    outline: outline,
    outlineVariant: outlineVariant,
    surfaceTint: primary,
  );
}

/// Applies the app's shared typography, surfaces, controls and styling on top
/// of a [ColorScheme].
ThemeData _decorate(
    ColorScheme scheme, AppThemeDefinition palette, bool colorBlindSafe) {
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final heading = palette.headingFont;
  // Equal-width digits everywhere, so amounts line up in lists and do not
  // jitter while counting. Text styles inherit this from the theme.
  TextStyle? tabular(TextStyle? s) =>
      s?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  final raw = base.textTheme;
  final figures = TextTheme(
    displayLarge: tabular(raw.displayLarge),
    displayMedium: tabular(raw.displayMedium),
    displaySmall: tabular(raw.displaySmall),
    headlineLarge: tabular(raw.headlineLarge),
    headlineMedium: tabular(raw.headlineMedium),
    headlineSmall: tabular(raw.headlineSmall),
    titleLarge: tabular(raw.titleLarge),
    titleMedium: tabular(raw.titleMedium),
    titleSmall: tabular(raw.titleSmall),
    bodyLarge: tabular(raw.bodyLarge),
    bodyMedium: tabular(raw.bodyMedium),
    bodySmall: tabular(raw.bodySmall),
    labelLarge: tabular(raw.labelLarge),
    labelMedium: tabular(raw.labelMedium),
    labelSmall: tabular(raw.labelSmall),
  );
  final text = figures.copyWith(
    headlineLarge: figures.headlineLarge?.copyWith(fontFamily: heading),
    headlineMedium: figures.headlineMedium?.copyWith(fontFamily: heading),
    headlineSmall: figures.headlineSmall?.copyWith(fontFamily: heading),
    titleLarge: figures.titleLarge?.copyWith(fontFamily: heading),
    titleMedium: figures.titleMedium?.copyWith(fontFamily: heading),
  );
  final dark = scheme.brightness == Brightness.dark;

  return base.copyWith(
    extensions: [
      AppStyle(
        semantic:
            palette.semantic(scheme.brightness, colorBlindSafe: colorBlindSafe),
        chart: palette.chart(scheme.brightness),
        heroColors: palette.heroColors,
        numberFont: palette.numberFont,
      ),
    ],
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium
          ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineSmall: text.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleLarge: text.titleLarge
          ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      titleTextStyle: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
          letterSpacing: -0.2),
    ),
    cardTheme: CardThemeData(
      elevation: dark ? 0 : AppCard.elevation,
      shadowColor: AppCard.shadow,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppCard.radius),
        side: dark ? BorderSide(color: scheme.outlineVariant) : BorderSide.none,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 70,
      elevation: 0,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      backgroundColor: scheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: dark ? 0.28 : 0.16),
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          )),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primary.withValues(alpha: dark ? 0.28 : 0.16),
      labelType: NavigationRailLabelType.all,
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      showDragHandle: true,
      backgroundColor: scheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.35), space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// The palette selected by the app. [ThemeController] keeps this in sync so
/// [buildTheme] (which builds MaterialApp in main.dart) can repaint the whole
/// app when the user picks a theme, without a second call site.
AppThemeId _selectedTheme = AppThemeId.mpesa;

bool _colorBlindSafe = false;

/// The palette [buildTheme] uses when no explicit [theme] is passed.
AppThemeId get activeThemeId => _selectedTheme;

/// Builds the light or dark [ThemeData] for [theme] (default: active palette).
///
/// [dynamicScheme] is an optional Material You override; see
/// [dynamicColorScheme].
ThemeData buildTheme(
  Brightness brightness, {
  AppThemeId? theme,
  ColorScheme? dynamicScheme,
  bool? colorBlindSafe,
}) {
  final id = theme ?? _selectedTheme;
  final palette = themeById(id);
  final scheme = dynamicScheme ?? palette.scheme(brightness);
  return _decorate(scheme, palette, colorBlindSafe ?? _colorBlindSafe);
}

/// Builds [theme]'s [brightness] [ThemeData] explicitly.
ThemeData buildThemeFor(AppThemeId theme, Brightness brightness) =>
    buildTheme(brightness, theme: theme);

/// Hook for Android 12+ Material You theming.
///
/// [buildTheme] already accepts an optional [dynamicScheme]; [main] passes the
/// platform scheme from `DynamicColorBuilder` when the user enables Dynamic
/// Color, so this helper is retained for callers that resolve it elsewhere.
ColorScheme? dynamicColorScheme() => null;

/// Holds the user's theme choice and persists it.
class ThemeController extends ChangeNotifier {
  static const _modeKey = 'theme_mode';
  static const _themeKey = 'theme_id';
  static const _useDynamicKey = 'theme_dynamic_color';
  static const _colorBlindKey = 'theme_color_blind';

  ThemeMode _mode = ThemeMode.system;
  AppThemeId _theme = AppThemeId.mpesa;
  bool _useDynamicColor = false;

  ThemeMode get mode => _mode;
  AppThemeId get theme => _theme;
  bool get useDynamicColor => _useDynamicColor;
  bool get colorBlindSafe => _colorBlindSafe;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final m = prefs.getInt(_modeKey);
    if (m != null && m >= 0 && m < ThemeMode.values.length) {
      _mode = ThemeMode.values[m];
    }
    final t = prefs.getInt(_themeKey);
    if (t != null && t >= 0 && t < appThemes.length) {
      _theme = appThemes[t].id;
    }
    _useDynamicColor = prefs.getBool(_useDynamicKey) ?? false;
    _selectedTheme = _theme;
    _colorBlindSafe = prefs.getBool(_colorBlindKey) ?? false;
    notifyListeners();
  }

  Future<void> setMode(ThemeMode m) async {
    _mode = m;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_modeKey, m.index);
  }

  Future<void> setTheme(AppThemeId id) async {
    final next = appThemes.any((t) => t.id == id) ? id : AppThemeId.mpesa;
    _theme = next;
    _selectedTheme = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeKey, appThemes.indexWhere((t) => t.id == next));
  }

  Future<void> setUseDynamicColor(bool value) async {
    _useDynamicColor = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useDynamicKey, value);
  }

  Future<void> setColorBlindSafe(bool value) async {
    _colorBlindSafe = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_colorBlindKey, value);
  }

  /// Light and dark [ThemeData] for the current palette.
  ThemeData get lightTheme => buildTheme(Brightness.light, theme: _theme);
  ThemeData get darkTheme => buildTheme(Brightness.dark, theme: _theme);
}

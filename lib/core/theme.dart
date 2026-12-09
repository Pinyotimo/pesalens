import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// The selectable colour palettes. Each carries a complete light and dark
/// [ColorScheme] plus semantic colours that are checked for WCAG AA in
/// test/theme_test.dart.
enum AppThemeId {
  mpesa(
      'Mpesa Green', 'M-Pesa green with cool teal accents', Color(0xFF0FA968)),
  savannah('Savannah', 'Warm sand, clay and burnt sienna', Color(0xFFC77B3F)),
  midnight('Midnight', 'Deep navy with a cool blue glow', Color(0xFF4C6EF5)),
  coral('Coral', 'Soft coral, blush and deep rose', Color(0xFFF26B5E)),
  mono('Mono', 'Greyscale, calm and low-chroma', Color(0xFF3F3F46));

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
  });

  final AppThemeId id;
  final ColorScheme light;
  final ColorScheme dark;
  final SemanticColors lightSemantic;
  final SemanticColors darkSemantic;

  ColorScheme scheme(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  SemanticColors semantic(Brightness brightness) =>
      brightness == Brightness.dark ? darkSemantic : lightSemantic;

  Color color(Brightness brightness, SemanticRole role) =>
      semantic(brightness).resolve(role);
}

/// All selectable palettes, in picker order.
final List<AppThemeDefinition> appThemes = [
  AppThemeDefinition(
    id: AppThemeId.mpesa,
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

  static AppThemeDefinition get _theme => themeById(activeThemeId);

  static Color income(BuildContext c) =>
      _theme.semantic(Theme.of(c).brightness).income;
  static Color expense(BuildContext c) =>
      _theme.semantic(Theme.of(c).brightness).expense;
  static Color fees(BuildContext c) =>
      _theme.semantic(Theme.of(c).brightness).warning;
  static Color warning(BuildContext c) =>
      _theme.semantic(Theme.of(c).brightness).warning;

  /// Vivid, distinguishable palette used for categories and charts.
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
        colors: _dark(c)
            ? const [Color(0xFF0E7A52), Color(0xFF0A3F44)]
            : const [Color(0xFF14C27A), Color(0xFF0B7C80)],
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
ThemeData _decorate(ColorScheme scheme) {
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final text = base.textTheme;
  final dark = scheme.brightness == Brightness.dark;

  return base.copyWith(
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
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.35)),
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
}) {
  final id = theme ?? _selectedTheme;
  final palette = themeById(id);
  final scheme = dynamicScheme ?? palette.scheme(brightness);
  return _decorate(scheme);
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

  ThemeMode _mode = ThemeMode.system;
  AppThemeId _theme = AppThemeId.mpesa;
  bool _useDynamicColor = false;

  ThemeMode get mode => _mode;
  AppThemeId get theme => _theme;
  bool get useDynamicColor => _useDynamicColor;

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

  /// Light and dark [ThemeData] for the current palette.
  ThemeData get lightTheme => buildTheme(Brightness.light, theme: _theme);
  ThemeData get darkTheme => buildTheme(Brightness.dark, theme: _theme);
}

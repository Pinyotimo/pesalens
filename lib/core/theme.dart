import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Width breakpoints used across the app.
class Breakpoints {
  static const double compact = 600; // phones: bottom navigation bar
  static const double medium = 840; // tablets: rail + 2-column content
  static const double maxContent = 900; // content never stretches past this
}

/// Brand + semantic colours that adapt to light/dark.
class AppColors {
  static const brand = Color(0xFF0FA968);

  static bool _dark(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark;

  static Color income(BuildContext c) =>
      _dark(c) ? const Color(0xFF5BE3A0) : const Color(0xFF12935A);
  static Color expense(BuildContext c) =>
      _dark(c) ? const Color(0xFFFF7A85) : const Color(0xFFD6334A);
  static Color fees(BuildContext c) =>
      _dark(c) ? const Color(0xFFFFC857) : const Color(0xFFE08600);
  static Color warning(BuildContext c) =>
      _dark(c) ? const Color(0xFFFFB84D) : const Color(0xFFE08600);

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

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.brand,
    brightness: brightness,
  ).copyWith(
    surface: dark ? const Color(0xFF0C1210) : const Color(0xFFF4F9F6),
    surfaceContainerLowest: dark ? const Color(0xFF0A0F0D) : Colors.white,
    surfaceContainerLow:
        dark ? const Color(0xFF111917) : const Color(0xFFF9FCFA),
    surfaceContainer: dark ? const Color(0xFF16201C) : Colors.white,
    surfaceContainerHigh:
        dark ? const Color(0xFF1C2823) : const Color(0xFFEEF5F1),
    surfaceContainerHighest:
        dark ? const Color(0xFF23312B) : const Color(0xFFE3EEE8),
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final text = base.textTheme;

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

/// Holds the user's theme choice and persists it.
class ThemeController extends ChangeNotifier {
  static const _key = 'theme_mode';
  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final i = prefs.getInt(_key);
    if (i != null && i >= 0 && i < ThemeMode.values.length) {
      _mode = ThemeMode.values[i];
      notifyListeners();
    }
  }

  Future<void> setMode(ThemeMode m) async {
    _mode = m;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, m.index);
  }
}

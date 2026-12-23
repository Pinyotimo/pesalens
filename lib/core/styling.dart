import 'package:flutter/material.dart';

/// 4pt spacing scale used by new primitives and screens.
///
/// Keep new layouts on this scale so cards, sections and screen gutters line
/// up. Existing screens may still use literal values while they migrate.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// Horizontal gutter for phone layouts.
  static const double screen = lg;

  /// Horizontal gutter for tablets/wide layouts.
  static const double screenWide = xxl;

  static const EdgeInsets screenPadding =
      EdgeInsets.symmetric(horizontal: screen);
  static const EdgeInsets screenPaddingWide =
      EdgeInsets.symmetric(horizontal: screenWide);
  static const EdgeInsets card = EdgeInsets.all(lg);
  static const EdgeInsets tight = EdgeInsets.all(sm);
}

/// Corner radii shared by cards, inputs and sheets.
abstract final class AppRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 28;
  static const double pillRadius = 999;

  static BorderRadius get card => BorderRadius.circular(md);
  static BorderRadius get small => BorderRadius.circular(sm);
  static BorderRadius get pill => BorderRadius.circular(pillRadius);
}

/// Roles for the app's type scale. Colours are intentionally not set here:
/// text inherits the theme's colour so light/dark and future themes stay correct.
enum AppTextRole { display, headline, title, body, label, caption }

abstract final class AppText {
  /// Resolves a role from [theme] with a consistent size/weight/letter-spacing.
  ///
  /// Sizes follow a 32/26/22/16/14/12 scale; text scaling still applies on
  /// top because the returned style is used by Material's default scaler.
  static TextStyle of(ThemeData theme, AppTextRole role) {
    final base = switch (role) {
          AppTextRole.display => theme.textTheme.displayLarge,
          AppTextRole.headline => theme.textTheme.headlineMedium,
          AppTextRole.title => theme.textTheme.titleLarge,
          AppTextRole.body => theme.textTheme.bodyLarge,
          AppTextRole.label => theme.textTheme.labelLarge,
          AppTextRole.caption => theme.textTheme.bodySmall,
        } ??
        const TextStyle();

    return switch (role) {
      AppTextRole.display => base.copyWith(
          fontSize: 32,
          height: 1.1,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      AppTextRole.headline => base.copyWith(
          fontSize: 26,
          height: 1.15,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      AppTextRole.title => base.copyWith(
          fontSize: 22,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      AppTextRole.body => base.copyWith(
          fontSize: 16,
          height: 1.4,
          fontWeight: FontWeight.w400,
        ),
      AppTextRole.label => base.copyWith(
          fontSize: 14,
          height: 1.3,
          fontWeight: FontWeight.w600,
        ),
      AppTextRole.caption => base.copyWith(
          fontSize: 12,
          height: 1.3,
          fontWeight: FontWeight.w500,
        ),
    };
  }
}

/// Card surface, padding and border tokens.
abstract final class AppCard {
  static const double radius = AppRadius.md;

  /// Light mode lifts cards with a soft shadow; dark mode outlines them.
  static const double elevation = 2;
  static const Color shadow = Color(0x1F000000);
  static const EdgeInsets padding = EdgeInsets.all(AppSpacing.lg);

  static Color background(ThemeData theme) =>
      theme.colorScheme.surfaceContainer;

  static BorderSide border(ThemeData theme) =>
      theme.brightness == Brightness.dark
          ? BorderSide(color: theme.colorScheme.outlineVariant)
          : BorderSide.none;

  static BoxDecoration decoration(ThemeData theme) => BoxDecoration(
        color: background(theme),
        borderRadius: BorderRadius.circular(radius),
        border: theme.brightness == Brightness.dark
            ? Border.fromBorderSide(border(theme))
            : null,
        boxShadow: theme.brightness == Brightness.dark
            ? null
            : const [
                BoxShadow(color: shadow, blurRadius: 6, offset: Offset(0, 2)),
              ],
      );
}

/// Durations, curves and reduced-motion behaviour.
///
/// Every duration is 150-400 ms. [reduced] reads
/// `MediaQuery.disableAnimations`, so users who ask for no animation get the
/// final state immediately instead of a fade/slide.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 200);
  static const Duration enter = Duration(milliseconds: 240);
  static const Duration moderate = Duration(milliseconds: 300);
  static const Duration slow = Duration(milliseconds: 400);
  static const Duration shimmer = Duration(milliseconds: 400);

  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve easeIn = Curves.easeInCubic;
  static const Curve standard = Curves.easeInOut;

  static const int staggerStepMs = 40;
  static const int maxStaggerIndex = 6;

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [normal] when animation is allowed, zero otherwise.
  static Duration duration(BuildContext context, Duration normal) =>
      reduced(context) ? Duration.zero : normal;

  /// Delay before the [index]-th item starts, capped so long lists do not
  /// stay hidden for longer than the motion budget.
  static Duration staggerDelay(int index, {int stepMs = staggerStepMs}) {
    final steps =
        index < 0 ? 0 : (index > maxStaggerIndex ? maxStaggerIndex : index);
    return Duration(milliseconds: steps * stepMs);
  }
}

/// Minimum touch size (48dp) and button padding for new interactive primitives.
abstract final class AppTouch {
  static const double minimum = 48;

  static final ButtonStyle button = ButtonStyle(
    minimumSize: WidgetStatePropertyAll<Size?>(const Size(minimum, minimum)),
    padding: WidgetStatePropertyAll<EdgeInsetsGeometry?>(
      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    ),
    tapTargetSize: MaterialTapTargetSize.padded,
  );
}

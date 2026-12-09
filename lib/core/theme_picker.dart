import 'package:flutter/material.dart';
import 'theme.dart';

/// A picker for the app's selectable colour themes.
///
/// Each tile shows a live light/dark preview and the theme's semantic colours,
/// and writes the choice through [ThemeController.setTheme], which persists it
/// and notifies listeners so [MaterialApp] repaints immediately.
class ThemePicker extends StatelessWidget {
  final ThemeController controller;
  final bool showDescriptions;

  const ThemePicker({
    super.key,
    required this.controller,
    this.showDescriptions = true,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selected = controller.theme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final theme in appThemes)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ThemeTile(
                  definition: theme,
                  selected: theme.id == selected,
                  onTap: () => controller.setTheme(theme.id),
                  showDescription: showDescriptions,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ThemeTile extends StatelessWidget {
  final AppThemeDefinition definition;
  final bool selected;
  final VoidCallback onTap;
  final bool showDescription;

  const _ThemeTile({
    required this.definition,
    required this.selected,
    required this.onTap,
    this.showDescription = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = definition;

    return Semantics(
      label: '${t.id.label} colour theme, '
          '${selected ? 'selected' : 'not selected'}',
      child: Material(
        color: selected ? cs.primaryContainer : cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                _Preview(definition: t),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.id.label,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      if (showDescription)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            t.id.blurb,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded, color: cs.primary, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two swatches showing the same palette in light and dark.
class _Preview extends StatelessWidget {
  final AppThemeDefinition definition;

  const _Preview({required this.definition});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 60,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Swatch(scheme: definition.light, icon: Icons.light_mode_rounded),
          const SizedBox(width: 4),
          _Swatch(scheme: definition.dark, icon: Icons.dark_mode_rounded),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final ColorScheme scheme;
  final IconData icon;

  const _Swatch({required this.scheme, required this.icon});

  @override
  Widget build(BuildContext context) => Container(
        width: 28,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: scheme.onPrimary, size: 18),
      );
}

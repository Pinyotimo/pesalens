import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/widgets.dart';

/// Persistence for the first-run checklist and one-off contextual tips.
abstract final class GuidanceStore {
  static const checklistDismissedKey = 'guidance_checklist_dismissed';
  static const _tipPrefix = 'guidance_tip_';

  static Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      // Guidance is cosmetic: never let storage trouble break a screen.
      return null;
    }
  }

  static Future<bool> checklistDismissed() async =>
      (await _prefs())?.getBool(checklistDismissedKey) ?? false;

  static Future<void> dismissChecklist() async =>
      (await SharedPreferences.getInstance())
          .setBool(checklistDismissedKey, true);

  static Future<bool> tipDismissed(String id) async =>
      (await _prefs())?.getBool('$_tipPrefix$id') ?? false;

  static Future<void> dismissTip(String id) async =>
      (await _prefs())?.setBool('$_tipPrefix$id', true);

  /// A theme counts as picked once the user has stored a theme or mode.
  static Future<bool> themePicked() async {
    final p = await _prefs();
    return p != null &&
        (p.containsKey('theme_id') || p.containsKey('theme_mode'));
  }
}

/// One checklist row.
class ChecklistStep {
  const ChecklistStep({
    required this.id,
    required this.icon,
    required this.titleKey,
    required this.hintKey,
    required this.done,
    required this.onTap,
    this.optional = false,
  });

  final String id;
  final IconData icon;
  final String titleKey;
  final String hintKey;
  final bool done;
  final bool optional;
  final VoidCallback onTap;
}

/// Dismissible first-run checklist with a progress bar. Optional steps do not
/// count towards the total.
class FirstRunChecklist extends StatelessWidget {
  const FirstRunChecklist({
    super.key,
    required this.steps,
    required this.onDismiss,
  });

  final List<ChecklistStep> steps;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final required = steps.where((e) => !e.optional).toList();
    final done = required.where((e) => e.done).length;
    final allDone = done == required.length;
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(s.t('checklist.title'),
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            IconButton(
              tooltip: s.t('checklist.dismiss'),
              constraints: const BoxConstraints(
                  minWidth: AppTouch.minimum, minHeight: AppTouch.minimum),
              icon: const Icon(Icons.close_rounded),
              onPressed: onDismiss,
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Semantics(
              label: s.f('checklist.progress',
                  {'done': '$done', 'total': '${required.length}'}),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(
                      begin: 0,
                      end: required.isEmpty ? 1 : done / required.length),
                  duration: AppMotion.duration(context, AppMotion.moderate),
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v,
                    minHeight: 6,
                    backgroundColor: cs.surfaceContainerHighest,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            allDone
                ? s.t('checklist.allDone')
                : s.f('checklist.progress',
                    {'done': '$done', 'total': '${required.length}'}),
            style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          for (final step in steps) _row(context, step),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, ChecklistStep step) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      key: ValueKey('checklist-${step.id}'),
      borderRadius: BorderRadius.circular(12),
      onTap: step.done ? null : step.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTouch.minimum),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(children: [
            Icon(
              step.done
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: step.done ? cs.primary : cs.outline,
              semanticLabel: step.done ? s.t('checklist.completed') : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.optional
                        ? '${s.t(step.titleKey)} (${s.t('checklist.optional')})'
                        : s.t(step.titleKey),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: step.done ? TextDecoration.lineThrough : null,
                      color: step.done ? cs.onSurfaceVariant : null,
                    ),
                  ),
                  Text(s.t(step.hintKey),
                      style: TextStyle(
                          fontSize: 12.5, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            if (!step.done) const Icon(Icons.chevron_right_rounded, size: 20),
          ]),
        ),
      ),
    );
  }
}

/// A one-line tip that remembers when it was dismissed.
class ContextTip extends StatefulWidget {
  const ContextTip({
    super.key,
    required this.id,
    required this.messageKey,
    this.icon = Icons.lightbulb_outline_rounded,
  });

  final String id;
  final String messageKey;
  final IconData icon;

  @override
  State<ContextTip> createState() => _ContextTipState();
}

class _ContextTipState extends State<ContextTip> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    GuidanceStore.tipDismissed(widget.id).then((d) {
      if (mounted && !d) setState(() => _show = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        color: cs.secondaryContainer,
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(children: [
          Icon(widget.icon, color: cs.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(s.t(widget.messageKey),
                style: TextStyle(color: cs.onSecondaryContainer)),
          ),
          TextButton(
            style: AppTouch.button,
            onPressed: () {
              setState(() => _show = false);
              GuidanceStore.dismissTip(widget.id);
            },
            child: Text(s.t('tip.gotIt')),
          ),
        ]),
      ),
    );
  }
}

/// Page route with a short fade-and-rise transition that is skipped when the
/// user asks for reduced motion.
Route<T> appRoute<T>(Widget Function(BuildContext) builder) =>
    _AppPageRoute<T>(builder);

class _AppPageRoute<T> extends MaterialPageRoute<T> {
  _AppPageRoute(WidgetBuilder builder) : super(builder: builder);

  @override
  Duration get transitionDuration => AppMotion.moderate;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    if (AppMotion.reduced(context)) return child;
    final curved = CurvedAnimation(parent: animation, curve: AppMotion.easeOut);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.03), end: Offset.zero)
            .animate(curved),
        child: child,
      ),
    );
  }
}

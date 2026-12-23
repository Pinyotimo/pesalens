import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'insight_models.dart';

/// One insight card. Local content is labelled "computed on this device";
/// AI-rewritten content carries an explicit "AI-generated · not financial
/// advice" note. Users can dismiss the card and vote on its usefulness.
///
/// Severity is signalled by an icon, a text label and a tinted accent — not
/// by colour alone — so the cards still read in greyscale, at large text and
/// for screen readers.
class InsightCard extends StatelessWidget {
  final Insight insight;
  final VoidCallback? onDismiss;
  final VoidCallback? onHelpful;
  final VoidCallback? onNotHelpful;
  final String? reaction; // 'up', 'down' or null
  final bool busy;

  const InsightCard({
    super.key,
    required this.insight,
    this.onDismiss,
    this.onHelpful,
    this.onNotHelpful,
    this.reaction,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final s = AppStrings.of(context);
    final tone = _toneColor(context, insight.tone);
    final ai = insight.aiGenerated;
    return Semantics(
        container: true,
        label: '${_severityLabel(insight, s)}. ${insight.title}',
        child: SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconBadge(
                    icon: _iconFor(insight.kind),
                    color: tone,
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                insight.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall?.copyWith(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                            ),
                            if (ai) ...[
                              const SizedBox(width: 8),
                              const _AiPill(),
                            ],
                          ],
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _SeverityChip(
                              label: _severityLabel(insight, s),
                              icon: _severityIcon(insight.tone),
                              color: tone,
                            ),
                            Text(
                              ai
                                  ? s.t('aiInsights.card.aiWording')
                                  : s.t('aiInsights.card.local'),
                              style: text.labelSmall?.copyWith(
                                color: ai ? cs.primary : cs.onSurfaceVariant,
                                fontWeight: ai ? FontWeight.w600 : null,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (onDismiss != null)
                    _IconAction(
                      tooltip: s.t('aiInsights.card.dismiss'),
                      icon: Icons.close_rounded,
                      onPressed: busy ? null : onDismiss,
                      selected: false,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                insight.body,
                style: text.bodyMedium?.copyWith(height: 1.4),
              ),
              if (insight.detail != null) ...[
                const SizedBox(height: 6),
                Text(
                  insight.detail!,
                  style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
              if (insight.amount != null || insight.date != null) ...[
                const SizedBox(height: 10),
                _InsightMeta(
                  amount: insight.amount,
                  date: insight.date,
                  tone: tone,
                ),
              ],
              if (ai) ...[
                const SizedBox(height: 10),
                const _AdviceNote(),
              ],
              if (onHelpful != null || onNotHelpful != null) ...[
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 0,
                  children: [
                    Text(
                      s.t('aiInsights.card.rate'),
                      style: text.labelMedium
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    if (onHelpful != null)
                      _IconAction(
                        tooltip: s.t('aiInsights.card.helpful'),
                        icon: reaction == 'up'
                            ? Icons.thumb_up_alt_rounded
                            : Icons.thumb_up_alt_outlined,
                        onPressed: busy ? null : onHelpful,
                        selected: reaction == 'up',
                      ),
                    if (onNotHelpful != null)
                      _IconAction(
                        tooltip: s.t('aiInsights.card.notHelpful'),
                        icon: reaction == 'down'
                            ? Icons.thumb_down_alt_rounded
                            : Icons.thumb_down_alt_outlined,
                        onPressed: busy ? null : onNotHelpful,
                        selected: reaction == 'down',
                      ),
                    Text(
                      ai
                          ? s.t('aiInsights.card.aiCanBeWrong')
                          : s.t('aiInsights.card.tuneLocal'),
                      style:
                          text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ));
  }

  static Color _toneColor(BuildContext context, InsightTone tone) {
    return switch (tone) {
      InsightTone.danger => AppColors.expense(context),
      InsightTone.warning => AppColors.warning(context),
      InsightTone.success => AppColors.income(context),
      InsightTone.info => Theme.of(context).colorScheme.primary,
    };
  }

  static IconData _iconFor(InsightKind kind) => switch (kind) {
        InsightKind.summary => Icons.summarize_rounded,
        InsightKind.overspending => Icons.warning_rounded,
        InsightKind.forecast => Icons.trending_up_rounded,
        InsightKind.unusualTransaction => Icons.report_problem_rounded,
        InsightKind.subscription => Icons.autorenew_rounded,
        InsightKind.feeTip => Icons.receipt_long_rounded,
      };

  static String _severityLabel(Insight insight, AppStrings s) =>
      switch (insight.tone) {
        InsightTone.danger => s.t('aiInsights.sev.danger'),
        InsightTone.warning => s.t('aiInsights.sev.warning'),
        InsightTone.success => s.t('aiInsights.sev.success'),
        InsightTone.info => switch (insight.kind) {
            InsightKind.summary => s.t('aiInsights.sev.summary'),
            InsightKind.overspending => s.t('aiInsights.sev.overspending'),
            InsightKind.forecast => s.t('aiInsights.sev.forecast'),
            InsightKind.unusualTransaction => s.t('aiInsights.sev.unusual'),
            InsightKind.subscription => s.t('aiInsights.sev.subscription'),
            InsightKind.feeTip => s.t('aiInsights.sev.feeTip'),
          },
      };

  static IconData _severityIcon(InsightTone tone) => switch (tone) {
        InsightTone.danger => Icons.warning_rounded,
        InsightTone.warning => Icons.error_outline_rounded,
        InsightTone.success => Icons.check_circle_rounded,
        InsightTone.info => Icons.info_outline_rounded,
      };
}

/// Small text pill that names the severity in words next to its icon, so the
/// cue never depends on colour.
class _SeverityChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _SeverityChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 48 x 48 icon button with a tooltip and a filled state when selected.
class _IconAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;

  const _IconAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        minimumSize: const Size(AppTouch.minimum, AppTouch.minimum),
        padding: EdgeInsets.zero,
        backgroundColor: selected ? cs.primary.withValues(alpha: 0.14) : null,
        foregroundColor: selected ? cs.primary : cs.onSurfaceVariant,
      ),
      icon: Icon(icon, size: 20),
      onPressed: onPressed,
    );
  }
}

class _AiPill extends StatelessWidget {
  const _AiPill();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 13, color: cs.primary),
          const SizedBox(width: 4),
          Text(AppStrings.of(context).t('aiInsights.card.aiPill'),
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: cs.primary)),
        ],
      ),
    );
  }
}

class _AdviceNote extends StatelessWidget {
  const _AdviceNote();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 15, color: cs.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            AppStrings.of(context).t('aiInsights.card.notAdvice'),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
          ),
        ),
      ],
    );
  }
}

class _InsightMeta extends StatelessWidget {
  final double? amount;
  final DateTime? date;
  final Color tone;

  const _InsightMeta({
    required this.amount,
    required this.date,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (amount != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.payments_outlined, size: 16, color: tone),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  ksh(amount!),
                  style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFamily: AppColors.numberFont(context)),
                ),
              ),
            ],
          ),
        if (date != null)
          Text(
            DateFormat('d MMM yyyy').format(date!),
            style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
      ],
    );
  }
}

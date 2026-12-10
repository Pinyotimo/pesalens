import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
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
    final tone = _toneColor(context, insight.tone);
    final ai = insight.aiGenerated;
    return SoftCard(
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
                    Row(
                      children: [
                        _SeverityChip(
                          label: _severityLabel(insight),
                          icon: _severityIcon(insight.tone),
                          color: tone,
                        ),
                        if (ai) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'AI-generated wording',
                              style: text.labelSmall?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ] else ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Local insight · on device',
                              style: text.labelSmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (onDismiss != null)
                _IconAction(
                  tooltip: 'Dismiss insight',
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
            Row(
              children: [
                if (onNotHelpful != null)
                  _IconAction(
                    tooltip: 'Not helpful',
                    icon: Icons.thumb_down_alt_rounded,
                    onPressed: busy ? null : onNotHelpful,
                    selected: reaction == 'down',
                  ),
                if (onHelpful != null) ...[
                  const SizedBox(width: 4),
                  _IconAction(
                    tooltip: 'Helpful',
                    icon: Icons.thumb_up_alt_rounded,
                    onPressed: busy ? null : onHelpful,
                    selected: reaction == 'up',
                  ),
                ],
                const Spacer(),
                Text(
                  insight.aiGenerated
                      ? 'AI answers can be wrong.'
                      : 'Local rules can be tuned in Settings.',
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ],
      ),
    );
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

  static String _severityLabel(Insight insight) => switch (insight.tone) {
        InsightTone.danger => 'Action needed',
        InsightTone.warning => 'Watch',
        InsightTone.success => 'On track',
        InsightTone.info => switch (insight.kind) {
            InsightKind.summary => 'Monthly summary',
            InsightKind.overspending => 'Budget alert',
            InsightKind.forecast => 'Forecast',
            InsightKind.unusualTransaction => 'Unusual payment',
            InsightKind.subscription => 'Subscription',
            InsightKind.feeTip => 'Fee tip',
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
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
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
          Text('AI',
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
            'AI-generated · not financial advice',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontSize: 12,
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
    return Row(
      children: [
        if (amount != null) ...[
          Icon(Icons.attach_money, size: 16, color: tone),
          const SizedBox(width: 4),
          Text(
            ksh(amount!),
            style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
        if (amount != null && date != null) const SizedBox(width: 12),
        if (date != null)
          Text(
            DateFormat('d MMM yyyy').format(date!),
            style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
      ],
    );
  }
}

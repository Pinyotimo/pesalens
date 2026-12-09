import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'insight_models.dart';

/// One insight card. Local content is labelled "computed on this device";
/// AI-rewritten content carries an explicit "AI-generated · not financial
/// advice" note. Users can dismiss the card and vote on its usefulness.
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
    final tone = _toneColor(context, insight.tone);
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
                      children: [
                        Expanded(
                          child: Text(
                            insight.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (insight.aiGenerated) _AiPill(),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      insight.aiGenerated
                          ? 'AI-generated wording'
                          : 'Local insight · on device',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (onDismiss != null)
                IconButton(
                  tooltip: 'Dismiss insight',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: busy ? null : onDismiss,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(insight.body,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(height: 1.35)),
          if (insight.detail != null) ...[
            const SizedBox(height: 6),
            Text(
              insight.detail!,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          if (insight.amount != null || insight.date != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (insight.amount != null) ...[
                  Icon(Icons.attach_money, size: 16, color: tone),
                  const SizedBox(width: 4),
                  Text(
                    ksh(insight.amount!),
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
                if (insight.amount != null && insight.date != null)
                  const SizedBox(width: 12),
                if (insight.date != null)
                  Text(
                    DateFormat('d MMM yyyy').format(insight.date!),
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                const Spacer(),
                if (insight.aiGenerated)
                  const _AdviceNote()
                else
                  Text(
                    'Not financial advice',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
              ],
            ),
          ],
          if (onHelpful != null || onNotHelpful != null) ...[
            const Divider(height: 16),
            Row(
              children: [
                if (onNotHelpful != null)
                  IconButton(
                    tooltip: 'Not helpful',
                    icon: Icon(
                      Icons.thumb_down_alt_rounded,
                      size: 20,
                      color:
                          reaction == 'down' ? cs.primary : cs.onSurfaceVariant,
                    ),
                    onPressed: busy ? null : onNotHelpful,
                  ),
                if (onHelpful != null)
                  IconButton(
                    tooltip: 'Helpful',
                    icon: Icon(
                      Icons.thumb_up_alt_rounded,
                      size: 20,
                      color:
                          reaction == 'up' ? cs.primary : cs.onSurfaceVariant,
                    ),
                    onPressed: busy ? null : onHelpful,
                  ),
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
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.info_outline_rounded, size: 14, color: cs.primary),
        const SizedBox(width: 4),
        Text(
          'AI-generated · not financial advice',
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: cs.primary),
        ),
      ],
    );
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/styling.dart';

/// Shows the exact request that would go to the AI proxy, including the full
/// JSON body, before the user opts in or sends. The primary action is either
/// "Done" (opening the privacy settings) or "Send to AI" (the confirmed send).
class InsightPreviewDialog extends StatelessWidget {
  final String endpoint;
  final Map<String, dynamic> payload;
  final VoidCallback? onSend;

  const InsightPreviewDialog({
    super.key,
    required this.endpoint,
    required this.payload,
    this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final totals = (payload['totals'] as Map?) ?? const {};
    final count = totals['transactions'] ?? 0;
    final income = totals['income'];
    final expenses = totals['expenses'];
    final fees = totals['fees'];

    return AlertDialog(
      insetPadding: const EdgeInsets.all(20),
      title: const _DialogHeader(
        icon: Icons.visibility_outlined,
        title: 'What is sent to AI',
        subtitle: 'Review the exact request before anything leaves this device',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This is the exact JSON body sent when you ask for AI wording. '
              'Nothing is sent until you tap Send to AI.',
              style:
                  Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
            ),
            const SizedBox(height: 14),
            _SectionHeader(
              'Sent with this request',
              Icons.arrow_forward_rounded,
            ),
            _Bullet(
              'Current month totals: income, spending, fees and the number of '
              'transactions.',
              positive: true,
            ),
            _Bullet(
              'Each transaction in the month: date, type, amount, fee, payee, '
              'category and bucket.',
              positive: true,
            ),
            const SizedBox(height: 14),
            _SectionHeader(
              'Never sent',
              Icons.block_outlined,
              color: cs.onSurfaceVariant,
            ),
            _Bullet(
              'Transaction codes, balances, raw SMS text and your notes.',
              positive: false,
            ),
            _Bullet(
              'Any month other than the current one.',
              positive: false,
            ),
            const SizedBox(height: 14),
            _MetaRow(label: 'Endpoint', value: endpoint),
            _MetaRow(
                label: 'Month',
                value: '${payload['month'] ?? '-'} (en-KE, KES)'),
            _MetaRow(label: 'Transactions', value: '$count'),
            _MetaRow(
              label: 'Totals',
              value: 'Income ${_amount(income)} · spent '
                  '${_amount(expenses)} · fees ${_amount(fees)}',
            ),
            const SizedBox(height: 14),
            _SectionHeader('Request body', Icons.code_rounded),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: SelectableText(
                    const JsonEncoder.withIndent('  ').convert(payload),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          height: 1.3,
                        ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'The x-ai-key header is sent with the secret saved on this device; '
              'its value is not shown here. No transaction codes, balances, raw '
              'SMS text or user notes are included.',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.35,
                  ),
            ),
            const SizedBox(height: 12),
            const _AdviceNote(
              'AI-generated wording is not financial advice.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: AppTouch.button,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: AppTouch.button,
          onPressed: onSend,
          child: Text(onSend == null ? 'Done' : 'Send to AI'),
        ),
      ],
    );
  }

  static String _amount(Object? value) {
    if (value is! num) return '-';
    return ksh(value);
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;

  const _MetaRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: cs.onSurfaceVariant)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(value, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _DialogHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _DialogHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 22, color: cs.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: cs.onSurfaceVariant, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;

  const _SectionHeader(this.label, this.icon, {this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: color ?? cs.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  final String text;
  final bool positive;

  const _Bullet(this.text, {this.positive = true});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            positive ? Icons.check_rounded : Icons.close_rounded,
            size: 16,
            color: positive ? cs.primary : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style:
                  Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdviceNote extends StatelessWidget {
  final String message;

  const _AdviceNote(this.message);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

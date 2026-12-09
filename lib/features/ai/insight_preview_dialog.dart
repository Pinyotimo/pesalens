import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/format.dart';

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
      title: Row(
        children: [
          Icon(Icons.visibility_outlined, color: cs.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('What is sent to AI'),
            // The title stays short; the body carries the exact detail.
          ),
        ],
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
                  Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 12),
            Text(
              'Request body',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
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
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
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

import 'package:flutter/material.dart';

/// Short, competitor-neutral case for Pesa Planner. Used on the welcome flow
/// and in About. It deliberately names no other products and makes no
/// comparisons that could read as disparaging.
class WhyPesaPlannerSection extends StatelessWidget {
  final bool showHeading;
  final String? heading;

  const WhyPesaPlannerSection({
    super.key,
    this.showHeading = true,
    this.heading,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = const [
      _WhyItem(
        Icons.phone_iphone_rounded,
        'Built for M-Pesa',
        'Paybill, till, send and withdrawal messages — including the fees '
            'you pay.',
      ),
      _WhyItem(
        Icons.lock_outline_rounded,
        'Private by default',
        'On-device database, no account, and AI only if you turn it on.',
      ),
      _WhyItem(
        Icons.offline_bolt_rounded,
        'Works offline',
        'Budgets, reports and NSE market watch without a connection.',
      ),
      _WhyItem(
        Icons.flag_rounded,
        'Made for Kenya',
        'KES formatting, EAT market hours and local M-Pesa categories.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeading) ...[
          Text(
            heading ?? 'Why Pesa Planner',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'Built for M-Pesa users in Kenya. No accounts, no uploads, no hype.',
            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
        ],
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(item.icon, size: 20, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.detail,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WhyItem {
  final IconData icon;
  final String title;
  final String detail;

  const _WhyItem(this.icon, this.title, this.detail);
}

import 'package:flutter/material.dart';

import '../../core/localization.dart';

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
    final s = AppStrings.of(context);
    final items = s.whyItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeading) ...[
          Text(
            heading ?? s.whyHeading,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            s.whySubtitle,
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

class WhyItem {
  final IconData icon;
  final String title;
  final String detail;

  const WhyItem(this.icon, this.title, this.detail);
}

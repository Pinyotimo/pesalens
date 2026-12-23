import 'package:flutter/material.dart';
import '../../core/bucket.dart';
import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import 'tag_picker.dart';
import 'tag_store.dart';

bool isIncome(TxRow r) => isInflowType(r.type);

/// One transaction row, used on Home and the Transactions page.
class TxTile extends StatelessWidget {
  final TxRow row;
  final VoidCallback? onTap;
  final bool showDate;
  final List<TagChip> tags;

  /// When set, the tile renders a checkbox and tapping toggles selection.
  final bool? selected;
  final VoidCallback? onToggle;

  const TxTile({
    super.key,
    required this.row,
    this.onTap,
    this.showDate = false,
    this.tags = const [],
    this.selected,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final income = isIncome(row);
    final color =
        income ? AppColors.income(context) : AppColors.expense(context);
    final sub = showDate
        ? '${row.category} · ${_fmt(row.timestamp)}'
        : '${row.category} · ${_time(row.timestamp)}';
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(children: [
        IconBadge(
            icon: categoryIcon(row.category),
            color: categoryColor(row.category)),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(row.counterparty ?? row.type,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 2),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (var i = 0; i < tags.length && i < 3; i++)
                    TagChipView(tag: tags[i], fontSize: 10.5),
                  if (tags.length > 3)
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: Text('+${tags.length - 3}',
                          style: TextStyle(
                              fontSize: 10.5, color: cs.onSurfaceVariant)),
                    ),
                ],
              ),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        Text('${income ? '+' : '-'}${money(row.amount)}',
            style: TextStyle(
                fontFamily: AppColors.numberFont(context),
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 15)),
      ]),
    );

    final selected = this.selected;
    if (selected == null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: content,
      );
    }
    return InkWell(
      onTap: onToggle ?? onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(children: [
          Checkbox(
            value: selected,
            onChanged: (_) => onToggle?.call(),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 4),
          Expanded(child: content),
        ]),
      ),
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${_two(d.minute)} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  static String _fmt(DateTime d) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${d.day} ${m[d.month - 1]}, ${_time(d)}';
  }
}

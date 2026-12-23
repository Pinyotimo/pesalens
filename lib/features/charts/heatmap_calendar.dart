import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/bucket.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';

/// Spending per calendar day.
Map<DateTime, double> dailySpend(Iterable<TxRow> rows) {
  final out = <DateTime, double>{};
  for (final t in rows) {
    if (t.bucket != Bucket.expense) continue;
    final d = DateTime(t.timestamp.year, t.timestamp.month, t.timestamp.day);
    out[d] = (out[d] ?? 0) + t.amount;
  }
  return out;
}

/// A month grid shaded by how much was spent each day.
class HeatmapCalendarCard extends StatefulWidget {
  const HeatmapCalendarCard({super.key, required this.spend, this.now});

  final Map<DateTime, double> spend;

  /// Clock override for tests.
  final DateTime? now;

  @override
  State<HeatmapCalendarCard> createState() => _HeatmapCalendarCardState();
}

class _HeatmapCalendarCardState extends State<HeatmapCalendarCard> {
  late DateTime _month;
  DateTime? _day;

  @override
  void initState() {
    super.initState();
    final now = widget.now ?? DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  void _go(int by) => setState(() {
        _month = DateTime(_month.year, _month.month + by);
        _day = null;
      });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hue = AppColors.expense(context);
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final values = [
      for (var d = 1; d <= days; d++)
        widget.spend[DateTime(_month.year, _month.month, d)] ?? 0.0
    ];
    final peak = values.fold<double>(0, (m, v) => v > m ? v : m);
    final total = values.fold<double>(0, (a, b) => a + b);

    // One hue in four steps; the cap keeps day numbers readable.
    Color shade(double v) {
      if (v <= 0) return scheme.surfaceContainerHighest.withValues(alpha: 0.5);
      final step = (v / peak * 4).ceil().clamp(1, 4);
      return Color.alphaBlend(
          hue.withValues(alpha: 0.13 * step), scheme.surfaceContainer);
    }

    String describe(DateTime d) => s.f('chart.heatmapDay', {
          'date': DateFormat('d MMM').format(d),
          'amount': ksh(widget.spend[d] ?? 0),
        });

    final cells = <Widget>[
      for (var i = 1; i < _month.weekday; i++) const SizedBox.shrink(),
      for (var d = 1; d <= days; d++)
        () {
          final date = DateTime(_month.year, _month.month, d);
          final selected = date == _day;
          return Semantics(
            button: true,
            selected: selected,
            label: describe(date),
            excludeSemantics: true,
            onTap: () => setState(() => _day = date),
            child: GestureDetector(
              onTap: () => setState(() => _day = date),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: shade(values[d - 1]),
                  borderRadius: BorderRadius.circular(6),
                  border: selected
                      ? Border.all(color: scheme.onSurface, width: 2)
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$d', style: theme.textTheme.labelSmall),
                ),
              ),
            ),
          );
        }(),
    ];

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.t('chart.heatmap'), style: theme.textTheme.titleMedium),
          Text(s.t('chart.heatmapHint'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
          Row(children: [
            IconButton(
              tooltip: s.t('reports.previous'),
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => _go(-1),
            ),
            Expanded(
              child: Text(DateFormat('MMMM y').format(_month),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall),
            ),
            IconButton(
              tooltip: s.t('reports.next'),
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => _go(1),
            ),
          ]),
          ChartEntrance(
              child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GridView.count(
                crossAxisCount: 7,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                mainAxisSpacing: 3,
                crossAxisSpacing: 3,
                children: [
                  // 2024-01-01 was a Monday.
                  for (var i = 0; i < 7; i++)
                    Center(
                      child: FittedBox(
                        child: Text(
                            DateFormat('EEEEE')
                                .format(DateTime(2024, 1, 1 + i)),
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ),
                    ),
                  ...cells,
                ],
              ),
            ),
          )),
          const SizedBox(height: 8),
          Text(
            _day == null
                ? s.f('chart.heatmapTotal', {'amount': ksh(total)})
                : describe(_day!),
            style: theme.textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

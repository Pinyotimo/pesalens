import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/styling.dart';
import 'chart_card.dart';
import 'chart_data.dart';

/// A themed donut with tap-to-inspect sections and a summary in the centre.
///
/// fl_chart 0.69 has no built-in pie tooltip, so tapping a section raises it
/// in the centre (amount + share) and reports the index to the parent. The
/// accessible table in [CategoryDonutCard] carries the same numbers for
/// screen readers.
class CategoryDonut extends StatefulWidget {
  const CategoryDonut({
    super.key,
    required this.slices,
    this.centerTitle = 'Total spent',
    this.size = 230,
    this.onSelected,
  });

  final List<ChartCategory> slices;
  final String centerTitle;

  /// Diameter of the pie; the caller keeps it within the card width.
  final double size;

  final ValueChanged<int>? onSelected;

  @override
  State<CategoryDonut> createState() => _CategoryDonutState();
}

class _CategoryDonutState extends State<CategoryDonut> {
  int _selected = -1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.slices.fold<double>(0, (sum, s) => sum + s.value);
    if (total <= 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No spending in this period',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final selected = _selected >= 0 && _selected < widget.slices.length
        ? widget.slices[_selected]
        : null;
    final animation = AppMotion.duration(context, const Duration(milliseconds: 500));

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: widget.size * 0.27,
              startDegreeOffset: -90,
              sections: [
                for (var i = 0; i < widget.slices.length; i++)
                  PieChartSectionData(
                    value: widget.slices[i].value,
                    color: categoryColor(widget.slices[i].name),
                    radius: i == _selected
                        ? widget.size * 0.35
                        : widget.size * 0.30,
                    showTitle: false,
                    borderSide: BorderSide(
                      color: theme.colorScheme.surface,
                      width: 2,
                    ),
                  ),
              ],
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  if (!event.isInterestedForInteractions) return;
                  final index =
                      response?.touchedSection?.touchedSectionIndex ?? -1;
                  if (index < 0) return;
                  if (index != _selected) {
                    setState(() => _selected = index);
                    widget.onSelected?.call(index);
                  }
                },
              ),
            ),
            duration: animation,
            curve: Curves.easeOutCubic,
          ),
          IgnorePointer(
            child: SizedBox(
              width: widget.size * 0.54,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    selected?.name ?? widget.centerTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      ksh(selected?.value ?? total),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    selected == null
                        ? '${widget.slices.length} categor${widget.slices.length == 1 ? 'y' : 'ies'}'
                        : '${(selected.value / total * 100).toStringAsFixed(0)}% of spending',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Spending-by-category donut with a complete accessible table.
class CategoryDonutCard extends StatelessWidget {
  const CategoryDonutCard({
    super.key,
    required this.categories,
    this.centerTitle = 'Total spent',
  });

  final List<ChartCategory> categories;
  final String centerTitle;

  @override
  Widget build(BuildContext context) {
    final total = categories.fold<double>(0, (sum, c) => sum + c.value);
    final shown = _withOther(categories);
    final rows = [
      for (final c in categories)
        [
          c.name,
          ksh(c.value),
          '${(c.value / total * 100).toStringAsFixed(1)}%',
        ],
    ];
    final summary = categories.isEmpty
        ? 'No spending in this period.'
        : 'Spending by category, total ${ksh(total)}. '
            '${categories.map((c) => '${c.name} ${ksh(c.value)}').join('. ')}.';

    return ChartCard(
      title: 'Spending by category',
      subtitle: 'Tap a slice to inspect it',
      semanticsLabel: summary,
      chart: total <= 0
          ? const ChartEmpty(label: 'No spending in this period')
          : CategoryDonut(
              slices: shown,
              centerTitle: centerTitle,
              onSelected: (_) {},
            ),
      columns: const ['Category', 'Amount', 'Share'],
      rows: rows,
    );
  }

  /// Keeps the pie readable: at most 8 slices, the rest become "Other".
  static List<ChartCategory> _withOther(List<ChartCategory> categories) {
    if (categories.length <= 8) return categories;
    return [
      ...categories.sublist(0, 8),
      ChartCategory(
        'Other',
        categories.sublist(8).fold<double>(0, (sum, c) => sum + c.value),
      ),
    ];
  }
}
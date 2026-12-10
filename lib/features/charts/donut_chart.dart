import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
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
    this.centerTitle,
    this.size = 230,
    this.onSelected,
  });

  final List<ChartCategory> slices;
  final String? centerTitle;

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
    final s = AppStrings.of(context);
    final total =
        widget.slices.fold<double>(0, (sum, slice) => sum + slice.value);
    if (total <= 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            s.t('chart.emptyNoSpending'),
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
    final animation =
        AppMotion.duration(context, const Duration(milliseconds: 500));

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
                    selected?.name ??
                        (widget.centerTitle ?? s.t('chart.totalSpent')),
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
                        ? s.f('chart.categoriesCount',
                            {'n': '${widget.slices.length}'})
                        : s.f('chart.ofSpending', {
                            'pct': (selected.value / total * 100)
                                .toStringAsFixed(0)
                          }),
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
    this.centerTitle,
  });

  final List<ChartCategory> categories;
  final String? centerTitle;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final total = categories.fold<double>(0, (sum, c) => sum + c.value);
    final shown = _withOther(categories, s.t('chart.other'));
    final rows = [
      for (final c in categories)
        [
          c.name,
          ksh(c.value),
          '${(c.value / total * 100).toStringAsFixed(1)}%',
        ],
    ];
    final summary = categories.isEmpty
        ? s.t('chart.donutSummaryEmpty')
        : s.f('chart.donutSummary',
            {'total': ksh(total), 'items': _items(categories)});

    return ChartCard(
      title: s.t('chart.spendingByCategory'),
      subtitle: s.t('chart.sliceHint'),
      semanticsLabel: summary,
      chart: total <= 0
          ? ChartEmpty(label: s.t('chart.emptyNoSpending'))
          : CategoryDonut(
              slices: shown,
              centerTitle: centerTitle ?? s.t('chart.totalSpent'),
              onSelected: (_) {},
            ),
      columns: [
        s.t('chart.category'),
        s.t('chart.amount'),
        s.t('chart.share'),
      ],
      rows: rows,
    );
  }

  String _items(List<ChartCategory> categories) =>
      categories.map((c) => '${c.name} ${ksh(c.value)}').join('. ');

  /// Keeps the pie readable: at most 8 slices, the rest become [otherLabel].
  static List<ChartCategory> _withOther(
      List<ChartCategory> categories, String otherLabel) {
    if (categories.length <= 8) return categories;
    return [
      ...categories.sublist(0, 8),
      ChartCategory(
        otherLabel,
        categories.sublist(8).fold<double>(0, (sum, c) => sum + c.value),
      ),
    ];
  }
}

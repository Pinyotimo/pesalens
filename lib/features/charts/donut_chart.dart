import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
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

Color _sliceColor(BuildContext context, ChartCategory c, int index) => c.grouped
    ? Theme.of(context).colorScheme.outline
    : AppColors.series(context, index);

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
    final animation = AppMotion.duration(context, AppMotion.slow);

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
                    color: _sliceColor(context, widget.slices[i], i),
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
                        fontFamily: AppColors.numberFont(context),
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

/// Spending-by-category donut with a legend and a complete accessible table.
///
/// At most 7 slices are drawn; smaller categories are merged into "Other".
/// The donut, legend, tooltip and table all use the same grouped list, and
/// the slices sum to total spend.
class CategoryDonutCard extends StatelessWidget {
  const CategoryDonutCard({
    super.key,
    required this.categories,
    this.centerTitle,
    this.onCategoryTap,
  });

  final List<ChartCategory> categories;
  final String? centerTitle;

  /// Called with a category name when a legend row is tapped (drill-down).
  /// The merged "Other" row is not tappable.
  final ValueChanged<String>? onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final shown = groupSmallCategories(categories, s.t('chart.other'));
    final total = shown.fold<double>(0, (sum, c) => sum + c.value);
    final rows = [
      for (final c in shown)
        [
          c.name,
          ksh(c.value),
          '${(c.value / total * 100).toStringAsFixed(1)}%',
        ],
    ];
    final summary = shown.isEmpty
        ? s.t('chart.donutSummaryEmpty')
        : s.f('chart.donutSummary',
            {'total': ksh(total), 'items': _items(shown)});

    return ChartCard(
      title: s.t('chart.spendingByCategory'),
      subtitle: s.t('chart.sliceHint'),
      semanticsLabel: summary,
      chart: total <= 0
          ? ChartEmpty(label: s.t('chart.emptyNoSpending'))
          : Column(
              children: [
                Center(
                  child: CategoryDonut(
                    slices: shown,
                    centerTitle: centerTitle ?? s.t('chart.totalSpent'),
                    onSelected: (_) {},
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                for (final c in shown)
                  _LegendRow(
                    category: c,
                    index: shown.indexOf(c),
                    total: total,
                    theme: theme,
                    onTap: onCategoryTap == null || c.grouped
                        ? null
                        : () => onCategoryTap!(c.name),
                  ),
              ],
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
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.category,
    required this.index,
    required this.total,
    required this.theme,
    this.onTap,
  });

  final ChartCategory category;
  final int index;
  final double total;
  final ThemeData theme;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = _sliceColor(context, category, index);
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.small,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTouch.minimum - 8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(category.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium),
              ),
              const SizedBox(width: AppSpacing.sm),
              // Amount over percent: a fixed-width percent column overflowed
              // the row at 2x text on narrow phones.
              Flexible(
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(ksh(category.value),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFamily: AppColors.numberFont(context))),
                          Text(
                            '${(category.value / total * 100).toStringAsFixed(0)}%',
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ))),
              if (onTap != null)
                Icon(Icons.chevron_right_rounded,
                    size: 18, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

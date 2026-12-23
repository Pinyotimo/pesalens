import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// A chart card with a screen-reader/table alternative.
///
/// The chart is wrapped in a single semantic label and excluded from the
/// semantics tree, so a screen reader hears one concise description (or the
/// table when the user toggles it) instead of dozens of unlabelled painters.
/// The toggle is a 48dp+ text button and the table is a real [DataTable] with
/// header cells, which TalkBack/VoiceOver can navigate row by row.
class ChartCard extends StatefulWidget {
  const ChartCard({
    super.key,
    required this.title,
    required this.chart,
    required this.columns,
    required this.rows,
    this.semanticsLabel,
    this.subtitle,
    this.showTableInitially = false,
  });

  final String title;
  final String? subtitle;
  final Widget chart;

  /// Column headers for the accessible table.
  final List<String> columns;

  /// Row values matching [columns]; must not be empty to show the toggle.
  final List<List<String>> rows;

  /// Concise description announced for the chart.
  final String? semanticsLabel;

  /// Whether the table starts visible (useful for tests and large-text modes).
  final bool showTableInitially;

  @override
  State<ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends State<ChartCard> {
  bool _showTable = false;

  bool get _showTableEffective => _showTable || widget.showTableInitially;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = AppStrings.of(context);
    final withTable = widget.rows.isNotEmpty;
    final showTable = _showTableEffective;

    return SoftCard(
      child: LayoutBuilder(
        builder: (context, c) {
          final narrow = c.maxWidth < 360;
          final header = narrow
              ? SizedBox(
                  width: c.maxWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, style: theme.textTheme.titleMedium),
                      if (widget.subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (withTable) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () =>
                                setState(() => _showTable = !_showTable),
                            icon: Icon(showTable
                                ? Icons.show_chart_rounded
                                : Icons.table_rows_rounded),
                            label: Text(showTable
                                ? s.t('chart.showChart')
                                : s.t('chart.dataTable')),
                          ),
                        ),
                      ],
                    ],
                  ))
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.title,
                              style: theme.textTheme.titleMedium),
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (withTable)
                      TextButton.icon(
                        onPressed: () =>
                            setState(() => _showTable = !_showTable),
                        icon: Icon(showTable
                            ? Icons.show_chart_rounded
                            : Icons.table_rows_rounded),
                        label: Text(showTable
                            ? s.t('chart.showChart')
                            : s.t('chart.dataTable')),
                      ),
                  ],
                );
          final body = showTable
              ? Semantics(
                  container: true,
                  label:
                      '${widget.title} data table, ${widget.rows.length} rows',
                  child: _DataTable(columns: widget.columns, rows: widget.rows),
                )
              : Semantics(
                  label: widget.semanticsLabel ?? widget.title,
                  child: ExcludeSemantics(
                      child: ChartEntrance(child: widget.chart)),
                );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              const SizedBox(height: 12),
              body,
            ],
          );
        },
      ),
    );
  }
}

class _DataTable extends StatelessWidget {
  const _DataTable({required this.columns, required this.rows});

  final List<String> columns;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 16,
          columns: [
            for (final c in columns) DataColumn(label: Text(c)),
          ],
          rows: [
            for (final row in rows)
              DataRow(
                cells: [
                  for (final value in row)
                    DataCell(
                      Text(
                        value,
                        style: theme.textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Centred message used by charts that have nothing to plot.
class ChartEmpty extends StatelessWidget {
  const ChartEmpty({super.key, required this.label, this.padding = 48});

  final String label;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: padding, horizontal: 24),
      child: Center(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}

/// Small dot + label used by chart legends.
class ChartLegend extends StatelessWidget {
  const ChartLegend({
    super.key,
    required this.items,
    this.runSpacing = 8,
  });

  final List<ChartLegendItem> items;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Wrap(
      spacing: 16,
      runSpacing: runSpacing,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration:
                    BoxDecoration(color: item.$2, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                item.$1,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

typedef ChartLegendItem = (String, Color);

/// Horizontal bar row with an animated track; used by merchant and allocation
/// lists. Not a chart itself — the caller supplies the label and value.
class BarMeter extends StatelessWidget {
  const BarMeter({
    super.key,
    required this.value,
    required this.max,
    required this.color,
    this.height = 8,
  });

  final double value;
  final double max;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ratio = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0);
    return AnimatedBar(
      value: ratio,
      color: color,
      height: height,
      track: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
  }
}

/// Layout helper: one column on phones, two equal columns on wider screens.
class ChartGrid extends StatelessWidget {
  const ChartGrid({super.key, required this.children, this.spacing = 16});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < Breakpoints.medium) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                children[i],
              ],
            ],
          );
        }
        final width = (constraints.maxWidth - spacing) / 2;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

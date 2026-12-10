import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/localization.dart';
import 'chart_range.dart';

/// Week / 3 months / Year / Custom selector.
///
/// Custom opens two date pickers (start then end) and reports the resolved
/// half-open window. The control reports every change through [onChanged] so
/// the screen can reload its futures; it keeps the selected dates so a rebuild
/// does not lose a custom range.
class ChartRangeBar extends StatefulWidget {
  const ChartRangeBar({
    super.key,
    required this.value,
    this.customStart,
    this.customEnd,
    required this.onChanged,
  });

  final ChartRange value;
  final DateTime? customStart;
  final DateTime? customEnd;
  final ValueChanged<ChartRangeWindow> onChanged;

  @override
  State<ChartRangeBar> createState() => _ChartRangeBarState();
}

class _ChartRangeBarState extends State<ChartRangeBar> {
  late ChartRange _kind;
  DateTime? _start;
  DateTime? _end;

  @override
  void initState() {
    super.initState();
    _kind = widget.value;
    _start = widget.customStart;
    _end = widget.customEnd;
  }

  Future<void> _select(ChartRange kind) async {
    if (kind == ChartRange.custom) {
      final picked = await _pickRange();
      if (picked == null || !mounted) return;
      setState(() {
        _kind = kind;
        _start = picked.$1;
        _end = picked.$2;
      });
      widget.onChanged(windowFor(
        kind,
        DateTime.now(),
        customStart: picked.$1,
        customEnd: picked.$2,
      ));
      return;
    }
    setState(() {
      _kind = kind;
      _start = null;
      _end = null;
    });
    widget.onChanged(windowFor(kind, DateTime.now()));
  }

  Future<(DateTime, DateTime)?> _pickRange() async {
    final s = AppStrings.of(context);
    final lastDate = DateTime.now().add(const Duration(days: 365 * 5));
    final start = await showDatePicker(
      context: context,
      initialDate: _start ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: lastDate,
      helpText: s.t('range.startDate'),
    );
    if (start == null) return null;
    if (!mounted) return null;
    final end = await showDatePicker(
      context: context,
      initialDate: _end ?? start,
      firstDate: start,
      lastDate: lastDate,
      helpText: s.t('range.endDate'),
    );
    if (end == null) return null;
    if (!end.isAfter(start)) return null;
    return (start, end);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = AppStrings.of(context);
    final customRange =
        _kind == ChartRange.custom && _start != null && _end != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final range in ChartRange.values)
              ChoiceChip(
                label: Text(range.localizedChipLabel(s)),
                selected: _kind == range,
                onSelected: (_) => _select(range),
              ),
          ],
        ),
        if (_kind == ChartRange.custom) ...[
          const SizedBox(height: 6),
          Text(
            customRange
                ? '${DateFormat('d MMM y').format(_start!)} – '
                    '${DateFormat('d MMM y').format(_end!)}'
                : s.t('range.chooseDates'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

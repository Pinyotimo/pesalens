import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

/// The time ranges offered by the charts section.
///
/// [custom] is only complete once the user picks start and end dates; until
/// then [windowFor] falls back to a trailing three months so the charts always
/// have something to draw.
enum ChartRange { week, threeMonths, year, custom }

/// A resolved, half-open [start, end) window plus the range it came from.
@immutable
class ChartRangeWindow {
  const ChartRangeWindow({
    required this.kind,
    required this.start,
    required this.end,
  });

  final ChartRange kind;

  /// First instant included in the window.
  final DateTime start;

  /// First instant after the window (exclusive), so `end - 1` is the last day.
  final DateTime end;

  int get dayCount => end.difference(start).inDays;

  bool get isEmpty => !end.isAfter(start);

  /// The preceding window of the same shape, used for the previous-period
  /// comparison. For custom ranges the length is preserved.
  ChartRangeWindow get previous {
    final prevStart = switch (kind) {
      ChartRange.week => this.start.subtract(const Duration(days: 7)),
      ChartRange.threeMonths => _shiftMonths(this.start, -3),
      ChartRange.year =>
        DateTime(this.start.year - 1, this.start.month, this.start.day),
      ChartRange.custom => this.start.subtract(Duration(days: dayCount)),
    };
    return ChartRangeWindow(kind: kind, start: prevStart, end: this.start);
  }

  String get label {
    final last = end.subtract(const Duration(days: 1));
    return switch (kind) {
      ChartRange.week => 'Week of ${DateFormat('d MMM').format(start)}',
      ChartRange.threeMonths =>
        '${DateFormat('MMM y').format(start)} – ${DateFormat('MMM y').format(last)}',
      ChartRange.year => '${start.year}',
      ChartRange.custom =>
        '${DateFormat('d MMM y').format(start)} – ${DateFormat('d MMM y').format(last)}',
    };
  }
}

DateTime _shiftMonths(DateTime base, int months) =>
    DateTime(base.year, base.month + months, base.day);

/// Resolves [kind] against [anchor] (local date).
///
/// Week is the Monday-start week containing the anchor. Three months is the
/// current month plus the two before it. Year is the calendar year. Custom uses
/// the inclusive dates supplied; a missing/invalid pair falls back to three
/// months rather than rendering an empty chart.
ChartRangeWindow windowFor(
  ChartRange kind,
  DateTime anchor, {
  DateTime? customStart,
  DateTime? customEnd,
}) {
  final today = DateTime(anchor.year, anchor.month, anchor.day);
  const fallback = ChartRange.threeMonths;
  final fallbackStart = DateTime(today.year, today.month - 2, 1);
  final fallbackEnd = DateTime(today.year, today.month + 1, 1);

  switch (kind) {
    case ChartRange.week:
      final start =
          DateTime(today.year, today.month, today.day - (today.weekday - 1));
      return ChartRangeWindow(
          kind: kind, start: start, end: start.add(const Duration(days: 7)));
    case ChartRange.threeMonths:
      return ChartRangeWindow(
        kind: kind,
        start: DateTime(today.year, today.month - 2, 1),
        end: DateTime(today.year, today.month + 1, 1),
      );
    case ChartRange.year:
      return ChartRangeWindow(
        kind: kind,
        start: DateTime(today.year, 1, 1),
        end: DateTime(today.year + 1, 1, 1),
      );
    case ChartRange.custom:
      if (customStart == null || customEnd == null) {
        return ChartRangeWindow(
            kind: fallback, start: fallbackStart, end: fallbackEnd);
      }
      final start =
          DateTime(customStart.year, customStart.month, customStart.day);
      // The picker returns inclusive dates; the window is half-open.
      final end = DateTime(customEnd.year, customEnd.month, customEnd.day)
          .add(const Duration(days: 1));
      if (!end.isAfter(start)) {
        return ChartRangeWindow(
            kind: fallback, start: fallbackStart, end: fallbackEnd);
      }
      return ChartRangeWindow(kind: ChartRange.custom, start: start, end: end);
  }
}

extension ChartRangeCopy on ChartRange {
  /// Human label for the selector chip.
  String get chipLabel => switch (this) {
        ChartRange.week => 'Week',
        ChartRange.threeMonths => '3 months',
        ChartRange.year => 'Year',
        ChartRange.custom => 'Custom',
      };
}

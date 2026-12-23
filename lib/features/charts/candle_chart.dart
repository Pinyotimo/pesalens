import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import 'chart_card.dart';
import 'chart_data.dart';

/// The wallet balance over one month.
@immutable
class MonthCandle {
  const MonthCandle({
    required this.month,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  final DateTime month;
  final double open;
  final double high;
  final double low;
  final double close;
}

/// Candles for the last [count] months that have balances. A month opens at the
/// previous close; the first month opens at its first recorded balance.
List<MonthCandle> monthCandles(List<TxRow> rows, {int count = 12}) {
  final candles = <MonthCandle>[];
  for (final t in walletRows(rows)) {
    final month = DateTime(t.timestamp.year, t.timestamp.month);
    final v = t.balance!;
    if (candles.isEmpty || candles.last.month != month) {
      final open = candles.isEmpty ? v : candles.last.close;
      candles.add(MonthCandle(
        month: month,
        open: open,
        high: v > open ? v : open,
        low: v < open ? v : open,
        close: v,
      ));
    } else {
      final c = candles.removeLast();
      candles.add(MonthCandle(
        month: month,
        open: c.open,
        high: v > c.high ? v : c.high,
        low: v < c.low ? v : c.low,
        close: v,
      ));
    }
  }
  return candles.length > count
      ? candles.sublist(candles.length - count)
      : candles;
}

class CandleChartCard extends StatefulWidget {
  const CandleChartCard({super.key, required this.candles});

  final List<MonthCandle> candles;

  @override
  State<CandleChartCard> createState() => _CandleChartCardState();
}

class _CandleChartCardState extends State<CandleChartCard> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final candles = widget.candles;
    String name(MonthCandle c) => DateFormat('MMM yy').format(c.month);
    String describe(MonthCandle c) => '${name(c)}: '
        '${s.t('chart.open')} ${ksh(c.open)}, '
        '${s.t('chart.high')} ${ksh(c.high)}, '
        '${s.t('chart.low')} ${ksh(c.low)}, '
        '${s.t('chart.close')} ${ksh(c.close)}';
    final selected = candles.isEmpty
        ? null
        : candles[
            (_selected ?? candles.length - 1).clamp(0, candles.length - 1)];

    return ChartCard(
      title: s.t('chart.candle'),
      subtitle: s.t('chart.candleSubtitle'),
      semanticsLabel:
          selected == null ? s.t('chart.candleEmpty') : describe(selected),
      chart: selected == null
          ? ChartEmpty(label: s.t('chart.candleEmpty'))
          : Column(children: [
              LayoutBuilder(builder: (context, c) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => setState(() => _selected =
                      ((d.localPosition.dx - _CandlePainter.axis) /
                              ((c.maxWidth - _CandlePainter.axis) /
                                  candles.length))
                          .floor()
                          .clamp(0, candles.length - 1)),
                  child: CustomPaint(
                    size: Size(c.maxWidth, 220),
                    painter: _CandlePainter(
                      candles: candles,
                      selected: candles.indexOf(selected),
                      up: AppColors.income(context),
                      down: AppColors.expense(context),
                      grid: theme.colorScheme.outlineVariant,
                      text: theme.textTheme.labelSmall!
                          .copyWith(color: theme.colorScheme.onSurfaceVariant),
                      highlight: theme.colorScheme.onSurface,
                      scaler: MediaQuery.textScalerOf(context),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Text(describe(selected), style: theme.textTheme.bodySmall),
            ]),
      columns: [
        s.t('chart.period'),
        s.t('chart.open'),
        s.t('chart.high'),
        s.t('chart.low'),
        s.t('chart.close'),
      ],
      rows: [
        for (final c in candles)
          [name(c), ksh(c.open), ksh(c.high), ksh(c.low), ksh(c.close)],
      ],
    );
  }
}

class _CandlePainter extends CustomPainter {
  _CandlePainter({
    required this.candles,
    required this.selected,
    required this.up,
    required this.down,
    required this.grid,
    required this.text,
    required this.highlight,
    required this.scaler,
  });

  /// Width kept for the value axis.
  static const axis = 44.0;

  final List<MonthCandle> candles;
  final int selected;
  final Color up, down, grid, highlight;
  final TextStyle text;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    var low = candles.first.low, high = candles.first.high;
    for (final c in candles) {
      if (c.low < low) low = c.low;
      if (c.high > high) high = c.high;
    }
    final pad = high == low ? 1.0 : (high - low) * 0.08;
    low -= pad;
    high += pad;

    TextPainter label(String value) => TextPainter(
          text: TextSpan(text: value, style: text),
          textDirection: ui.TextDirection.ltr,
          textScaler: scaler,
        )..layout();

    final bottom = label('M').height + 6;
    final plot = size.height - bottom;
    double y(double v) => plot * (1 - (v - low) / (high - low));

    for (var i = 0; i <= 3; i++) {
      final v = low + (high - low) * i / 3;
      canvas.drawLine(Offset(axis, y(v)), Offset(size.width, y(v)),
          Paint()..color = grid.withValues(alpha: 0.45));
      final t = label(compact(v));
      t.paint(
          canvas, Offset(0, (y(v) - t.height / 2).clamp(0.0, plot - t.height)));
    }

    final slot = (size.width - axis) / candles.length;
    final width = (slot * 0.55).clamp(3.0, 18.0);
    var labelEnd = axis;
    for (var i = 0; i < candles.length; i++) {
      final c = candles[i];
      final x = axis + slot * (i + 0.5);
      if (i == selected) {
        canvas.drawRect(Rect.fromLTWH(axis + slot * i, 0, slot, plot),
            Paint()..color = highlight.withValues(alpha: 0.08));
      }
      // Rising months are hollow and falling months filled, so direction does
      // not depend on colour.
      final rose = c.close >= c.open;
      final paint = Paint()
        ..color = rose ? up : down
        ..strokeWidth = 1.5;
      final top = y(rose ? c.close : c.open);
      final base = y(rose ? c.open : c.close);
      final body = Rect.fromLTRB(
          x - width / 2, top, x + width / 2, base - top < 2 ? top + 2 : base);
      canvas.drawLine(Offset(x, y(c.high)), Offset(x, body.top), paint);
      canvas.drawLine(Offset(x, body.bottom), Offset(x, y(c.low)), paint);
      canvas.drawRect(body,
          paint..style = rose ? PaintingStyle.stroke : PaintingStyle.fill);

      final month = label(DateFormat('MMM').format(c.month));
      final left = x - month.width / 2;
      // Skip labels that would collide with the one before.
      if (left >= labelEnd) {
        month.paint(canvas, Offset(left, plot + 4));
        labelEnd = left + month.width + 4;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CandlePainter old) =>
      old.candles != candles ||
      old.selected != selected ||
      old.up != up ||
      old.down != down;
}

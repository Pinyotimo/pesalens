import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import 'area_line_chart.dart';
import 'chart_card.dart';
import 'chart_range.dart';

typedef PricePoint = ({DateTime day, double price});

/// Recorded daily prices for one NSE share at a time.
class PriceHistoryCard extends StatefulWidget {
  const PriceHistoryCard({
    super.key,
    required this.history,
    required this.window,
    this.held = const {},
  });

  /// Oldest-first prices per symbol.
  final Map<String, List<PricePoint>> history;
  final ChartRangeWindow window;

  /// Symbols the user holds; listed first.
  final Set<String> held;

  @override
  State<PriceHistoryCard> createState() => _PriceHistoryCardState();
}

class _PriceHistoryCardState extends State<PriceHistoryCard> {
  String? _symbol;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final symbols = widget.history.keys.toList()
      ..sort((a, b) {
        final ha = widget.held.contains(a), hb = widget.held.contains(b);
        return ha == hb ? a.compareTo(b) : (ha ? -1 : 1);
      });
    final symbol = symbols.contains(_symbol)
        ? _symbol
        : (symbols.isEmpty ? null : symbols.first);
    final points = [
      for (final p in widget.history[symbol] ?? const <PricePoint>[])
        if (!p.day.isBefore(widget.window.start) &&
            p.day.isBefore(widget.window.end))
          p
    ];
    String date(PricePoint p) => DateFormat('d MMM yy').format(p.day);

    final card = ChartCard(
      title: s.t('chart.priceTitle'),
      subtitle: points.length == 1
          ? s.t('chart.priceOneDay')
          : s.t('chart.priceSubtitle'),
      semanticsLabel: points.isEmpty
          ? s.t('chart.priceEmpty')
          : '$symbol ${ksh2(points.last.price)}, ${date(points.last)}',
      chart: points.isEmpty
          ? ChartEmpty(label: s.t('chart.priceEmpty'))
          : AreaLineChart(
              values: [for (final p in points) p.price],
              labels: [
                for (final p in points) DateFormat('d MMM').format(p.day)
              ],
              tooltip: (i) =>
                  '$symbol\n${date(points[i])}\n${ksh2(points[i].price)}',
            ),
      columns: [s.t('chart.date'), s.t('chart.price')],
      rows: [
        for (final p in points) [date(p), ksh2(p.price)],
      ],
    );
    if (symbols.length < 2) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButton<String>(
          value: symbol,
          items: [
            for (final v in symbols) DropdownMenuItem(value: v, child: Text(v)),
          ],
          onChanged: (v) => setState(() => _symbol = v),
        ),
        card,
      ],
    );
  }
}

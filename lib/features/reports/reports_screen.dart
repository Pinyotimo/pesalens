import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../charts/category_detail_screen.dart';
import '../charts/chart_card.dart';
import '../charts/chart_data.dart';
import '../fees/fees_screen.dart';
import '../import/import_ui.dart';
import 'report_service.dart';

class ReportsScreen extends StatefulWidget {
  final AppDb db;

  /// Optional seam for tests and embedders that need a different data source.
  final ReportService Function(AppDb)? reportService;

  const ReportsScreen({super.key, required this.db, this.reportService});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.monthly;
  DateTime _anchor = DateTime.now();
  late Future<ReportBundle> _future;
  int _touched = -1;

  static const _nameKeys = {
    ReportPeriod.daily: 'reports.daily',
    ReportPeriod.weekly: 'reports.weekly',
    ReportPeriod.monthly: 'reports.monthly',
    ReportPeriod.quarterly: 'reports.quarterly',
    ReportPeriod.semiAnnual: 'reports.semiAnnual',
    ReportPeriod.annual: 'reports.annual',
  };

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _touched = -1;
    final service = widget.reportService ?? ReportService.new;
    _future = service(widget.db).load(_period, _anchor);
  }

  void _retry() {
    _touched = -1;
    setState(() {
      final service = widget.reportService ?? ReportService.new;
      _future = service(widget.db).load(_period, _anchor);
    });
  }

  void _go(int n) => setState(() {
        _anchor = shift(_period, _anchor, n);
        _reload();
      });

  Future<void> _import() async {
    if (await runImport(context, widget.db) != null && mounted) {
      setState(_reload);
    }
  }

  String _delta(AppStrings str, double now, double before) {
    if (before == 0) {
      return '';
    }
    final pct = (now - before) / before * 100;
    return '${pct >= 0 ? '▲' : '▼'} '
        '${str.f('reports.delta', {'pct': pct.abs().toStringAsFixed(0)})}';
  }

  String _trendPeriodLabel() => switch (_period) {
        ReportPeriod.daily => 'hour',
        ReportPeriod.weekly => 'day',
        ReportPeriod.monthly => 'day',
        _ => 'month',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final str = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(str.t('reports.title')),
        actions: [
          IconButton(
              icon: const Icon(Icons.sms_rounded),
              tooltip: str.t('reports.importTooltip'),
              onPressed: _import),
        ],
      ),
      body: ContentWidth(
        child: FutureBuilder<ReportBundle>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ScreenError(
                message: str.t('reports.loadError'),
                onRetry: _retry,
              );
            }
            final b = snap.data!;
            final s = b.current;
            // Donut, legend and table share one grouped list (max 7 slices,
            // small ones merged into "Other") that still sums to total spend.
            final cats = [
              for (final c in groupSmallCategories([
                for (final e in s.byCategory.entries)
                  ChartCategory(e.key, e.value),
              ], str.t('chart.other')))
                MapEntry(c.name, c.value),
            ];
            final delta = _delta(str, s.expenses, b.previous.expenses);

            return LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= Breakpoints.compact;
              var i = 0;
              Widget stagger(Widget w) => FadeSlideIn(index: i++, child: w);

              final donut = _donut(context, cats, s.expenses);
              final legend = _legend(context, cats, s.expenses);

              return ListView(
                padding:
                    EdgeInsets.fromLTRB(wide ? 24 : 16, 4, wide ? 24 : 16, 32),
                children: [
                  stagger(SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final p in ReportPeriod.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(str.t(_nameKeys[p]!)),
                              selected: _period == p,
                              onSelected: (_) => setState(() {
                                _period = p;
                                _anchor = DateTime.now();
                                _reload();
                              }),
                            ),
                          ),
                      ],
                    ),
                  )),
                  const SizedBox(height: 8),
                  stagger(Row(children: [
                    IconButton.filledTonal(
                        icon: const Icon(Icons.chevron_left_rounded),
                        tooltip: str.t('reports.previous'),
                        onPressed: () => _go(-1)),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Text(labelFor(_period, b.range),
                            key: ValueKey(b.range.start),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium),
                      ),
                    ),
                    IconButton.filledTonal(
                        icon: const Icon(Icons.chevron_right_rounded),
                        tooltip: str.t('reports.next'),
                        onPressed: () => _go(1)),
                  ])),
                  const SizedBox(height: 12),
                  stagger(HeroCard(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(str.t('reports.netBalance'),
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85))),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AnimatedMoney(
                              value: s.net,
                              style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1),
                            ),
                          ),
                          if (delta.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(20)),
                              child: Text(delta,
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                          const SizedBox(height: 20),
                          Row(children: [
                            Expanded(
                                child: HeroStat(
                                    icon: Icons.south_west_rounded,
                                    label: str.t('reports.income'),
                                    value: s.income)),
                            Expanded(
                                child: HeroStat(
                                    icon: Icons.north_east_rounded,
                                    label: str.t('reports.spent'),
                                    value: s.expenses)),
                            Expanded(
                                child: HeroStat(
                                    icon: Icons.receipt_rounded,
                                    label: str.t('reports.fees'),
                                    value: s.fees)),
                          ]),
                        ]),
                  )),
                  stagger(const SizedBox(height: 8)),
                  stagger(SoftCard(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => FeesScreen(db: widget.db)),
                    ),
                    child: Row(children: [
                      IconBadge(
                        icon: Icons.receipt_long_rounded,
                        color: AppColors.warning(context),
                        size: 42,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(str.t('reports.feesCard'),
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                  str.f('reports.feesCardBody',
                                      {'amount': ksh(s.fees)}),
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                            ]),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  )),
                  if (cats.isEmpty)
                    stagger(Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: EmptyState(
                        icon: Icons.donut_large_rounded,
                        title: str.t('reports.noSpendingTitle'),
                        message: str.t('reports.noSpendingBody'),
                      ),
                    ))
                  else ...[
                    stagger(ChartCard(
                      title: str.t('reports.donutTitle'),
                      subtitle: str.t('reports.donutSubtitle'),
                      semanticsLabel: '${str.t('reports.donutTitle')}, '
                          'total ${ksh(s.expenses)}. '
                          '${cats.map((e) => '${e.key} ${ksh(e.value)}').join('. ')}.',
                      chart: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: donut),
                                const SizedBox(width: 24),
                                Expanded(child: legend),
                              ],
                            )
                          : Column(children: [
                              donut,
                              const SizedBox(height: 8),
                              legend,
                            ]),
                      columns: [
                        str.t('reports.colCategory'),
                        str.t('reports.colAmount'),
                        str.t('reports.colShare'),
                      ],
                      rows: [
                        for (final e in cats)
                          [
                            e.key,
                            ksh(e.value),
                            '${(e.value / s.expenses * 100).toStringAsFixed(1)}%',
                          ],
                      ],
                    )),
                    stagger(ChartCard(
                      title: str.t('reports.trendTitle'),
                      subtitle: str.f('reports.trendSubtitle',
                          {'unit': _trendPeriodLabel()}),
                      semanticsLabel:
                          '${str.t('reports.trendTitle')} ${str.t('reports.colSpent')}: '
                          '${b.trend.map((p) => '${p.label} ${ksh(p.spent)}').join('. ')}.',
                      chart: SizedBox(
                        height: 190,
                        child: _trend(context, b.trend),
                      ),
                      columns: [
                        str.t('reports.colPeriod'),
                        str.t('reports.colSpent')
                      ],
                      rows: [
                        for (final p in b.trend) [p.label, ksh(p.spent)],
                      ],
                    )),
                    stagger(ChartCard(
                      title: str.t('reports.payeesTitle'),
                      subtitle: str.t('reports.payeesSubtitle'),
                      semanticsLabel: '${str.t('reports.payeesTitle')} '
                          '${s.topPayees.map((e) => '${e.key} ${ksh(e.value)}').join('. ')}.',
                      chart: Column(
                        children: [
                          for (var k = 0; k < s.topPayees.length; k++)
                            _payee(context, k, s.topPayees[k],
                                s.topPayees.first.value),
                        ],
                      ),
                      columns: [
                        str.t('reports.colRank'),
                        str.t('reports.colPayee'),
                        str.t('reports.colAmount'),
                        str.t('reports.colShare'),
                      ],
                      rows: [
                        for (var k = 0; k < s.topPayees.length; k++)
                          [
                            '${k + 1}',
                            s.topPayees[k].key,
                            ksh(s.topPayees[k].value),
                            '${(s.topPayees[k].value / s.expenses * 100).toStringAsFixed(1)}%',
                          ],
                      ],
                    )),
                  ],
                ],
              );
            });
          },
        ),
      ),
    );
  }

  /// Slice colour by position; the merged "Other" slice is neutral.
  Color _sliceColor(BuildContext context, String name, int index) =>
      name == AppStrings.of(context).t('chart.other')
          ? Theme.of(context).colorScheme.outline
          : AppColors.series(context, index);

  Widget _donut(
      BuildContext context, List<MapEntry<String, double>> cats, double total) {
    final str = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final sel = _touched >= 0 && _touched < cats.length ? cats[_touched] : null;
    return SizedBox(
      height: 240,
      child: Stack(alignment: Alignment.center, children: [
        PieChart(
          PieChartData(
            sectionsSpace: 3,
            centerSpaceRadius: 74,
            startDegreeOffset: -90,
            pieTouchData: PieTouchData(touchCallback: (event, resp) {
              final idx = resp?.touchedSection?.touchedSectionIndex ?? -1;
              final next = event.isInterestedForInteractions ? idx : -1;
              if (next != _touched) setState(() => _touched = next);
            }),
            sections: [
              for (var i = 0; i < cats.length; i++)
                PieChartSectionData(
                  value: cats[i].value,
                  color: _sliceColor(context, cats[i].key, i),
                  radius: i == _touched ? 38 : 30,
                  showTitle: false,
                ),
            ],
          ),
          duration: AppMotion.duration(context, AppMotion.slow),
          curve: Curves.easeOutCubic,
        ),
        IgnorePointer(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(sel?.key ?? str.t('reports.totalSpent'),
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            const SizedBox(height: 2),
            AnimatedMoney(
                value: sel?.value ?? total,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            if (sel != null)
              Text(
                  str.f('reports.percentOfSpent', {
                    'percent': (sel.value / total * 100).toStringAsFixed(0),
                  }),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget _legend(
      BuildContext context, List<MapEntry<String, double>> cats, double total) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      for (var i = 0; i < cats.length; i++)
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _touched = _touched == i ? -1 : i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            child: Column(children: [
              Row(children: [
                IconBadge(
                    icon: categoryIcon(cats[i].key),
                    color: _sliceColor(context, cats[i].key, i),
                    size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(cats[i].key,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: i == _touched
                              ? FontWeight.w800
                              : FontWeight.w600)),
                ),
                Text(ksh(cats[i].value),
                    style: TextStyle(
                        fontFamily: AppColors.numberFont(context),
                        fontWeight: FontWeight.w700)),
                SizedBox(
                  width: 44,
                  child: Text(
                      '${(cats[i].value / total * 100).toStringAsFixed(0)}%',
                      textAlign: TextAlign.end,
                      style:
                          TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                ),
                if (cats[i].key != AppStrings.of(context).t('chart.other'))
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    tooltip: AppStrings.of(context)
                        .f('analysis.drillTooltip', {'category': cats[i].key}),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CategoryDetailScreen(
                            db: widget.db, category: cats[i].key),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 6),
              AnimatedBar(
                  value: cats[i].value / total,
                  color: _sliceColor(context, cats[i].key, i),
                  height: 5),
            ]),
          ),
        ),
    ]);
  }

  Widget _trend(BuildContext context, List<TrendPoint> pts) {
    final cs = Theme.of(context).colorScheme;
    final maxV = pts.fold<double>(0, (m, p) => p.spent > m ? p.spent : m);
    final maxY = maxV <= 0 ? 1.0 : maxV * 1.2;
    final width = pts.length > 20
        ? 5.0
        : pts.length > 8
            ? 12.0
            : 20.0;
    final step = pts.length > 20
        ? 5
        : pts.length > 12
            ? 2
            : 1;
    return BarChart(
      BarChartData(
        maxY: maxY,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: maxY / 3,
          getDrawingHorizontalLine: (_) => FlLine(
              color: cs.outlineVariant.withValues(alpha: 0.4),
              strokeWidth: 1,
              dashArray: [4, 4]),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: maxY / 3,
              getTitlesWidget: (v, meta) => v == 0 || v >= maxY
                  ? const SizedBox.shrink()
                  : Text(compact(v),
                      style:
                          TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= pts.length || i % step != 0) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(pts[i].label,
                      style:
                          TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => cs.inverseSurface,
            getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
              '${pts[gi].label}\n${ksh(rod.toY)}',
              TextStyle(
                  color: cs.onInverseSurface,
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < pts.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: pts[i].spent,
                width: width,
                borderRadius: BorderRadius.vertical(
                    top: Radius.circular(width / 2.5 + 1)),
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    AppColors.series(context, 0).withValues(alpha: 0.55),
                    AppColors.series(context, 0),
                  ],
                ),
              ),
            ]),
        ],
      ),
      duration: AppMotion.duration(context, AppMotion.slow),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _payee(
      BuildContext context, int rank, MapEntry<String, double> e, double max) {
    final cs = Theme.of(context).colorScheme;
    // One measure, so one hue.
    final color = AppColors.series(context, 0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: color.withValues(alpha: 0.18),
          child: Text('${rank + 1}',
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w800, fontSize: 13)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(e.key,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
              Text(ksh(e.value),
                  style: TextStyle(
                      fontFamily: AppColors.numberFont(context),
                      color: cs.onSurface,
                      fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 6),
            AnimatedBar(
                value: max == 0 ? 0 : e.value / max, color: color, height: 5),
          ]),
        ),
      ]),
    );
  }
}

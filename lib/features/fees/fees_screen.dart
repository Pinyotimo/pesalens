import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../reports/report_service.dart';
import 'fees_model.dart';

/// Where fees and Fuliza interest actually go: totals, the split by category
/// and type, and a per-day view. Purely derived from stored transactions.
class FeesScreen extends StatefulWidget {
  final AppDb db;
  const FeesScreen({super.key, required this.db});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesData {
  final FeeSummary summary;
  final DateRange range;
  _FeesData({required this.summary, required this.range});
}

class _FeesScreenState extends State<FeesScreen> {
  ReportPeriod _period = ReportPeriod.monthly;
  DateTime _anchor = DateTime.now();
  late Future<_FeesData> _future = _load();

  Future<_FeesData> _load() async {
    final range = rangeFor(_period, _anchor);
    final rows = await widget.db.between(
        range.start, range.end.subtract(const Duration(milliseconds: 1)));
    return _FeesData(
      summary: FeeSummary.fromRows(
          rows, range.start, range.end.difference(range.start).inDays),
      range: range,
    );
  }

  void _setPeriod(ReportPeriod p) => setState(() {
        _period = p;
        _anchor = DateTime.now();
        _future = _load();
      });

  @override
  Widget build(BuildContext context) {
    final l10n = AppStrings.of(context);
    final periods = {
      ReportPeriod.daily: l10n.t('reports.daily'),
      ReportPeriod.weekly: l10n.t('reports.weekly'),
      ReportPeriod.monthly: l10n.t('reports.monthly'),
      ReportPeriod.quarterly: l10n.t('reports.quarterly'),
      ReportPeriod.semiAnnual: l10n.t('reports.semiAnnual'),
      ReportPeriod.annual: l10n.t('reports.annual'),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('fees.title'))),
      body: ContentWidth(
        child: FutureBuilder<_FeesData>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ScreenError(
                message: l10n.t('fees.loadError'),
                onRetry: () => setState(() => _future = _load()),
              );
            }
            final data = snap.data!;
            final s = data.summary;
            final byCategory = s.feesByCategory.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));
            final byType = s.feesByType.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in ReportPeriod.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(periods[p]!),
                            selected: _period == p,
                            onSelected: (_) => _setPeriod(p),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(labelFor(_period, data.range),
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                HeroCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.t('fees.feesPaid'),
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85))),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedMoney(
                            value: s.totalFees,
                            style: const TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(children: [
                          Expanded(
                              child: HeroStat(
                                  icon: Icons.receipt_long_rounded,
                                  label: l10n.t('fees.averageFee'),
                                  value: s.averageFee)),
                          Expanded(
                              child: HeroStat(
                                  icon: Icons.label_rounded,
                                  label: l10n.t('fees.withFees'),
                                  value: s.withFees.toDouble())),
                        ]),
                      ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: SoftCard(
                      child: _stat(
                          Icons.savings_rounded,
                          l10n.t('fees.fulizaInterest'),
                          ksh(s.fulizaInterest),
                          s.fulizaCount),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SoftCard(
                      child: _stat(
                          Icons.account_balance_rounded,
                          l10n.t('fees.fulizaBorrowed'),
                          ksh(s.fulizaPrincipal),
                          s.fulizaCount),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                SectionHeader(l10n.t('fees.byCategory')),
                if (byCategory.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(l10n.t('fees.noFees'),
                        style: TextStyle(color: Colors.black54)),
                  )
                else
                  for (final e in byCategory)
                    _barRow(e.key, e.value, s.totalFees,
                        AppColors.warning(context)),
                SectionHeader(l10n.t('fees.byType')),
                for (final e in byType)
                  _barRow(e.key, e.value, s.totalFees, AppColors.brand),
                if (s.dailyFees.any((v) => v > 0)) ...[
                  SectionHeader(l10n.t('fees.daily')),
                  SoftCard(
                    padding: const EdgeInsets.fromLTRB(12, 20, 16, 12),
                    child:
                        SizedBox(height: 170, child: _dailyChart(s.dailyFees)),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _stat(IconData icon, String label, String value, int count) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconBadge(icon: icon, color: AppColors.warning(context), size: 36),
        const SizedBox(height: 8),
        Text(value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(label,
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
        Text(
            s.f(count == 1 ? 'fees.fulizaCountOne' : 'fees.fulizaCountMany',
                {'count': '$count'}),
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
      ],
    );
  }

  Widget _barRow(String label, double value, double total, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
            Text(
                '${ksh(value)}  '
                '${(total == 0 ? 0 : value / total * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                    fontFamily: AppColors.numberFont(context),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          AnimatedBar(
            value: total == 0 ? 0 : value / total,
            color: color,
            height: 7,
          ),
        ],
      ),
    );
  }

  Widget _dailyChart(List<double> values) {
    final l10n = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final max = values.fold<double>(0, (m, v) => v > m ? v : m);
    final maxY = max <= 0 ? 1.0 : max * 1.15;
    final step = values.length > 15
        ? 5
        : values.length > 7
            ? 2
            : 1;
    return BarChart(
      BarChartData(
        maxY: maxY,
        alignment: BarChartAlignment.spaceAround,
        barGroups: [
          for (var i = 0; i < values.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: values[i],
                  width: 8,
                  borderRadius: BorderRadius.circular(3),
                  color: AppColors.warning(context),
                ),
              ],
            ),
        ],
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
              color: cs.outlineVariant.withValues(alpha: 0.4),
              strokeWidth: 1,
              dashArray: [4, 4]),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              interval: maxY / 2,
              getTitlesWidget: (v, meta) => v == 0
                  ? const SizedBox.shrink()
                  : Text(compact(v),
                      style:
                          TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= values.length || i % step != 0) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${i + 1}',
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
            getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
              l10n.f('fees.dayLabel', {
                'n': '${gi + 1}',
                'amount': ksh(rod.toY),
              }),
              TextStyle(color: cs.onInverseSurface, fontSize: 12),
            ),
          ),
        ),
      ),
    );
  }
}

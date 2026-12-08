import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/database.dart';
import '../import/sms_importer.dart';
import 'report_service.dart';

class ReportsScreen extends StatefulWidget {
  final AppDb db;
  const ReportsScreen({super.key, required this.db});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _money = NumberFormat('#,##0');
  ReportPeriod _period = ReportPeriod.monthly;
  DateTime _anchor = DateTime.now();
  late Future<ReportBundle> _future;

  static const _names = {
    ReportPeriod.daily: 'Daily',
    ReportPeriod.weekly: 'Weekly',
    ReportPeriod.monthly: 'Monthly',
    ReportPeriod.quarterly: 'Quarterly',
    ReportPeriod.semiAnnual: 'Semi-annual',
    ReportPeriod.annual: 'Annual',
  };

  static const _colors = [
    Colors.teal, Colors.orange, Colors.indigo, Colors.pink, Colors.green,
    Colors.brown, Colors.purple, Colors.cyan, Colors.amber, Colors.red,
  ];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => _future = ReportService(widget.db).load(_period, _anchor);

  void _go(int n) => setState(() {
        _anchor = shift(_period, _anchor, n);
        _reload();
      });

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await SmsImporter(widget.db).importAll();
      messenger.showSnackBar(SnackBar(content: Text('Import: $res')));
      setState(_reload);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  String _delta(double now, double before) {
    if (before == 0) return '';
    final pct = (now - before) / before * 100;
    return '${pct >= 0 ? '▲' : '▼'} ${pct.abs().toStringAsFixed(0)}% vs previous';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(icon: const Icon(Icons.sms), tooltip: 'Import M-Pesa SMS', onPressed: _import),
        ],
      ),
      body: FutureBuilder<ReportBundle>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          final b = snap.data!;
          final s = b.current;
          final cats = s.byCategory.entries.toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<ReportPeriod>(
                  showSelectedIcon: false,
                  segments: [
                    for (final p in ReportPeriod.values)
                      ButtonSegment(value: p, label: Text(_names[p]!)),
                  ],
                  selected: {_period},
                  onSelectionChanged: (v) => setState(() {
                    _period = v.first;
                    _anchor = DateTime.now();
                    _reload();
                  }),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _go(-1)),
                  Text(labelFor(_period, b.range),
                      style: Theme.of(context).textTheme.titleMedium),
                  IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _go(1)),
                ],
              ),
              Row(children: [
                _card('Income', s.income, Colors.green, ''),
                _card('Spent', s.expenses, Colors.red, _delta(s.expenses, b.previous.expenses)),
              ]),
              Row(children: [
                _card('Fees', s.fees, Colors.orange, ''),
                _card('Net', s.net, s.net >= 0 ? Colors.teal : Colors.red, ''),
              ]),
              const SizedBox(height: 16),
              if (cats.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('No spending in this period')),
                )
              else ...[
                SizedBox(
                  height: 200,
                  child: PieChart(PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 40,
                    sections: [
                      for (var i = 0; i < cats.length; i++)
                        PieChartSectionData(
                          value: cats[i].value,
                          color: _colors[i % _colors.length],
                          title: '${(cats[i].value / s.expenses * 100).toStringAsFixed(0)}%',
                          radius: 60,
                          titleStyle: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                    ],
                  )),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < cats.length; i++)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(radius: 6, backgroundColor: _colors[i % _colors.length]),
                    title: Text(cats[i].key),
                    trailing: Text('KSh ${_money.format(cats[i].value)}'),
                  ),
                const Divider(),
                Text('Top payees', style: Theme.of(context).textTheme.titleSmall),
                for (final e in s.topPayees)
                  ListTile(
                    dense: true,
                    title: Text(e.key),
                    trailing: Text('KSh ${_money.format(e.value)}'),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _card(String title, double v, Color c, String sub) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 12)),
              Text('KSh ${_money.format(v)}',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: c)),
              if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      );
}

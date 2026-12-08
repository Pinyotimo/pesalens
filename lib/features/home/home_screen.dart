import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/format.dart';
import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../import/import_ui.dart';
import '../reports/report_service.dart';
import '../transactions/transaction_details_screen.dart';
import '../transactions/tx_tile.dart';

class _HomeData {
  final ({double balance, DateTime at})? balance;
  final List<double> balanceHistory; // oldest -> newest
  final ReportSummary month;
  final Map<String, double> budgets;
  final double netWorth;
  final bool hasAssets;
  final List<TxRow> recent;
  _HomeData(this.balance, this.balanceHistory, this.month, this.budgets,
      this.netWorth, this.hasAssets, this.recent);
}

class HomeScreen extends StatefulWidget {
  final AppDb db;
  final ProfileController profile;
  final ValueChanged<int> onGoTo; // switch shell tab
  final VoidCallback? onOpenReports;
  final VoidCallback onOpenSettings;
  const HomeScreen({
    super.key,
    required this.db,
    required this.profile,
    required this.onGoTo,
    this.onOpenReports,
    required this.onOpenSettings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<_HomeData> _future = _load();

  Future<_HomeData> _load() async {
    final db = widget.db;
    final r = rangeFor(ReportPeriod.monthly, DateTime.now());
    final month = await db.between(
        r.start, r.end.subtract(const Duration(milliseconds: 1)));
    final recent = await db.recent(30);
    final assets = await db.assetList();
    final bal = await db.latestBalance();
    var net = bal?.balance ?? 0;
    for (final a in assets) {
      net += a.isLiability ? -a.value : a.value;
    }
    final hist = recent
        .where((t) => t.balance != null)
        .map((t) => t.balance!)
        .toList()
        .reversed
        .toList();
    return _HomeData(bal, hist, summarize(month), await db.budgetMap(), net,
        assets.isNotEmpty || bal != null, recent.take(5).toList());
  }

  Future<void> _import() async {
    if (await runImport(context, widget.db) != null && mounted) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<void> _openTx(TxRow r) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) =>
              TransactionDetailsScreen(db: widget.db, transaction: r)),
    );
    if (mounted) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ContentWidth(
          child: FutureBuilder<_HomeData>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) return Center(child: Text('${snap.error}'));
              final d = snap.data!;
              return LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth >= Breakpoints.compact;
                var i = 0;
                Widget stagger(Widget w) => FadeSlideIn(index: i++, child: w);
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                        wide ? 24 : 16, 12, wide ? 24 : 16, 32),
                    children: [
                      stagger(_header(context)),
                      const SizedBox(height: 20),
                      stagger(_balanceHero(context, d)),
                      const SizedBox(height: 16),
                      stagger(_monthRow(context, d, wide)),
                      const SizedBox(height: 16),
                      stagger(_budgetCard(context, d)),
                      stagger(SoftCard(
                        onTap: () {
                          widget.onOpenReports?.call();
                        },
                        child: Row(
                          children: [
                            IconBadge(
                              icon: Icons.insights_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 40,
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Reports: daily to annual, top payees and fees',
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 20),
                          ],
                        ),
                      )),
                      stagger(SectionHeader('Recent activity',
                          action: d.recent.isEmpty ? null : 'See all',
                          onAction: () => widget.onGoTo(1))),
                      stagger(d.recent.isEmpty
                          ? SoftCard(
                              child: EmptyState(
                                icon: Icons.receipt_long_rounded,
                                title: 'No transactions yet',
                                message:
                                    'Import your M-Pesa messages to get started.',
                                actionLabel: 'Import messages',
                                onAction: _import,
                              ),
                            )
                          : SoftCard(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 6, horizontal: 4),
                              child: Column(children: [
                                for (var k = 0; k < d.recent.length; k++) ...[
                                  if (k > 0)
                                    Divider(
                                        indent: 68,
                                        color: cs.outlineVariant
                                            .withValues(alpha: 0.3)),
                                  TxTile(
                                      row: d.recent[k],
                                      showDate: true,
                                      onTap: () => _openTx(d.recent[k])),
                                ],
                              ]),
                            )),
                    ],
                  ),
                );
              });
            },
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.profile,
      builder: (_, __) {
        final name =
            widget.profile.name.isEmpty ? null : widget.profile.firstName;
        return Row(children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: cs.primary,
            child: Text(widget.profile.initials,
                style: TextStyle(
                    color: cs.onPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 16)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(greeting(),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              Text(
                  name == null
                      ? 'Welcome to Pesa Planner'
                      : 'Welcome back, $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge),
            ]),
          ),
          IconButton.filledTonal(
              tooltip: 'Import M-Pesa messages',
              icon: const Icon(Icons.sms_rounded),
              onPressed: _import),
          const SizedBox(width: 4),
          IconButton.filledTonal(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_rounded),
              onPressed: widget.onOpenSettings),
        ]);
      },
    );
  }

  Widget _balanceHero(BuildContext context, _HomeData d) {
    final bal = d.balance;
    if (bal == null) {
      return HeroCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.waving_hand_rounded, size: 30),
          const SizedBox(height: 12),
          const Text('Let’s get you set up',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
              'Import your M-Pesa messages and Pesa Planner will track your '
              'spending, budgets and balance automatically.',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88), height: 1.4)),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF0B7C80)),
            onPressed: _import,
            icon: const Icon(Icons.sms_rounded),
            label: const Text('Import M-Pesa messages'),
          ),
        ]),
      );
    }
    final spots = [
      for (var k = 0; k < d.balanceHistory.length; k++)
        FlSpot(k.toDouble(), d.balanceHistory[k])
    ];
    return HeroCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('M-Pesa balance',
                  style:
                      TextStyle(color: Colors.white.withValues(alpha: 0.85))),
              const Spacer(),
              Text('as of ${DateFormat('d MMM, h:mm a').format(bal.at)}',
                  style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.7))),
            ]),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedMoney(
                  value: bal.balance,
                  style: const TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1)),
            ),
          ]),
        ),
        SizedBox(
          height: 78,
          child: spots.length < 2
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: LineChart(
                    LineChartData(
                      gridData: const FlGridData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      lineTouchData: const LineTouchData(enabled: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          barWidth: 3,
                          color: Colors.white,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.32),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                  ),
                ),
        ),
      ]),
    );
  }

  Widget _monthRow(BuildContext context, _HomeData d, bool wide) {
    final month = DateFormat('MMMM').format(DateTime.now());
    final tiles = [
      _stat(context, 'Income · $month', d.month.income,
          Icons.south_west_rounded, AppColors.income(context), null),
      _stat(context, 'Spent · $month', d.month.expenses,
          Icons.north_east_rounded, AppColors.expense(context), null),
      _stat(
          context,
          'Net worth',
          d.netWorth,
          Icons.account_balance_wallet_rounded,
          Theme.of(context).colorScheme.primary,
          () => widget.onGoTo(3)),
    ];
    if (wide) {
      return Row(children: [
        for (var k = 0; k < tiles.length; k++) ...[
          if (k > 0) const SizedBox(width: 12),
          Expanded(child: tiles[k]),
        ],
      ]);
    }
    return Column(children: [
      Row(children: [
        Expanded(child: tiles[0]),
        const SizedBox(width: 12),
        Expanded(child: tiles[1]),
      ]),
      const SizedBox(height: 12),
      tiles[2],
    ]);
  }

  Widget _stat(BuildContext context, String label, double v, IconData icon,
      Color color, VoidCallback? onTap) {
    final cs = Theme.of(context).colorScheme;
    return SoftCard(
      onTap: onTap,
      child: Row(children: [
        IconBadge(icon: icon, color: color, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AnimatedMoney(
                  value: v,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _budgetCard(BuildContext context, _HomeData d) {
    final cs = Theme.of(context).colorScheme;
    final limit = d.budgets.values.fold<double>(0, (a, b) => a + b);
    if (limit == 0) {
      return SoftCard(
        onTap: () => widget.onGoTo(3),
        child: Row(children: [
          IconBadge(icon: Icons.pie_chart_rounded, color: cs.primary, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Set a monthly budget',
                  style: Theme.of(context).textTheme.titleMedium),
              Text('Stay on top of spending by category.',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded),
        ]),
      );
    }
    final spent = d.budgets.keys
        .fold<double>(0, (a, k) => a + (d.month.byCategory[k] ?? 0));
    final ratio = spent / limit;
    final color = ratio >= 1
        ? AppColors.expense(context)
        : ratio >= 0.8
            ? AppColors.warning(context)
            : cs.primary;
    final left = limit - spent;
    return SoftCard(
      onTap: () => widget.onGoTo(3),
      child: Row(children: [
        RingGauge(
          value: ratio,
          color: color,
          size: 84,
          stroke: 9,
          child: Text('${(ratio * 100).round()}%',
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        const SizedBox(width: 18),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Monthly budget',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(left >= 0 ? '${ksh(left)} left' : '${ksh(-left)} over budget',
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w800, fontSize: 18)),
            Text('${ksh(spent)} of ${ksh(limit)} spent',
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }
}

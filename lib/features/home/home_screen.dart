import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/categories.dart';
import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/profile.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../../core/security/app_lock_controller.dart';
import '../shell/guidance.dart';
import '../charts/analysis_screen.dart';
import '../charts/chart_data.dart';
import '../more/sms_permissions_screen.dart';
import '../notifications/notifications_settings_screen.dart';
import 'data_health.dart';
import '../shell/quick_add.dart';
import '../transactions/tag_store.dart';
import '../import/import_ui.dart';
import '../reports/report_service.dart';
import '../transactions/transaction_details_screen.dart';
import '../recurring/recurring_detector.dart';
import '../transactions/tx_tile.dart';

class _HomeData {
  final ({double balance, DateTime at})? balance;
  final List<double> balanceHistory; // oldest -> newest
  final ReportSummary month;
  final Map<String, double> budgets;
  final double netWorth;
  final bool hasAssets;
  final List<TxRow> recent;
  final Map<String, List<TagChip>> tagsByCode;
  final List<RecurringPayment> billsDue;
  final bool themePicked;
  final bool checklistDismissed;
  final DataHealth health;
  _HomeData(
      this.balance,
      this.balanceHistory,
      this.month,
      this.budgets,
      this.netWorth,
      this.hasAssets,
      this.recent,
      this.tagsByCode,
      this.billsDue,
      this.themePicked,
      this.checklistDismissed,
      this.health,
      {this.balanceDelta});

  /// Percent change in the wallet balance since the month began.
  final double? balanceDelta;
}

/// A deterministic, on-device summary of the current month. No network or LLM
/// call is made; the Home hero labels it as a local insight.
class DashboardInsight {
  final IconData icon;
  final String title;
  final String detail;
  final bool alert;

  const DashboardInsight({
    required this.icon,
    required this.title,
    required this.detail,
    this.alert = false,
  });

  static DashboardInsight local(
    BuildContext context, {
    required double spent,
    required double budgetedSpent,
    required double budget,
    required Map<String, double> byCategory,
    required double fees,
  }) {
    final s = AppStrings.of(context);
    final top = byCategory.isEmpty
        ? null
        : byCategory.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final unbudgeted = spent - budgetedSpent;
    final unbudgetedPositive = unbudgeted > 0 ? unbudgeted : 0.0;
    if (budget > 0 && budgetedSpent >= budget) {
      return DashboardInsight(
        icon: Icons.warning_rounded,
        title: s.t('home.insight.overBudgetTitle'),
        detail: s.f('home.insight.overBudgetDetail', {
          'over': ksh(budgetedSpent - budget),
          'budget': ksh(budget),
        }),
        alert: true,
      );
    }
    if (budget > 0 && budgetedSpent / budget >= 0.8) {
      return DashboardInsight(
        icon: Icons.savings_outlined,
        title: s.t('home.insight.almostTitle'),
        detail: s.f('home.insight.almostDetail', {
          'left': ksh(budget - budgetedSpent),
          'budget': ksh(budget),
        }),
      );
    }
    if (budget > 0 &&
        unbudgetedPositive > 0 &&
        unbudgetedPositive >= spent * 0.5) {
      return DashboardInsight(
        icon: Icons.tune_rounded,
        title: s.t('home.insight.aLotTitle'),
        detail: s.f('home.insight.aLotDetail', {
          'unbudgeted': ksh(unbudgetedPositive),
          'spent': ksh(spent),
        }),
      );
    }
    if (top != null && spent > 0 && top.value / spent >= 0.4) {
      final share = top.value / spent * 100;
      return DashboardInsight(
        icon: categoryIcon(top.key),
        title: s.f('home.insight.biggestTitle', {'category': top.key}),
        detail: s.f('home.insight.biggestDetail', {
          'value': ksh(top.value),
          'share': share.round().toString(),
        }),
      );
    }
    if (fees > 0) {
      return DashboardInsight(
        icon: Icons.receipt_long_rounded,
        title: s.t('home.insight.feesTitle'),
        detail: s.f('home.insight.feesDetail', {'fees': ksh(fees)}),
      );
    }
    if (spent == 0) {
      return DashboardInsight(
        icon: Icons.spa_rounded,
        title: s.t('home.insight.cleanTitle'),
        detail: s.t('home.insight.cleanDetail'),
      );
    }
    return DashboardInsight(
      icon: Icons.trending_up_rounded,
      title: s.t('home.insight.steadyTitle'),
      detail: s.f('home.insight.steadyDetail', {
        'category': top?.key ?? 'other',
        'value': ksh(top?.value ?? 0),
      }),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final AppDb db;
  final ProfileController profile;
  final ValueChanged<int> onGoTo; // switch shell tab
  final VoidCallback? onOpenReports;
  final VoidCallback onOpenSettings;
  final AppLockController? appLockController;
  const HomeScreen({
    super.key,
    required this.db,
    required this.profile,
    required this.onGoTo,
    this.onOpenReports,
    required this.onOpenSettings,
    this.appLockController,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Color get _onHero => AppColors.onHero(context);
  bool _checklistHidden = false;

  late Future<_HomeData> _future = _load();

  /// Backup-folder status arrives after first paint so a slow or failing
  /// file-system read can never keep Home on its loading spinner.
  DataHealth? _fullHealth;

  Future<_HomeData> _load() async {
    final db = widget.db;
    DataHealth.load(db).then((h) {
      if (mounted) setState(() => _fullHealth = h);
    }, onError: (_) {});
    final r = rangeFor(ReportPeriod.monthly, DateTime.now());
    final month = await db.between(
        r.start, r.end.subtract(const Duration(milliseconds: 1)));
    final recent = await db.recent(30);
    final tags = await db.tagsByCode(recent.map((t) => t.code).toList());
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
    final now = DateTime.now();
    final history =
        await db.between(now.subtract(const Duration(days: 400)), now);
    final bills = billsDueSoon(detectRecurring(history, now: now), now);
    // Change since the last M-Pesa balance before this month. Skipped when the
    // headline balance is from elsewhere (a bank SMS) or nothing moved yet.
    double? balanceDelta;
    final wallet = walletRows(history);
    if (bal != null && wallet.isNotEmpty && wallet.last.timestamp == bal.at) {
      final before = wallet.where((t) => t.timestamp.isBefore(r.start));
      final opening = before.isEmpty ? 0.0 : before.last.balance!;
      if (opening > 0 && !bal.at.isBefore(r.start)) {
        balanceDelta = (bal.balance - opening) / opening * 100;
      }
    }
    return _HomeData(
        balanceDelta: balanceDelta,
        bal,
        hist,
        summarize(month),
        await db.budgetMap(),
        net,
        assets.isNotEmpty || bal != null,
        recent.take(5).toList(),
        tags,
        bills,
        await GuidanceStore.themePicked(),
        await GuidanceStore.checklistDismissed(),
        await DataHealth.loadQuick(widget.db));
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
      appRoute((_) => TransactionDetailsScreen(db: widget.db, transaction: r)),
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
    final s = AppStrings.of(context);
    return Scaffold(
      body: SafeArea(
        child: ContentWidth(
          child: FutureBuilder<_HomeData>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return ScreenError(
                  message: s.t('home.loadError'),
                  onRetry: () => setState(() => _future = _load()),
                );
              }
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
                      const SizedBox(height: 12),
                      stagger(_health(context, d)),
                      if (!d.checklistDismissed && !_checklistHidden) ...[
                        const SizedBox(height: 16),
                        stagger(_checklist(context, d)),
                      ],
                      const SizedBox(height: 16),
                      stagger(_monthRow(context, d, wide)),
                      const SizedBox(height: 16),
                      stagger(_budgetCard(context, d)),
                      if (d.billsDue.isNotEmpty)
                        stagger(_billsCard(context, d)),
                      stagger(Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SoftCard(
                          onTap: () => Navigator.push(context,
                              appRoute((_) => AnalysisScreen(db: widget.db))),
                          child: Row(children: [
                            IconBadge(
                                icon: Icons.donut_large_rounded,
                                color: Theme.of(context).colorScheme.primary,
                                size: 40),
                            const SizedBox(width: 12),
                            Expanded(child: Text(s.t('analysis.title'))),
                            const Icon(Icons.chevron_right_rounded, size: 20),
                          ]),
                        ),
                      )),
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
                            Expanded(
                              child: Text(
                                s.t('home.reports'),
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 20),
                          ],
                        ),
                      )),
                      if (d.recent.isEmpty)
                        stagger(const ContextTip(
                            id: 'home_empty', messageKey: 'tip.homeEmpty')),
                      stagger(SectionHeader(s.t('home.recent'),
                          action: d.recent.isEmpty ? null : s.t('home.seeAll'),
                          onAction: () => widget.onGoTo(1))),
                      stagger(d.recent.isEmpty
                          ? SoftCard(
                              child: EmptyState(
                                icon: Icons.receipt_long_rounded,
                                title: s.t('home.noTransactions'),
                                message: s.t('home.noTransactionsBody'),
                                actionLabel: s.t('home.importAction'),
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
                                      tags: d.tagsByCode[d.recent[k].code] ??
                                          const [],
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

  Widget _health(BuildContext context, _HomeData d) {
    void open(Widget screen) =>
        Navigator.push(context, appRoute((_) => screen)).then((_) {
          if (mounted) setState(() => _future = _load());
        });
    return ListenableBuilder(
      listenable: widget.appLockController ?? widget.profile,
      builder: (_, __) => DataHealthStrip(
        health: _fullHealth ?? d.health,
        lockEnabled: widget.appLockController?.enabled ?? false,
        onSync: () => open(SmsPermissionsScreen(db: widget.db)),
        onReview: () => open(SmsPermissionsScreen(db: widget.db)),
        onBackup: () => open(NotificationsSettingsScreen(db: widget.db)),
        onLock: widget.onOpenSettings,
      ),
    );
  }

  Widget _checklist(BuildContext context, _HomeData d) {
    return FirstRunChecklist(
      steps: [
        ChecklistStep(
          id: 'data',
          icon: Icons.sms_rounded,
          titleKey: 'checklist.dataTitle',
          hintKey: 'checklist.dataHint',
          done: d.balance != null || d.recent.isNotEmpty,
          onTap: _import,
        ),
        ChecklistStep(
          id: 'budget',
          icon: Icons.pie_chart_rounded,
          titleKey: 'checklist.budgetTitle',
          hintKey: 'checklist.budgetHint',
          done: d.budgets.isNotEmpty,
          onTap: () => widget.onGoTo(3),
        ),
        ChecklistStep(
          id: 'theme',
          icon: Icons.palette_rounded,
          titleKey: 'checklist.themeTitle',
          hintKey: 'checklist.themeHint',
          done: d.themePicked,
          onTap: widget.onOpenSettings,
        ),
        ChecklistStep(
          id: 'lock',
          icon: Icons.lock_outline_rounded,
          titleKey: 'checklist.lockTitle',
          hintKey: 'checklist.lockHint',
          done: widget.appLockController?.enabled ?? false,
          optional: true,
          onTap: widget.onOpenSettings,
        ),
      ],
      onDismiss: () {
        setState(() => _checklistHidden = true);
        GuidanceStore.dismissChecklist();
      },
    );
  }

  Widget _billsCard(BuildContext context, _HomeData d) {
    final cs = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final now = DateTime.now();
    String due(RecurringPayment p) {
      final n = p.daysUntilDue(now);
      if (n == 0) return s.t('home.billToday');
      if (n == 1) return s.t('home.billTomorrow');
      if (n > 1) return s.f('home.billInDays', {'n': '$n'});
      return s.f('home.billOverdue', {'n': '${-n}'});
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              IconBadge(
                  icon: Icons.event_repeat_rounded,
                  color: cs.primary,
                  size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(s.t('home.billsTitle'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 8),
            for (final p in d.billsDue.take(3))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.payee,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(due(p),
                            style: TextStyle(
                                color: p.daysUntilDue(now) < 0
                                    ? cs.error
                                    : cs.onSurfaceVariant,
                                fontSize: 12)),
                      ],
                    ),
                  ),
                  Text(ksh(p.amount),
                      style: TextStyle(
                          fontFamily: AppColors.numberFont(context),
                          fontWeight: FontWeight.w600)),
                ]),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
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
              Text(s.greeting,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              Text(
                  name == null
                      ? s.t('home.welcome')
                      : s.f('home.welcomeBack', {'name': name}),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge),
            ]),
          ),
          IconButton.filledTonal(
              tooltip: s.t('home.import'),
              icon: const Icon(Icons.sms_rounded),
              onPressed: _import),
          const SizedBox(width: 4),
          IconButton.filledTonal(
              tooltip: s.t('home.settings'),
              icon: const Icon(Icons.settings_rounded),
              onPressed: widget.onOpenSettings),
        ]);
      },
    );
  }

  Widget _balanceHero(BuildContext context, _HomeData d) {
    final s = AppStrings.of(context);
    final bal = d.balance;
    if (bal == null) {
      return HeroCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.waving_hand_rounded, size: 30),
          const SizedBox(height: 12),
          Text(
            s.t('home.setupTitle'),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(s.t('home.setupBody'),
              style: TextStyle(
                  color: _onHero.withValues(alpha: 0.88), height: 1.4)),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: _onHero,
                foregroundColor: AppColors.heroAction(context)),
            onPressed: _import,
            icon: const Icon(Icons.sms_rounded),
            label: Text(s.t('home.import')),
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(
                foregroundColor: _onHero, minimumSize: const Size(48, 48)),
            onPressed: () => showQuickAdd(context, widget.db),
            child: Text(s.t('tx.emptyManual')),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(s.t('home.balance'),
                    style: TextStyle(color: _onHero.withValues(alpha: 0.85))),
                const Spacer(),
                Text(
                    s.f('home.asOf', {
                      'date': DateFormat('d MMM, h:mm a').format(bal.at),
                    }),
                    style: TextStyle(
                        fontSize: 11, color: _onHero.withValues(alpha: 0.7))),
              ]),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedMoney(
                    value: bal.balance,
                    style: const TextStyle(
                        fontSize: 46,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1)),
              ),
              if (d.balanceDelta != null) _DeltaChip(d.balanceDelta!),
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
                            color: _onHero,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  _onHero.withValues(alpha: 0.32),
                                  _onHero.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      duration: AppMotion.duration(context, AppMotion.slow),
                      curve: Curves.easeOutCubic,
                    ),
                  ),
          ),
          _heroSnapshot(d),
        ],
      ),
    );
  }

  /// Balance hero's lower half: this-month spend vs budget, top category and
  /// one deterministic insight computed on device. No network or LLM call, so
  /// it is safe to show before the user opts into AI anywhere.
  Widget _heroSnapshot(_HomeData d) {
    final s = AppStrings.of(context);
    final spent = d.month.expenses;
    final budget = d.budgets.values.fold<double>(0, (a, b) => a + b);
    final budgetedSpent = d.budgets.keys
        .fold<double>(0, (a, k) => a + (d.month.byCategory[k] ?? 0));
    final top = d.month.byCategory.isEmpty
        ? null
        : d.month.byCategory.entries
            .reduce((a, b) => a.value >= b.value ? a : b);
    final insight = DashboardInsight.local(
      context,
      spent: spent,
      budgetedSpent: budgetedSpent,
      budget: budget,
      byCategory: d.month.byCategory,
      fees: d.month.fees,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights_rounded, size: 18),
              const SizedBox(width: 8),
              Text(
                s.t('home.snapshot'),
                style: TextStyle(
                  color: _onHero,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                s.t('home.local'),
                style: TextStyle(
                  fontSize: 11,
                  color: _onHero.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _HeroPill(s.t('home.spent'), ksh(spent), 1),
              const SizedBox(width: 8),
              _HeroPill(
                s.t('home.budget'),
                budget > 0
                    ? s.f('home.spentOf', {
                        'spent': ksh(budgetedSpent),
                        'limit': ksh(budget),
                      })
                    : s.t('home.noBudget'),
                1,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _HeroPill(
            s.t('home.topCategory'),
            top == null ? '—' : '${top.key} · ${ksh(top.value)}',
            0,
          ),
          const SizedBox(height: 12),
          budget > 0
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (budgetedSpent / budget).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: _onHero.withValues(alpha: 0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(_onHero),
                  ),
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    height: 6,
                    color: _onHero.withValues(alpha: 0.2),
                  ),
                ),
          const SizedBox(height: 6),
          Text(
            budget > 0
                ? budgetedSpent > budget
                    ? s.f('home.overOf', {
                        'over': ksh(budgetedSpent - budget),
                        'budget': ksh(budget),
                      })
                    : s.f('home.leftOf', {
                        'left': ksh(budget - budgetedSpent),
                        'budget': ksh(budget),
                      })
                : s.t('home.addBudgetHint'),
            style: TextStyle(
              fontSize: 12,
              color: _onHero.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _onHero.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(insight.icon, size: 26, color: _onHero),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        insight.title,
                        style: TextStyle(
                          color: _onHero,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        insight.detail,
                        style: TextStyle(
                          color: _onHero.withValues(alpha: 0.9),
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _monthRow(BuildContext context, _HomeData d, bool wide) {
    final s = AppStrings.of(context);
    final month = s.monthName(DateTime.now());
    final tiles = [
      _stat(context, s.f('home.income', {'month': month}), d.month.income,
          Icons.south_west_rounded, AppColors.income(context), null),
      _stat(context, s.f('home.spentStat', {'month': month}), d.month.expenses,
          Icons.north_east_rounded, AppColors.expense(context), null),
      _stat(
          context,
          s.t('home.netWorth'),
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
    final s = AppStrings.of(context);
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
              Text(s.t('home.setBudget'),
                  style: Theme.of(context).textTheme.titleMedium),
              Text(s.t('home.setBudgetHint'),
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
            Text(s.t('home.monthlyBudget'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
                left >= 0
                    ? s.f('home.left', {'left': ksh(left)})
                    : s.f('home.over', {
                        'over': ksh(-left),
                        'budget': ksh(limit),
                      }),
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w800, fontSize: 18)),
            Text(
                s.f('home.spentOf', {
                  'spent': ksh(spent),
                  'limit': ksh(limit),
                }),
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }
}

/// How the balance moved this month. It sits on the plain surface colour so
/// green and red stay readable over any hero gradient.
class _DeltaChip extends StatelessWidget {
  const _DeltaChip(this.percent);

  final double percent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = percent.abs() < 0.05
        ? cs.onSurfaceVariant
        : percent > 0
            ? AppColors.income(context)
            : AppColors.expense(context);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        AppStrings.of(context)
            .f('home.sinceMonthStart', {'change': percentChange(percent)}),
        style: TextStyle(
            fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill(this.label, this.value, this.flex);

  final String label;
  final String value;
  final int flex;

  @override
  Widget build(BuildContext context) {
    final onHero = AppColors.onHero(context);
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: onHero.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: onHero.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppColors.numberFont(context),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: onHero,
            ),
          ),
        ],
      ),
    );
    // flex 0 = full width (used in a vertical Column); otherwise flex along
    // the Row's horizontal axis.
    if (flex == 0) return content;
    return Expanded(flex: flex, child: content);
  }
}

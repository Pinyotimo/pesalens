import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../core/profile.dart';
import '../../core/security/app_lock_controller.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import '../ai/ai_insights_screen.dart';
import '../assets/assets_screen.dart';
import '../charts/analysis_screen.dart';
import '../goals/goals_screen.dart';
import '../help/help_screen.dart';
import '../budget/budget_screen.dart';
import '../home/home_screen.dart';
import '../more/more_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';
import '../transactions/transaction_details_screen.dart';
import '../transactions/transactions_screen.dart';
import 'app_router.dart';
import 'guidance.dart';
import 'quick_add.dart';
import 'search_screen.dart';

/// One shell tab. The index is the contract: it is the order in the bar/rail,
/// the index passed to [HomeScreen.onGoTo], and the index in [AppRoutes.tabs].
class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Adaptive navigation: bottom bar on phones, side rail on tablets/desktop.
///
/// Five tabs: Home, Transactions, Insights, Budgets, More. All five stay
/// mounted in an [IndexedStack], so scrolling, selection and filters survive
/// switching tabs. Assets, Reports, Settings and AI Insights remain reachable
/// from More (and from deep links).
class AppShell extends StatefulWidget {
  final AppDb db;
  final ThemeController themeController;
  final ProfileController profile;
  final AppLockController? appLockController;

  const AppShell({
    super.key,
    required this.db,
    required this.themeController,
    required this.profile,
    this.appLockController,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _tabCount = 5;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    ShellNavigator.onTabSelected = _goToTab;
    ShellNavigator.onOpenRoute = _openRoute;
  }

  @override
  void dispose() {
    ShellNavigator.onTabSelected = null;
    ShellNavigator.onOpenRoute = null;
    super.dispose();
  }

  void _goToTab(int index) {
    if (index < 0 || index >= _tabCount || index == _index) return;
    setState(() => _index = index);
  }

  void _openSettings() {
    Navigator.push(
      context,
      appRoute(
        (_) => SettingsScreen(
          db: widget.db,
          controller: widget.themeController,
          profile: widget.profile,
          appLockController: widget.appLockController,
        ),
      ),
    );
  }

  Widget _pages() {
    return IndexedStack(
      index: _index,
      children: [
        HomeScreen(
          key: const ValueKey('tab-home'),
          db: widget.db,
          profile: widget.profile,
          onGoTo: _goToTab,
          // Home keeps its original Reports entry point (unchanged behaviour).
          onOpenReports: () => Navigator.push(
            context,
            appRoute((_) => ReportsScreen(db: widget.db)),
          ),
          onOpenSettings: _openSettings,
          appLockController: widget.appLockController,
        ),
        TransactionsScreen(
          key: const ValueKey('tab-transactions'),
          db: widget.db,
        ),
        AiInsightsScreen(
          key: const ValueKey('tab-insights'),
          db: widget.db,
        ),
        BudgetScreen(
          key: const ValueKey('tab-budgets'),
          db: widget.db,
        ),
        MoreScreen(
          key: const ValueKey('tab-more'),
          db: widget.db,
          themeController: widget.themeController,
          profile: widget.profile,
          appLockController: widget.appLockController,
        ),
      ],
    );
  }

  bool _openRoute(String path, Uri uri, Object? args) {
    switch (path) {
      case AppRoutes.reports:
        _pushPage(() => ReportsScreen(db: widget.db));
        return true;
      case AppRoutes.settings:
        _pushPage(() => SettingsScreen(
              db: widget.db,
              controller: widget.themeController,
              profile: widget.profile,
              appLockController: widget.appLockController,
            ));
        return true;
      case AppRoutes.assets:
        _pushPage(() => AssetsScreen(db: widget.db));
        return true;
      case AppRoutes.goals:
        _pushPage(() => GoalsScreen(db: widget.db));
        return true;
      case AppRoutes.aiInsights:
        _pushPage(() => AiInsightsScreen(db: widget.db));
        return true;
      case AppRoutes.analysis:
        _pushPage(() => AnalysisScreen(db: widget.db));
        return true;
      case AppRoutes.help:
        _pushPage(() => HelpScreen(db: widget.db));
        return true;
      case AppRoutes.search:
        _pushPage(() => SearchScreen(
              db: widget.db,
              query: uri.queryParameters['q'],
            ));
        return true;
      case AppRoutes.quickAdd:
        showQuickAdd(context, widget.db);
        return true;
    }

    final code = AppRoutes.transactionCode(uri);
    if (code != null) {
      _openTransaction(code);
      return true;
    }
    return false;
  }

  void _pushPage(Widget Function() builder) {
    Navigator.push(context, appRoute((_) => builder()));
  }

  Future<void> _openTransaction(String code) async {
    final transaction = await widget.db.transactionByCode(code);
    if (!mounted) return;
    if (transaction == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Transaction $code not found')),
      );
      return;
    }
    _pushPage(() => TransactionDetailsScreen(
          db: widget.db,
          transaction: transaction,
        ));
  }

  Widget _globalActions() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FloatingActionButton(
          heroTag: 'search',
          tooltip: 'Search',
          mini: true,
          onPressed: () => ShellNavigator.open(context, AppRoutes.search),
          child: const Icon(Icons.search_rounded),
        ),
        const SizedBox(width: 12),
        FloatingActionButton(
          heroTag: 'quick-add',
          tooltip: 'Quick add',
          onPressed: () => showQuickAdd(context, widget.db),
          child: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tabs = <_Tab>[
      _Tab(s.t('nav.home'), Icons.home_outlined, Icons.home_rounded),
      _Tab(s.t('nav.transactions'), Icons.receipt_long_outlined,
          Icons.receipt_long_rounded),
      _Tab(s.t('nav.insights'), Icons.insights_rounded, Icons.insights_rounded),
      _Tab(s.t('nav.budgets'), Icons.pie_chart_outline_rounded,
          Icons.pie_chart_rounded),
      _Tab(
          s.t('nav.more'), Icons.more_horiz_outlined, Icons.more_horiz_rounded),
    ];
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= Breakpoints.compact;
    final pages = _pages();

    // Back from any other tab returns to Home first; Home exits the app.
    Widget guard(Widget child) => PopScope(
          canPop: _index == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _goToTab(0);
          },
          child: child,
        );

    if (wide) {
      return guard(Scaffold(
        body: Row(
          children: [
            SafeArea(
              child: NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: _goToTab,
                extended: width >= 1100,
                labelType: width >= 1100
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: IconButton(
                        tooltip: 'Settings',
                        icon: const Icon(Icons.settings_rounded),
                        onPressed: _openSettings,
                      ),
                    ),
                  ),
                ),
                destinations: [
                  for (final tab in tabs)
                    NavigationRailDestination(
                      icon: Icon(tab.icon),
                      selectedIcon: Icon(tab.selectedIcon),
                      label: Text(tab.label),
                    ),
                ],
              ),
            ),
            Expanded(child: pages),
          ],
        ),
        floatingActionButton: _globalActions(),
      ));
    }

    return guard(Scaffold(
      body: pages,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _goToTab,
        destinations: [
          for (final tab in tabs)
            NavigationDestination(
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.selectedIcon),
              label: tab.label,
            ),
        ],
      ),
      floatingActionButton: _globalActions(),
    ));
  }
}

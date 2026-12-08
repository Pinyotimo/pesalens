import 'package:flutter/material.dart';
import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import '../assets/assets_screen.dart';
import '../budget/budget_screen.dart';
import '../home/home_screen.dart';
import '../more/more_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';
import '../transactions/transactions_screen.dart';

/// Adaptive navigation: bottom bar on phones, side rail on tablets/desktop.
class AppShell extends StatefulWidget {
  final AppDb db;
  final ThemeController themeController;
  final ProfileController profile;
  const AppShell(
      {super.key,
      required this.db,
      required this.themeController,
      required this.profile});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Activity'),
    (Icons.grid_view_rounded, Icons.more_horiz, 'More'),
    (Icons.pie_chart_outline_rounded, Icons.pie_chart_rounded, 'Budget'),
    (
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet_rounded,
      'Assets'
    ),
  ];

  void _go(int i) => setState(() => _index = i);

  void _openSettings() => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SettingsScreen(
              db: widget.db,
              controller: widget.themeController,
              profile: widget.profile),
        ),
      );

  // Screens are rebuilt when selected so they always show fresh data
  // (e.g. after an import or a category change on another tab).
  Widget _page() => switch (_index) {
        0 => HomeScreen(
            key: const ValueKey('home'),
            db: widget.db,
            profile: widget.profile,
            onGoTo: _go,
            onOpenReports: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ReportsScreen(db: widget.db)),
                ),
            onOpenSettings: _openSettings),
        1 => TransactionsScreen(key: const ValueKey('tx'), db: widget.db),
        3 => BudgetScreen(key: const ValueKey('budget'), db: widget.db),
        4 => AssetsScreen(key: const ValueKey('assets'), db: widget.db),
        _ => MoreScreen(
            key: const ValueKey('more'),
            db: widget.db,
            themeController: widget.themeController,
            profile: widget.profile),
      };

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= Breakpoints.compact;
    final body = AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.02), end: Offset.zero)
              .animate(anim),
          child: child,
        ),
      ),
      child: _page(),
    );

    if (wide) {
      final extended = width >= 1100;
      return Scaffold(
        body: Row(children: [
          SafeArea(
            child: NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: _go,
              extended: extended,
              labelType: extended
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
                        onPressed: _openSettings),
                  ),
                ),
              ),
              destinations: [
                for (final i in _items)
                  NavigationRailDestination(
                    icon: Icon(i.$1),
                    selectedIcon: Icon(i.$2),
                    label: Text(i.$3),
                  ),
              ],
            ),
          ),
          Expanded(child: body),
        ]),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: [
          for (final i in _items)
            NavigationDestination(
                icon: Icon(i.$1), selectedIcon: Icon(i.$2), label: i.$3),
        ],
      ),
    );
  }
}

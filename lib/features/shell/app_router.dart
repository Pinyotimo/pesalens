import 'package:flutter/material.dart';

/// Deep-link routes for Pesa Planner.
///
/// Tab routes switch the shell tab and drop any page opened on top. Everything
/// else is a page route that is pushed over the current tab. The shell owns the
/// page builders, so this file stays free of screen imports.
///
/// There is no go_router: `AppRouter.open` is the single in-app entry point
/// (deep links, notifications, quick actions and tests). The same table can be
/// handed to `MaterialApp.routes` later if URL-based cold starts are wanted.
abstract final class AppRoutes {
  static const String home = '/home';
  static const String transactions = '/transactions';
  static const String insights = '/insights';
  static const String budgets = '/budgets';
  static const String more = '/more';

  static const String reports = '/reports';
  static const String settings = '/settings';
  static const String assets = '/assets';
  static const String goals = '/goals';
  static const String aiInsights = '/ai';
  static const String analysis = '/analysis';
  static const String help = '/help';

  static const String search = '/search';
  static const String quickAdd = '/quick-add';
  static const String transaction = '/tx';

  /// Tab order — also the indices used by [HomeScreen.onGoTo].
  static const List<String> tabs = <String>[
    home,
    transactions,
    insights,
    budgets,
    more,
  ];

  /// Parses a path or a URI-ish link. A missing leading slash is tolerated.
  static Uri parse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return Uri.parse(home);
    final normalized = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    final uri = Uri.tryParse(normalized);
    return uri ?? Uri.parse(home);
  }

  /// Path of [uri], falling back to Home for an empty path.
  static String path(Uri uri) => uri.path.isEmpty ? home : uri.path;

  /// Index of [path] as a tab, or null when it is a page route.
  static int? tabFor(String path) {
    switch (path) {
      case home:
        return 0;
      case transactions:
        return 1;
      case insights:
        return 2;
      case budgets:
        return 3;
      case more:
        return 4;
      default:
        return null;
    }
  }

  /// Transaction code for `/tx/<code>`, or null for other routes.
  static String? transactionCode(Uri uri) {
    const prefix = '$transaction/';
    if (!uri.path.startsWith(prefix)) return null;
    final code = Uri.decodeComponent(uri.path.substring(prefix.length));
    return code.isEmpty ? null : code;
  }
}

/// Navigation handle for deep links and global actions.
///
/// [AppShell] installs the two callbacks while it is in the tree; that is what
/// lets a route opened from a pushed screen still land on the right tab.
final class ShellNavigator {
  ShellNavigator._();

  /// Switch to [index] (0-4). Installed by [AppShell].
  static void Function(int index)? onTabSelected;

  /// Push a non-tab route. Returns true when [AppShell] handled it.
  static bool Function(String path, Uri uri, Object? args)? onOpenRoute;

  /// Asks the shell to show [index].
  static void goToTab(int index) => onTabSelected?.call(index);

  /// Opens [route] (a path such as `/transactions` or `/search?q=water`).
  ///
  /// Tab routes switch tabs and pop to the shell root; page routes are pushed.
  /// Unknown routes report a snackbar instead of throwing.
  static void open(BuildContext context, String route, {Object? args}) {
    final uri = AppRoutes.parse(route);
    final path = AppRoutes.path(uri);
    final tab = AppRoutes.tabFor(path);
    if (tab != null) {
      // A tab deep link should never leave a pushed page underneath it.
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.popUntil((route) => route.isFirst);
      onTabSelected?.call(tab);
      return;
    }

    final handled = onOpenRoute?.call(path, uri, args) ?? false;
    if (!handled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unknown screen')),
      );
    }
  }
}

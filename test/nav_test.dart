import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/models/mpesa_transaction.dart';
import 'package:mpesa_planner/core/profile.dart';
import 'package:mpesa_planner/core/theme.dart';
import 'package:mpesa_planner/data/database.dart';
import 'package:mpesa_planner/features/ai/ai_insights_screen.dart';
import 'package:mpesa_planner/features/budget/budget_screen.dart';
import 'package:mpesa_planner/features/home/home_screen.dart';
import 'package:mpesa_planner/features/more/more_screen.dart';
import 'package:mpesa_planner/features/reports/reports_screen.dart';
import 'package:mpesa_planner/features/transactions/transactions_screen.dart';
import 'package:mpesa_planner/features/shell/app_router.dart';
import 'package:mpesa_planner/features/shell/app_shell.dart';
import 'package:mpesa_planner/features/shell/quick_add.dart';
import 'package:mpesa_planner/features/shell/search_screen.dart';
import 'package:mpesa_planner/features/transactions/transaction_details_screen.dart';
import 'package:mpesa_planner/features/transactions/tx_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _harness(AppDb db) => MaterialApp(
      home: AppShell(
        db: db,
        themeController: ThemeController(),
        profile: ProfileController(),
      ),
    );

MpesaTransaction _tx(String code, String payee) => MpesaTransaction(
      code: code,
      type: TxType.paybill,
      amount: 250,
      counterparty: payee,
      timestamp: DateTime.now(),
      raw: '$code $payee',
    );

Future<void> _pump(
  WidgetTester tester,
  AppDb db, {
  Size size = const Size(560, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_harness(db));
  await tester.pumpAndSettle();
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

int _selectedIndex(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

void main() {
  late AppDb db;

  setUp(() {
    // The Insights screen reads the proxy endpoint from shared preferences.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    db = AppDb.forTesting(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  testWidgets('five tabs in order: Home, Transactions, Insights, Budgets, More',
      (tester) async {
    await _pump(tester, db);

    final destinations = find.byType(NavigationDestination);
    expect(destinations, findsNWidgets(5));
    final labels = destinations
        .evaluate()
        .map((e) => (e.widget as NavigationDestination).label)
        .toList();
    expect(labels, ['Home', 'Transactions', 'Insights', 'Budgets', 'More']);
    expect(find.byType(NavigationRail), findsNothing);
    expect(_selectedIndex(tester), 0);

    // Assets is not a tab any more; it lives behind More.
    await _tapTab(tester, 'More');
    expect(_selectedIndex(tester), 4);
    expect(find.text('Assets'), findsWidgets);
  });

  testWidgets('each tab renders its own page', (tester) async {
    await _pump(tester, db);

    expect(find.byType(HomeScreen), findsWidgets);

    await _tapTab(tester, 'Transactions');
    expect(_selectedIndex(tester), 1);
    expect(find.byType(TransactionsScreen), findsWidgets);
    expect(find.text('Search payee or category'), findsOneWidget);

    await _tapTab(tester, 'Insights');
    expect(_selectedIndex(tester), 2);
    expect(find.byType(AiInsightsScreen), findsWidgets);

    await _tapTab(tester, 'Budgets');
    expect(_selectedIndex(tester), 3);
    expect(find.byType(BudgetScreen), findsWidgets);

    await _tapTab(tester, 'More');
    expect(_selectedIndex(tester), 4);
    expect(find.byType(MoreScreen), findsWidgets);
  });

  testWidgets('transaction selection survives switching tabs', (tester) async {
    await db.addTransaction(
        _tx('TX1', 'Water and Power'), 'Utilities', DateTime.now());
    await _pump(tester, db);

    await _tapTab(tester, 'Transactions');
    await tester.tap(find.byTooltip('Select multiple'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TxTile).first);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, '1 selected'), findsOneWidget);

    await _tapTab(tester, 'Budgets');
    await _tapTab(tester, 'Transactions');
    expect(find.widgetWithText(AppBar, '1 selected'), findsOneWidget);
  });

  testWidgets('quick add saves a manual transaction', (tester) async {
    await _pump(tester, db);

    await tester.tap(find.byTooltip('Quick add'));
    await tester.pumpAndSettle();

    final form = find.byKey(quickAddFormKey);
    await tester.enterText(
      find.descendant(of: form, matching: find.byType(TextField).first),
      '250',
    );
    await tester.enterText(
      find.descendant(of: form, matching: find.byType(TextField).at(1)),
      'Water',
    );
    await tester.tap(
      find.descendant(
        of: form,
        matching: find.widgetWithText(FilledButton, 'Add transaction'),
      ),
    );
    await tester.pumpAndSettle();

    final rows = await db.all();
    expect(rows, hasLength(1));
    expect(rows.single.counterparty, 'Water');
    expect(rows.single.category, 'Other');
    expect(rows.single.source, 'manual');
  });

  testWidgets('search finds a transaction by payee', (tester) async {
    await db.addTransaction(
        _tx('TX2', 'Water and Power'), 'Utilities', DateTime.now());
    await _pump(tester, db);

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(searchFieldKey), 'water');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Water and Power'), findsWidgets);

    await tester.tap(
      find.descendant(
        of: find.byType(SearchScreen),
        matching: find.byType(TxTile).first,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TransactionDetailsScreen), findsWidgets);
  });

  testWidgets('deep links switch tabs, push pages and handle /tx/<code>',
      (tester) async {
    await db.addTransaction(
        _tx('TX3', 'M-Pesa'), 'Cash Withdrawal', DateTime.now());
    await _pump(tester, db);

    final context = tester.element(find.byType(AppShell));

    ShellNavigator.open(context, '/transactions');
    await tester.pumpAndSettle();
    expect(_selectedIndex(tester), 1);

    ShellNavigator.open(context, '/budgets');
    await tester.pumpAndSettle();
    expect(_selectedIndex(tester), 3);
    expect(find.byType(BudgetScreen), findsWidgets);

    ShellNavigator.open(context, '/reports');
    await tester.pumpAndSettle();
    expect(find.byType(ReportsScreen), findsWidgets);
    expect(find.byType(NavigationBar), findsNothing);

    // Back from a pushed page returns to the shell on the same tab.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(_selectedIndex(tester), 3);
    expect(find.byType(NavigationBar), findsOneWidget);

    ShellNavigator.open(context, '/search?q=pesa');
    await tester.pumpAndSettle();
    expect(find.byKey(searchFieldKey), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(searchFieldKey)).controller?.text,
      'pesa',
    );
    expect(find.text('M-Pesa'), findsWidgets);

    ShellNavigator.open(context, '/tx/TX3');
    await tester.pumpAndSettle();
    expect(find.byType(TransactionDetailsScreen), findsWidgets);

    // Quick-add deep link opens the sheet, and unknown routes degrade gracefully.
    ShellNavigator.open(context, '/quick-add');
    await tester.pumpAndSettle();
    expect(find.byKey(quickAddFormKey), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    ShellNavigator.open(context, '/does-not-exist');
    await tester.pumpAndSettle();
    expect(find.text('Unknown screen'), findsOneWidget);
  });

  testWidgets('tab deep link replaces pushed pages', (tester) async {
    await _pump(tester, db);
    final context = tester.element(find.byType(AppShell));

    ShellNavigator.open(context, '/reports');
    await tester.pumpAndSettle();
    expect(find.byType(ReportsScreen), findsWidgets);

    ShellNavigator.open(context, '/transactions');
    await tester.pumpAndSettle();
    expect(_selectedIndex(tester), 1);
    expect(find.byType(ReportsScreen), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('wide screens use a rail with the same five tabs',
      (tester) async {
    await _pump(tester, db, size: const Size(900, 1400));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    // The rail builds private destination widgets, so drive it by label and
    // check the selected index: this also proves the five-tab order.
    const tabs = <int, String>{
      0: 'Home',
      1: 'Transactions',
      2: 'Insights',
      3: 'Budgets',
      4: 'More',
    };
    for (final entry in tabs.entries) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(entry.value),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        entry.key,
      );
    }
  });

  testWidgets('Home keeps its Reports entry point', (tester) async {
    await _pump(tester, db);

    final reports = find.text('Reports: daily to annual, top payees and fees');
    await tester.scrollUntilVisible(reports, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(reports);
    await tester.pumpAndSettle();
    expect(find.byType(ReportsScreen), findsWidgets);
  });
}

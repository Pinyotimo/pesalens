import 'package:flutter/material.dart';
import 'theme.dart';

const kCategories = [
  'Income',
  'Groceries',
  'Utilities',
  'Transport',
  'Eating Out',
  'Rent & Housing',
  'Health',
  'Education',
  'Savings & Investments',
  'Betting',
  'Entertainment',
  'Shopping',
  'Airtime & Data',
  'Loans & Fuliza',
  'Cash Withdrawal',
  'Cash Deposit',
  'Personal Transfers',
  'Internal Transfers',
  'Other',
];

const _icons = <String, IconData>{
  'Income': Icons.south_west_rounded,
  'Groceries': Icons.shopping_basket_rounded,
  'Utilities': Icons.bolt_rounded,
  'Transport': Icons.directions_bus_rounded,
  'Eating Out': Icons.restaurant_rounded,
  'Rent & Housing': Icons.home_rounded,
  'Health': Icons.favorite_rounded,
  'Education': Icons.school_rounded,
  'Savings & Investments': Icons.savings_rounded,
  'Betting': Icons.casino_rounded,
  'Entertainment': Icons.movie_rounded,
  'Shopping': Icons.shopping_bag_rounded,
  'Airtime & Data': Icons.phone_android_rounded,
  'Loans & Fuliza': Icons.account_balance_rounded,
  'Cash Withdrawal': Icons.local_atm_rounded,
  'Cash Deposit': Icons.add_card_rounded,
  'Personal Transfers': Icons.swap_horiz_rounded,
  'Internal Transfers': Icons.compare_arrows_rounded,
  'Other': Icons.category_rounded,
  'Uncategorized': Icons.help_outline_rounded,
};

IconData categoryIcon(String c) => _icons[c] ?? Icons.label_rounded;

/// Stable colour per category so it looks the same on every screen.
Color categoryColor(String c) {
  const p = AppColors.chart;
  if (c == 'Uncategorized') return p.last;
  final i = kCategories.indexOf(c);
  if (i >= 0) return p[i % (p.length - 1)];
  final h = c.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff);
  return p[h % (p.length - 1)];
}

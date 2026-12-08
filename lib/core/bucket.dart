import 'package:flutter/material.dart';

/// How a transaction counts in reports and budgets.
///
/// Only [expense] rows count as spending and only [income] rows count as
/// income. [transfer] (moving your own money) and [drain] (Fuliza principal)
/// are tracked but left out of both totals.
class Bucket {
  static const expense = 'Expense';
  static const income = 'Income';
  static const transfer = 'Transfer';
  static const drain = 'Drain';

  static const all = [expense, income, transfer, drain];

  /// Name shown to the user. `Drain` is stored short, shown in full.
  static String label(String b) => b == drain ? 'Fuliza/Drain' : b;

  static IconData icon(String b) => switch (b) {
        income => Icons.south_west_rounded,
        transfer => Icons.swap_horiz_rounded,
        drain => Icons.account_balance_rounded,
        _ => Icons.north_east_rounded,
      };

  static String description(String b) => switch (b) {
        income => 'Money you earned. Counts toward income.',
        transfer => 'Moving your own money. Left out of income and spending.',
        drain => 'Fuliza or loan principal. Left out of income and spending.',
        _ => 'Money you spent. Counts toward reports and budgets.',
      };
}

/// The bucket a transaction starts in, from its parsed type.
///
/// Mirrors the SQL in the v5 migration. Cash deposits are internal moves
/// (cash becomes wallet balance), so they start as transfers, which is how
/// reports already treated them.
String defaultBucketForType(String type) => switch (type) {
      'received' => Bucket.income,
      'fuliza' => Bucket.drain,
      'transfer' || 'deposit' => Bucket.transfer,
      _ => Bucket.expense,
    };

/// Whether money came in. Direction depends on the type, not the bucket, so a
/// transfer in still shows `+`.
bool isInflowType(String type) => type == 'received' || type == 'deposit';

/// Compares payees ignoring case, spacing and trailing punctuation, so
/// "NAIVAS Supermarket Komarock." matches "Naivas Supermarket Komarock".
String normalizePayee(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'[\s.,;:]+$'), '')
    .trim();

/// Plain values and enums shared by the notification scheduler, the settings
/// screen and their tests. No Flutter UI or platform imports live here so the
/// scheduling rules can be tested with a fake clock.
library;

enum NotificationPermissionStatus {
  granted,
  denied,
  blocked,
  unsupported,
  unknown,
}

extension NotificationPermissionStatusX on NotificationPermissionStatus {
  bool get isGranted => this == NotificationPermissionStatus.granted;

  /// True when the user can still be asked from the app (Android: first
  /// denial; iOS: first denial). A "blocked" permission needs system settings.
  bool get canAskAgain => this == NotificationPermissionStatus.denied;

  bool get needsSettings =>
      this == NotificationPermissionStatus.denied ||
      this == NotificationPermissionStatus.blocked;
}

/// What a scheduled notification should repeat as.
enum NotificationRepeat {
  /// Show once at [NotificationRequest.scheduledAt].
  none,

  /// Show every day at the scheduled time (iOS/Android recurring).
  daily,

  /// Show every week on the scheduled weekday/time.
  weekly,
}

class NotificationRequest {
  const NotificationRequest({
    required this.id,
    required this.title,
    required this.body,
    this.scheduledAt,
    this.repeat = NotificationRepeat.none,
    this.payload,
  });

  final int id;
  final String title;
  final String body;

  /// Local time the notification should appear. Required for a scheduled
  /// request; null means "show now".
  final DateTime? scheduledAt;

  final NotificationRepeat repeat;
  final String? payload;

  bool get isScheduled =>
      scheduledAt != null || repeat != NotificationRepeat.none;
}

class NotificationResult {
  const NotificationResult.ok()
      : ok = true,
        error = null;

  const NotificationResult.failure(this.error) : ok = false;

  final bool ok;
  final String? error;
}

class NotificationStatus {
  const NotificationStatus({
    required this.permission,
    this.message,
    this.nextWeekly,
    this.nextNse,
  });

  final NotificationPermissionStatus permission;
  final String? message;

  /// Next recurring reminder, when the matching preference is on.
  final DateTime? nextWeekly;
  final DateTime? nextNse;

  bool get supported => permission != NotificationPermissionStatus.unsupported;

  bool get hasIssue =>
      !permission.isGranted &&
      permission != NotificationPermissionStatus.unknown;
}

/// One budget category with the month-to-date spending that counts against it.
class BudgetUsage {
  const BudgetUsage({
    required this.category,
    required this.limit,
    required this.spent,
  });

  final String category;
  final double limit;
  final double spent;

  double get remaining => limit - spent;

  double get fraction => limit <= 0 ? 0 : spent / limit;

  bool get exceeded => spent >= limit;

  bool get atWarning => spent >= limit * 0.8 && spent < limit;
}

class BudgetAlert {
  const BudgetAlert({required this.usage, required this.thresholdPercent});

  final BudgetUsage usage;
  final int thresholdPercent;

  /// Stable per category, threshold and calendar month. The ledger uses this
  /// so one category can not buzz every time the app opens.
  String dedupeKey(DateTime now) =>
      'budget:$thresholdPercent:${usage.category}:${_monthKey(now)}';

  String get title => thresholdPercent == 100
      ? 'Over budget: ${usage.category}'
      : '${usage.category} at $thresholdPercent%';

  String get body {
    final spent = _money(usage.spent);
    final limit = _money(usage.limit);
    if (thresholdPercent == 100) {
      final over = _money(-usage.remaining);
      return '$spent spent of $limit — over by $over.';
    }
    final left = _money(usage.remaining);
    return '$spent spent of $limit ($left left).';
  }
}

/// One NSE quote worth alerting about.
class NseWatchItem {
  const NseWatchItem({
    required this.symbol,
    required this.name,
    required this.price,
    required this.changePercent,
    required this.dividendYield,
    required this.updatedAt,
  });

  final String symbol;
  final String name;
  final double price;
  final double changePercent;
  final double dividendYield;
  final DateTime updatedAt;
}

class NseAlert {
  const NseAlert(
      {required this.symbol, required this.title, required this.body});

  final String symbol;
  final String title;
  final String body;

  /// One alert per stock per calendar day, so a moving price does not spam.
  String dedupeKey(DateTime now) => 'nse:$symbol:${_dayKey(now)}';
}

/// A transaction bucket as read from the database, kept separate from the
/// Drift row type so the summary logic stays pure.
class SpendingEntry {
  const SpendingEntry({
    required this.amount,
    required this.bucket,
    required this.category,
  });

  final double amount;
  final String bucket;
  final String category;
}

class SpendingSummary {
  const SpendingSummary({
    required this.income,
    required this.expenses,
    required this.count,
    required this.topCategory,
  });

  final double income;
  final double expenses;

  /// Income and expense transactions (transfers and drains excluded).
  final int count;
  final String? topCategory;

  double get net => income - expenses;
}

class NotificationCheckResult {
  const NotificationCheckResult({
    required this.ran,
    required this.permission,
    this.sent = const [],
    this.error,
  });

  final bool ran;
  final NotificationPermissionStatus permission;

  /// Titles of the notifications that were just posted.
  final List<String> sent;

  final String? error;

  String get summary {
    if (!ran) return error ?? 'Notifications are not enabled.';
    if (sent.isEmpty && error == null) return 'No new alerts.';
    if (sent.isEmpty) return error ?? 'No new alerts.';
    final label = sent.length == 1 ? '1 alert' : '${sent.length} alerts';
    return error == null ? '$label sent.' : '$label sent; $error';
  }
}

String _money(double value) {
  final rounded = value.round();
  final digits = rounded.abs().toString().padLeft(3, '0');
  final groups = <String>[];
  var rest = digits;
  while (rest.length > 3) {
    groups.insert(0, rest.substring(rest.length - 3));
    rest = rest.substring(0, rest.length - 3);
  }
  groups.insert(0, rest);
  final signed = value < 0 ? '-' : '';
  return 'KSh $signed${groups.join(',')}';
}

String _monthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

String _dayKey(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

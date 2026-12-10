import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database.dart';
import 'notification_gateway.dart';
import 'notification_models.dart';
import 'notification_preferences.dart';
import 'notification_planner.dart';

class NotificationDashboard {
  const NotificationDashboard({required this.status, required this.check});

  final NotificationStatus status;
  final NotificationCheckResult check;
}

/// Owns the notification policy: when to check budgets/NSE, how to de-duplicate
/// alerts, and which recurring reminders are installed.
///
/// It does not know about the UI. The screen calls [dashboard] on open/resume
/// and [checkNow] when the user asks for a check or a test.
class NotificationService {
  NotificationService({
    required AppDb db,
    required NotificationGateway gateway,
    required SharedPreferences prefs,
    DateTime Function()? clock,
  })  : _db = db,
        _gateway = gateway,
        _prefs = prefs,
        _clock = clock ?? DateTime.now;

  final AppDb _db;
  final NotificationGateway _gateway;
  final SharedPreferences _prefs;
  final DateTime Function() _clock;

  /// Guards against overlapping open/resume checks posting duplicate alerts.
  bool _checking = false;

  /// Fixed ids for the recurring reminders so re-scheduling replaces them.
  static const int _weeklyScheduleId = 1001;
  static const int _nseScheduleId = 1002;
  static const int _testNotificationId = 9001;

  DateTime get now => _clock();

  Future<NotificationPreferences> get preferences =>
      NotificationPreferences.load(_prefs);

  /// Re-schedules the recurring reminders for [prefs] and returns their next
  /// times (or null when that alert is off). Safe to call whenever toggles
  /// change or the app starts.
  Future<NotificationStatus> refreshSchedule(
    NotificationPreferences prefs, {
    NotificationPermissionStatus? permission,
  }) async {
    final resolvedPermission = permission ?? await _gateway.currentPermission();
    await _gateway.cancel(_weeklyScheduleId);
    await _gateway.cancel(_nseScheduleId);

    final canSchedule = resolvedPermission.isGranted;
    String? error;

    if (!canSchedule && prefs.anyAlerts) {
      error = 'Alerts are on, but notifications are '
          '${_permissionWord(resolvedPermission)}. Allow notifications in '
          'system settings to receive reminders. Your choices are saved.';
    }

    DateTime? nextWeekly;
    if (prefs.weeklySummary && canSchedule) {
      final at = _nextReminder(now, hour: 9, weekday: DateTime.monday);
      final result = await _gateway.schedule(NotificationRequest(
        id: _weeklyScheduleId,
        title: NotificationPlanner.weeklyTitle(),
        body: 'Open Pesa Planner for your week-to-date spending summary.',
        scheduledAt: at,
        repeat: NotificationRepeat.weekly,
      ));
      if (result.ok) {
        nextWeekly = at;
      } else {
        error = result.error;
      }
    }

    DateTime? nextNse;
    if (prefs.nseAlerts && canSchedule) {
      final at = _nextReminder(now, hour: 9, weekday: null);
      final result = await _gateway.schedule(NotificationRequest(
        id: _nseScheduleId,
        title: 'NSE market update',
        body: 'Open Pesa Planner for today\'s NSE prices and dividends.',
        scheduledAt: at,
        repeat: NotificationRepeat.daily,
      ));
      if (result.ok) {
        nextNse = at;
      } else {
        error = result.error ?? error;
      }
    }

    return NotificationStatus(
      permission: resolvedPermission,
      message: error,
      nextWeekly: prefs.weeklySummary ? nextWeekly : null,
      nextNse: prefs.nseAlerts ? nextNse : null,
    );
  }

  /// Reads the current preferences, (re)installs reminders and checks
  /// budgets/NSE/weekly summary. Used when the app or the screen opens.
  Future<NotificationDashboard> dashboard() async {
    final prefs = await preferences;
    final status = await refreshSchedule(prefs);
    final check = await checkNow(prefs: prefs);
    return NotificationDashboard(status: status, check: check);
  }

  /// Checks budget thresholds, the weekly summary (once per ISO week) and NSE
  /// moves/dividends. Budget alerts are event-driven: they need the current
  /// balances, which only exist while the app (or a fresh import) can read
  /// them, so this runs on open/resume/after an import rather than being
  /// scheduled with static text.
  ///
  /// Returns early if a check is already running so overlapping open/resume
  /// events cannot post the same alert twice.
  Future<NotificationCheckResult> checkNow({
    NotificationPreferences? prefs,
  }) async {
    if (_checking) {
      final permission = await _gateway.currentPermission();
      return NotificationCheckResult(
        ran: false,
        permission: permission,
        error: 'A check is already running.',
      );
    }
    _checking = true;
    try {
      return await _checkNow(prefs);
    } finally {
      _checking = false;
    }
  }

  Future<NotificationCheckResult> _checkNow(
      NotificationPreferences? prefs) async {
    final resolved = prefs ?? await preferences;
    final permission = await _gateway.currentPermission();
    if (!permission.isGranted) {
      return NotificationCheckResult(
        ran: false,
        permission: permission,
        error: permission == NotificationPermissionStatus.unsupported
            ? 'Local notifications are not supported on this device.'
            : 'Notification permission is not granted, so alerts cannot be shown.',
      );
    }

    final ledger = AlertLedger.load(_prefs);
    final sent = <String>[];
    String? error;

    try {
      if (resolved.budget80 || resolved.budget100) {
        for (final alert in await _budgetAlerts(resolved)) {
          final key = alert.dedupeKey(now);
          if (!AlertLedger.shouldSend(ledger, key, now)) continue;
          final result = await _gateway.showNow(NotificationRequest(
            id: _stableId(key),
            title: alert.title,
            body: alert.body,
          ));
          if (result.ok) {
            await AlertLedger.mark(_prefs, key, now);
            sent.add(alert.title);
          } else {
            error = result.error;
          }
        }
      }

      if (resolved.weeklySummary) {
        final key = 'weekly:${_isoWeek(now)}';
        if (AlertLedger.shouldSend(ledger, key, now)) {
          final summary = await _weekSummary();
          final result = await _gateway.showNow(NotificationRequest(
            id: _stableId(key),
            title: NotificationPlanner.weeklyTitle(),
            body: NotificationPlanner.weeklyBody(summary),
          ));
          if (result.ok) {
            await AlertLedger.mark(_prefs, key, now);
            sent.add('Weekly summary');
          } else {
            error = result.error;
          }
        }
      }

      if (resolved.nseAlerts) {
        for (final alert in await _nseAlerts()) {
          final key = alert.dedupeKey(now);
          if (!AlertLedger.shouldSend(ledger, key, now)) continue;
          final result = await _gateway.showNow(NotificationRequest(
            id: _stableId(key),
            title: alert.title,
            body: alert.body,
          ));
          if (result.ok) {
            await AlertLedger.mark(_prefs, key, now);
            sent.add(alert.title);
          } else {
            error = result.error;
          }
        }
      }
    } catch (e) {
      error = 'Could not check alerts: $e';
    }

    return NotificationCheckResult(
      ran: true,
      permission: permission,
      sent: sent,
      error: error,
    );
  }

  /// Posts a test notification. Returns the platform result so the screen can
  /// show a real error (e.g. denied permission) instead of a fake success.
  Future<NotificationResult> sendTest() {
    return _gateway.showNow(NotificationRequest(
      id: _testNotificationId,
      title: 'Test notification',
      body: 'If you can see this, Pesa Planner alerts are working.',
    ));
  }

  Future<List<BudgetUsage>> _budgetUsages() async {
    final limits = await _db.budgetMap();
    final now = this.now;
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 1);
    final rows = await _db.between(start, end);
    final spent = <String, double>{};
    for (final row in rows) {
      if (row.bucket != 'Expense') continue;
      spent[row.category] = (spent[row.category] ?? 0) + row.amount;
    }
    return [
      for (final entry in limits.entries)
        BudgetUsage(
          category: entry.key,
          limit: entry.value,
          spent: spent[entry.key] ?? 0,
        ),
    ];
  }

  Future<List<BudgetAlert>> _budgetAlerts(
    NotificationPreferences prefs,
  ) async {
    final usages = await _budgetUsages();
    return NotificationPlanner.budgetAlerts(
      usages,
      budget80: prefs.budget80,
      budget100: prefs.budget100,
      now: now,
    );
  }

  Future<SpendingSummary> _weekSummary() async {
    final now = this.now;
    final monday = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - DateTime.monday),
    );
    final rows = await _db.between(monday, now);
    return NotificationPlanner.summarize([
      for (final row in rows)
        SpendingEntry(
            amount: row.amount, bucket: row.bucket, category: row.category),
    ]);
  }

  Future<List<NseAlert>> _nseAlerts() async {
    final rows = await _db.tickers();
    return NotificationPlanner.nseAlerts(
      [
        for (final ticker in rows)
          NseWatchItem(
            symbol: ticker.symbol,
            name: ticker.name ?? ticker.symbol,
            price: ticker.price,
            changePercent: ticker.changePercent ?? 0,
            dividendYield: ticker.dividendYield ?? 0,
            updatedAt: ticker.updatedAt,
          ),
      ],
      now: now,
    );
  }

  /// Next reminder at [hour]:00. On a weekday, the next such weekday strictly
  /// after now; daily, the next today/tomorrow at that hour.
  DateTime _nextReminder(DateTime from, {required int hour, int? weekday}) {
    final candidate = DateTime(from.year, from.month, from.day, hour, 0);
    var next = weekday == null
        ? (candidate.isAfter(from)
            ? candidate
            : candidate.add(const Duration(days: 1)))
        : candidate.add(Duration(days: (weekday - candidate.weekday + 7) % 7));
    if (!next.isAfter(from)) {
      next = weekday == null
          ? next.add(const Duration(days: 1))
          : next.add(Duration(days: 7));
    }
    return next;
  }

  String _isoWeek(DateTime date) {
    // Key on the Monday of the current week: stable, human-readable and no
    // ISO week-year edge cases to get wrong.
    final monday = DateTime(
        date.year, date.month, date.day - (date.weekday - DateTime.monday));
    return '${monday.year.toString().padLeft(4, '0')}-'
        '${monday.month.toString().padLeft(2, '0')}-'
        '${monday.day.toString().padLeft(2, '0')}';
  }

  /// Human-readable permission state for a status message.
  String _permissionWord(NotificationPermissionStatus status) =>
      switch (status) {
        NotificationPermissionStatus.denied => 'not allowed',
        NotificationPermissionStatus.blocked => 'blocked',
        NotificationPermissionStatus.unsupported =>
          'not supported on this device',
        _ => 'not available',
      };

  static int _stableId(String key) {
    // djb2 into a positive 31-bit id; notification ids are not secret and
    // collisions are harmless (worst case one alert replaces another).
    var hash = 5381;
    for (final code in key.codeUnits) {
      hash = ((hash << 5) + hash + code) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Notification preferences and automatic-backup settings, stored in
/// SharedPreferences.
///
/// The four alert keys are the original ones from the settings screen and keep
/// their original defaults: budget 80% and 100% on, weekly summary on, NSE
/// off. Adding automatic-backup keys does not change those.
class NotificationPreferences {
  const NotificationPreferences({
    this.budget80 = true,
    this.budget100 = true,
    this.weeklySummary = true,
    this.nseAlerts = false,
  });

  static const String kBudget80 = 'alerts_budget_80';
  static const String kBudget100 = 'alerts_budget_100';
  static const String kWeekly = 'alerts_weekly_summary';
  static const String kNse = 'alerts_nse_prices';

  static const String kAutoBackupEnabled = 'backup_auto_enabled';
  static const String kRetentionCount = 'backup_retention_count';
  static const String kLastBackupAt = 'backup_last_run_at';
  static const String kLastBackupStatus = 'backup_last_status';

  /// Kept small and explicit: five automatic backups, old ones pruned.
  static const int kDefaultRetention = 5;
  static const int kMinRetention = 3;
  static const int kMaxRetention = 20;

  final bool budget80;
  final bool budget100;
  final bool weeklySummary;
  final bool nseAlerts;

  bool get anyAlerts => budget80 || budget100 || weeklySummary || nseAlerts;

  static Future<NotificationPreferences> load(SharedPreferences prefs) async =>
      NotificationPreferences(
        budget80: prefs.getBool(kBudget80) ?? true,
        budget100: prefs.getBool(kBudget100) ?? true,
        weeklySummary: prefs.getBool(kWeekly) ?? true,
        nseAlerts: prefs.getBool(kNse) ?? false,
      );

  Future<void> save(SharedPreferences prefs) async {
    await prefs.setBool(kBudget80, budget80);
    await prefs.setBool(kBudget100, budget100);
    await prefs.setBool(kWeekly, weeklySummary);
    await prefs.setBool(kNse, nseAlerts);
  }

  NotificationPreferences copyWith({
    bool? budget80,
    bool? budget100,
    bool? weeklySummary,
    bool? nseAlerts,
  }) {
    return NotificationPreferences(
      budget80: budget80 ?? this.budget80,
      budget100: budget100 ?? this.budget100,
      weeklySummary: weeklySummary ?? this.weeklySummary,
      nseAlerts: nseAlerts ?? this.nseAlerts,
    );
  }
}

/// Automatic backup settings. [retention] is the number of complete backup
/// pairs (database + CSV) to keep; it is clamped to the supported range so a
/// stale or hand-edited preference can never delete everything.
class BackupSettings {
  const BackupSettings({
    this.enabled = false,
    this.retention = NotificationPreferences.kDefaultRetention,
    this.lastRunAt,
  });

  final bool enabled;
  final int retention;

  /// UTC instant of the last completed run, or null when none has succeeded.
  final DateTime? lastRunAt;

  static int clampRetention(int value) => value.clamp(
        NotificationPreferences.kMinRetention,
        NotificationPreferences.kMaxRetention,
      );

  static Future<BackupSettings> load(SharedPreferences prefs) async {
    final raw = prefs.getString(NotificationPreferences.kLastBackupAt);
    final lastRunAt = raw == null ? null : DateTime.tryParse(raw);
    return BackupSettings(
      enabled:
          prefs.getBool(NotificationPreferences.kAutoBackupEnabled) ?? false,
      retention: clampRetention(
          prefs.getInt(NotificationPreferences.kRetentionCount) ??
              NotificationPreferences.kDefaultRetention),
      lastRunAt: lastRunAt,
    );
  }

  Future<void> save(SharedPreferences prefs) async {
    await prefs.setBool(NotificationPreferences.kAutoBackupEnabled, enabled);
    await prefs.setInt(NotificationPreferences.kRetentionCount, retention);
    if (lastRunAt == null) {
      await prefs.remove(NotificationPreferences.kLastBackupAt);
    } else {
      await prefs.setString(NotificationPreferences.kLastBackupAt,
          lastRunAt!.toUtc().toIso8601String());
    }
  }

  BackupSettings copyWith({
    bool? enabled,
    int? retention,
    DateTime? lastRunAt,
  }) {
    return BackupSettings(
      enabled: enabled ?? this.enabled,
      retention: retention == null ? this.retention : clampRetention(retention),
      lastRunAt: lastRunAt ?? this.lastRunAt,
    );
  }
}

/// Last-sent ledger for alert de-duplication, stored as one JSON string so
/// adding alert types never needs new preference keys.
///
/// Entries are pruned so the key cannot grow without bound: older than
/// [retention] or beyond the newest [maxEntries] are dropped. Budget alerts
/// live one month and NSE alerts one day, so keeping ~120 days is generous.
class AlertLedger {
  static const String storageKey = 'notification_alert_ledger';

  static const Duration retention = Duration(days: 120);
  static const int maxEntries = 300;

  static Map<String, DateTime> load(SharedPreferences prefs) {
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return <String, DateTime>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, DateTime>{};
      final ledger = <String, DateTime>{};
      for (final entry in decoded.entries) {
        if (entry.key is! String) continue;
        // One corrupt value must not wipe every de-duplication guarantee.
        final parsed = DateTime.tryParse('${entry.value}');
        if (parsed == null) continue;
        ledger[entry.key as String] = parsed;
      }
      return ledger;
    } catch (_) {
      // A corrupt ledger must not stop alerts; start empty and rewrite it.
      return <String, DateTime>{};
    }
  }

  static Future<void> mark(
      SharedPreferences prefs, String key, DateTime at) async {
    final ledger = load(prefs)..[key] = at.toUtc();
    final cutoff = at.toUtc().subtract(retention);
    ledger.removeWhere((name, when) => name != key && when.isBefore(cutoff));

    if (ledger.length > maxEntries) {
      final trimmed = ledger.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final keep = <String, DateTime>{
        for (final entry in trimmed.take(maxEntries)) entry.key: entry.value,
      };
      // Never evict the entry that just made this alert possible.
      keep[key] = at.toUtc();
      ledger
        ..clear()
        ..addAll(keep);
    }
    // JSON has no DateTime type: persist ISO-8601 strings and parse them on
    // load. Encoding the map directly throws and loses the de-dup ledger.
    final encoded = <String, String>{
      for (final entry in ledger.entries)
        entry.key: entry.value.toUtc().toIso8601String(),
    };
    await prefs.setString(storageKey, jsonEncode(encoded));
  }

  static bool shouldSend(
    Map<String, DateTime> ledger,
    String key,
    DateTime now,
  ) {
    // The key already encodes the period (month, week or day), so any
    // recorded entry means this alert was sent for that period.
    return !ledger.containsKey(key);
  }
}

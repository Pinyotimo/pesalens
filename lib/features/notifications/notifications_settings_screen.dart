import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/backup/periodic_backup_service.dart';
import '../../core/notifications/flutter_local_notifications_gateway.dart';
import '../../core/notifications/notification_gateway.dart';
import '../../core/notifications/notification_models.dart';
import '../../core/notifications/notification_preferences.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';

/// Notification preferences and optional automatic backups.
///
/// The four alert switches keep the original SharedPreferences keys and
/// defaults; the same screen now installs/removes OS reminders and checks
/// budgets when the app/screen opens. Automatic backups live in a separate
/// folder and are pruned to an explicit count; manual export/restore in
/// Settings is untouched.
class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({
    super.key,
    this.db,
    this.gateway,
    this.prefs,
    this.clock,
    this.backupSink,
    this.autoBackupDirectory,
  });

  /// Pass the app's database when available (the More screen does). A private
  /// instance is opened as a fallback for standalone use/tests.
  final AppDb? db;
  final NotificationGateway? gateway;
  final SharedPreferences? prefs;
  final DateTime Function()? clock;
  final BackupSink? backupSink;
  final Directory? autoBackupDirectory;

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> with WidgetsBindingObserver {
  late NotificationGateway _gateway;
  late NotificationService _notifications;
  late PeriodicBackupService _backups;
  late final BackupSink _sink;
  late SharedPreferences _sharedPrefs;

  NotificationPreferences _notificationPrefs = const NotificationPreferences();
  BackupSettings _backupSettings = const BackupSettings();

  NotificationPermissionStatus _permission =
      NotificationPermissionStatus.unknown;
  DateTime? _nextWeekly;
  DateTime? _nextNse;

  String? _statusMessage;
  bool _statusIsError = false;
  List<String> _lastSent = const <String>[];
  DateTime? _lastCheck;

  String? _backupMessage;
  bool _backupIsError = false;
  int _retainedCount = 0;

  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _loaded) {
      unawaited(_refresh().then((_) => _maybeRunDueBackup()));
    }
  }

  Future<void> _init() async {
    final prefs = widget.prefs ?? await SharedPreferences.getInstance();
    final gateway = widget.gateway ?? FlutterLocalNotificationsGateway();
    final db = widget.db ?? AppDb();
    // Only touch the app documents folder when no sink was injected, so
    // standalone/tests use the injected in-memory or temp sink.
    final BackupSink sink;
    if (widget.backupSink != null) {
      sink = widget.backupSink!;
    } else {
      final directory =
          widget.autoBackupDirectory ?? await defaultAutoBackupDirectory();
      sink = FolderBackupSink(db: db, directory: directory);
    }
    final notifications = NotificationService(
      db: db,
      gateway: gateway,
      prefs: prefs,
      clock: widget.clock,
    );
    final backups = PeriodicBackupService(
      sink: sink,
      clock: widget.clock,
      retentionCount: NotificationPreferences.kDefaultRetention,
    );
    final backupSettings = await BackupSettings.load(prefs);
    final notificationPrefs = await NotificationPreferences.load(prefs);
    backups.retentionCount = backupSettings.retention;

    if (!mounted) return;
    setState(() {
      _sharedPrefs = prefs;
      _gateway = gateway;
      _notifications = notifications;
      _backups = backups;
      _sink = sink;
      _backupSettings = backupSettings;
      _notificationPrefs = notificationPrefs;
      _loaded = true;
    });
    await _refresh();
    if (_backupSettings.enabled) await _maybeRunDueBackup();
  }

  Future<void> _refresh({bool check = true}) async {
    if (!mounted) return;
    final status = await _notifications.refreshSchedule(_notificationPrefs);
    if (!mounted) return;
    final checkResult = check ? await _notifications.checkNow() : null;
    if (!mounted) return;
    setState(() {
      _permission = status.permission;
      _nextWeekly = status.nextWeekly;
      _nextNse = status.nextNse;
      _statusMessage = status.message;
      _statusIsError = status.message != null;
      if (checkResult != null) {
        _lastSent = checkResult.sent;
        _lastCheck = _notifications.now;
        // A check that never ran is a permission problem the banner above
        // already explains; repeating it here would show the same warning twice.
        if (checkResult.error != null && checkResult.ran) {
          _statusMessage = checkResult.error;
          _statusIsError = true;
        } else if (checkResult.sent.isNotEmpty) {
          _statusMessage = checkResult.summary;
          _statusIsError = false;
        }
      }
    });
    await _refreshBackupCount();
  }

  Future<void> _refreshBackupCount() async {
    try {
      final backups = await _sink.list();
      if (!mounted) return;
      setState(() => _retainedCount = backups.length);
    } catch (_) {
      // Listing failures are surfaced by the backup action itself.
    }
  }

  Future<void> _updateAlert(
    bool value,
    NotificationPreferences Function(NotificationPreferences) transform,
  ) async {
    final updated = transform(_notificationPrefs);
    setState(() => _notificationPrefs = updated);

    try {
      await updated.save(_sharedPrefs);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Could not save your choice: $e';
        _statusIsError = true;
      });
      return;
    }

    if (value && !_permission.isGranted) {
      final permission = await _gateway.requestPermission();
      if (!mounted) return;
      setState(() => _permission = permission);
    }

    if (value && !_permission.isGranted) {
      final status = await _notifications.refreshSchedule(
        updated,
        permission: _permission,
      );
      if (!mounted) return;
      setState(() {
        _nextWeekly = status.nextWeekly;
        _nextNse = status.nextNse;
        _statusMessage = _permission == NotificationPermissionStatus.unsupported
            ? 'This platform cannot show notifications, so this choice is '
                'saved but nothing will be scheduled.'
            : 'Notifications are not allowed. Allow them in system settings '
                'to receive alerts; your choice is saved either way.';
        _statusIsError = false;
      });
      return;
    }

    final status = await _notifications.refreshSchedule(
      updated,
      permission: _permission,
    );
    if (!mounted) return;

    String? message = status.message;
    var isError = status.message != null;

    if (message == null &&
        _permission.isGranted &&
        value &&
        updated.anyAlerts) {
      // Turning an alert on should immediately answer: is anything actually
      // due right now, rather than waiting for the next app open?
      final result = await _notifications.checkNow();
      if (!mounted) return;
      setState(() {
        _lastSent = result.sent;
        _lastCheck = _notifications.now;
      });
      if (result.sent.isNotEmpty) {
        message = result.summary;
        isError = false;
      } else if (result.error != null) {
        message = result.error;
        isError = true;
      } else {
        message = 'Alerts saved. No new alerts right now.';
        isError = false;
      }
    } else if (message == null && !updated.anyAlerts) {
      message = 'Alerts are off. Your choices are saved.';
      isError = false;
    } else if (message == null) {
      message = 'Alerts saved.';
      isError = false;
    }

    if (!mounted) return;
    setState(() {
      _nextWeekly = status.nextWeekly;
      _nextNse = status.nextNse;
      _statusMessage = message ?? _statusMessage;
      _statusIsError = isError;
    });
  }

  Future<void> _checkNow() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await _notifications.checkNow();
      if (!mounted) return;
      setState(() {
        _lastSent = result.sent;
        _lastCheck = _notifications.now;
        _statusMessage = result.summary;
        _statusIsError = result.error != null && result.sent.isEmpty;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendTest() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await _notifications.sendTest();
      if (!mounted) return;
      setState(() {
        _statusMessage = result.ok
            ? 'Test notification sent. If nothing appears, check system '
                'notifications and Do Not Disturb.'
            : 'Could not send the test: ${result.error}';
        _statusIsError = !result.ok;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openNotificationSettings() async {
    final opened = await _gateway.openNotificationSettings();
    if (!mounted) return;
    setState(() {
      _statusMessage = opened
          ? 'System settings opened. Allow notifications for Pesa Planner, '
              'then come back and use "Check now".'
          : 'Could not open system settings. Allow notifications for Pesa '
              'Planner in your phone\'s settings, then use "Check now".';
      _statusIsError = false;
    });
  }

  Future<void> _setAutoBackup(bool value) async {
    final updated = _backupSettings.copyWith(enabled: value);
    setState(() => _backupSettings = updated);
    await updated.save(_sharedPrefs);
    if (!value) {
      setState(() {
        _backupMessage =
            'Automatic backups are off. Manual exports still work.';
        _backupIsError = false;
      });
      return;
    }
    await _runBackup(force: true);
  }

  Future<void> _changeRetention(int value) async {
    final updated = _backupSettings.copyWith(retention: value);
    setState(() {
      _backupSettings = updated;
      _backups.retentionCount = updated.retention;
    });
    await updated.save(_sharedPrefs);
  }

  Future<void> _maybeRunDueBackup() async {
    if (!_backupSettings.enabled || _busy) return;
    if (!BackupSchedule.due(_backups.now,
        lastRunAt: _backupSettings.lastRunAt, interval: _backups.interval)) {
      return;
    }
    await _runBackup(force: false, announce: false);
  }

  Future<void> _runBackup({bool force = true, bool announce = true}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _backupMessage = null;
    });
    final result = await _backups.runIfDue(
      force: force,
      lastRunAt: _backupSettings.lastRunAt,
    );
    if (!mounted) return;
    final updated = _backupSettings.copyWith(
      lastRunAt: result.backup?.createdAt ?? _backupSettings.lastRunAt,
    );
    setState(() {
      _backupSettings = updated;
      _busy = false;
      if (result.status == BackupRunStatus.failed) {
        _backupMessage = 'Automatic backup failed: ${result.error}';
        _backupIsError = true;
      } else if (!announce) {
        // A background open/resume backup should not nag; the header line
        // shows the last run and the retained count.
        _backupMessage = null;
        _backupIsError = false;
      } else {
        _backupMessage = result.message;
        _backupIsError = false;
      }
    });
    await updated.save(_sharedPrefs);
    await _refreshBackupCount();
  }

  String _relative(DateTime when) {
    final diff = DateTime.now().difference(when);
    if (diff.isNegative || diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('d MMM y').format(when);
  }

  String _formatTime(DateTime when) {
    final date = DateFormat('EEE d MMM').format(when).replaceAll(' ', ' ');
    final time = DateFormat('h:mm a').format(when).replaceAll(' ', ' ');
    return '$date · $time';
  }

  String get _permissionTitle {
    return switch (_permission) {
      NotificationPermissionStatus.granted => 'Notifications allowed',
      NotificationPermissionStatus.denied => 'Notifications not allowed',
      NotificationPermissionStatus.blocked => 'Notifications blocked',
      NotificationPermissionStatus.unsupported => 'Notifications unavailable',
      NotificationPermissionStatus.unknown => 'Checking permission…',
    };
  }

  String get _permissionMessage {
    return switch (_permission) {
      NotificationPermissionStatus.granted =>
        'Alerts appear on this device. Budget checks run when this screen '
            'opens or the app returns to the foreground.',
      NotificationPermissionStatus.denied ||
      NotificationPermissionStatus.blocked =>
        'Notification permission is not granted. Allow notifications for '
            'Pesa Planner in system settings to receive budget alerts, the '
            'weekly summary and NSE updates. Your saved choices are kept either way.',
      NotificationPermissionStatus.unsupported =>
        'Local notifications are not supported. This platform cannot show '
            'local notifications, so the toggles save but nothing is '
            'scheduled.',
      NotificationPermissionStatus.unknown =>
        'Waiting for the operating system to report its notification permission.',
    };
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final cs = Theme.of(context).colorScheme;
    final needsSettings = _permission.needsSettings;

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            FadeSlideIn(
              index: 0,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.notifications_active_rounded,
                          color: cs.primary,
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Alerts & reminders',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 17)),
                              const SizedBox(height: 2),
                              Text(
                                'Budget checks when this screen opens or the app returns to the '
                                'foreground, a weekly summary, and NSE '
                                'moves/dividends. Choices are saved on this '
                                'device.',
                                style: TextStyle(
                                    fontSize: 12.5, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 1,
              child: SoftCard(
                color: _permission.isGranted
                    ? cs.secondaryContainer
                    : _permission == NotificationPermissionStatus.unsupported
                        ? cs.surfaceContainerHighest
                        : cs.errorContainer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _permission.isGranted
                              ? Icons.check_circle_rounded
                              : _permission ==
                                      NotificationPermissionStatus.unsupported
                                  ? Icons.info_outline_rounded
                                  : Icons.notifications_off_rounded,
                          color: _permission.isGranted
                              ? cs.onSecondaryContainer
                              : _permission ==
                                      NotificationPermissionStatus.unsupported
                                  ? cs.onSurfaceVariant
                                  : cs.onErrorContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _permissionTitle,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _permission.isGranted
                                  ? cs.onSecondaryContainer
                                  : _permission ==
                                          NotificationPermissionStatus
                                              .unsupported
                                      ? cs.onSurfaceVariant
                                      : cs.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _permissionMessage,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _permission.isGranted
                            ? cs.onSecondaryContainer
                            : _permission ==
                                    NotificationPermissionStatus.unsupported
                                ? cs.onSurfaceVariant
                                : cs.onErrorContainer,
                      ),
                    ),
                    if (needsSettings) ...[
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _busy ? null : _openNotificationSettings,
                        icon: const Icon(Icons.settings_rounded, size: 18),
                        label: const Text('Open notification settings'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 2,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Alerts',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      'Turned on now; the OS reminder is installed when '
                      'permission is granted.',
                      style:
                          TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _notificationPrefs.budget80,
                      onChanged: _busy
                          ? null
                          : (value) => _updateAlert(
                                value,
                                (preferences) =>
                                    preferences.copyWith(budget80: value),
                              ),
                      title: const Text('Budget at 80%'),
                      subtitle: const Text('Warn before a category is over'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _notificationPrefs.budget100,
                      onChanged: _busy
                          ? null
                          : (value) => _updateAlert(
                                value,
                                (preferences) =>
                                    preferences.copyWith(budget100: value),
                              ),
                      title: const Text('Budget at 100%'),
                      subtitle: const Text('Alert when a category is exceeded'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _notificationPrefs.weeklySummary,
                      onChanged: _busy
                          ? null
                          : (value) => _updateAlert(
                                value,
                                (preferences) =>
                                    preferences.copyWith(weeklySummary: value),
                              ),
                      title: const Text('Weekly spending summary'),
                      subtitle: const Text(
                        'Recap the first time you open the app each week, '
                        'plus a Monday 9:00 reminder',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _notificationPrefs.nseAlerts,
                      onChanged: _busy
                          ? null
                          : (value) => _updateAlert(
                                value,
                                (preferences) =>
                                    preferences.copyWith(nseAlerts: value),
                              ),
                      title: const Text('NSE price & dividends'),
                      subtitle: const Text(
                        'Big moves (5%+) and dividend yields in cached quotes',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 3,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Status',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        if (_busy)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _statusMessage ??
                          (_permission.isGranted
                              ? 'Ready. Last check: '
                                  '${_lastCheck == null ? 'not yet' : _relative(_lastCheck!)}.'
                              : 'Waiting for notification permission.'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _statusIsError ? cs.error : cs.onSurfaceVariant,
                      ),
                    ),
                    if (_lastSent.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Just sent: ${_lastSent.join(' · ')}',
                        style:
                            TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _checkNow,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Check now'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _sendTest,
                            icon: const Icon(Icons.flash_on_rounded, size: 18),
                            label: const Text('Test'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Weekly reminder: '
                      '${_nextWeekly == null ? 'off or waiting for permission' : _formatTime(_nextWeekly!)}'
                      '   ·   NSE nudge: '
                      '${_nextNse == null ? 'off' : _formatTime(_nextNse!)}',
                      style:
                          TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 4,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.backup_table_rounded,
                          color: AppColors.chart[1],
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Automatic backups',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                'Keeps the last N complete backups '
                                '(database + CSV) in private app storage. '
                                'Manual backup and restore are unchanged.',
                                style: TextStyle(
                                    fontSize: 12.5, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _backupSettings.enabled,
                      onChanged: _busy ? null : _setAutoBackup,
                      title: const Text('Automatic backups'),
                      subtitle: const Text(
                        'Runs when Pesa Planner opens or resumes; one run per day',
                      ),
                    ),
                    if (_backupSettings.enabled) ...[
                      Row(
                        children: [
                          const Text('Keep backups'),
                          const SizedBox(width: 12),
                          IconButton(
                            tooltip: 'Keep fewer backups',
                            onPressed: _busy ||
                                    _backupSettings.retention <=
                                        NotificationPreferences.kMinRetention
                                ? null
                                : () => _changeRetention(
                                    _backupSettings.retention - 1),
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          SizedBox(
                            width: 44,
                            child: Center(
                              child: Text('${_backupSettings.retention}'),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Keep more backups',
                            onPressed: _busy ||
                                    _backupSettings.retention >=
                                        NotificationPreferences.kMaxRetention
                                ? null
                                : () => _changeRetention(
                                    _backupSettings.retention + 1),
                            icon: const Icon(Icons.add_rounded),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'retained '
                              '(${NotificationPreferences.kMinRetention}–'
                              '${NotificationPreferences.kMaxRetention})',
                              style: TextStyle(
                                  fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _backupSettings.lastRunAt == null
                            ? 'No automatic backup yet · $_retainedCount kept.'
                            : 'Last backup ${_relative(_backupSettings.lastRunAt!)}'
                                ' · $_retainedCount kept.',
                        style:
                            TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : () => _runBackup(),
                          icon: const Icon(Icons.cloud_upload_rounded),
                          label: const Text('Back up now'),
                        ),
                      ),
                    ],
                    if (_backupMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _backupMessage!,
                        style: TextStyle(
                          fontSize: 12,
                          color:
                              _backupIsError ? cs.error : cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Backups contain sensitive financial data. Automatic backups stay '
              'on this device; use Settings → Back up & restore to export or '
              'restore a full backup.',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

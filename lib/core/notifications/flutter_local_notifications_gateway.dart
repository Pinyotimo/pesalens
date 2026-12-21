import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'notification_gateway.dart';
import 'notification_models.dart';

/// Real [NotificationGateway] backed by flutter_local_notifications.
///
/// Android needs no manifest edits for local notifications; the plugin creates
/// the channel from [AndroidNotificationDetails] and the OS handles permission
/// (Android 13+) and reboots/pending schedules. iOS is asked for permission
/// explicitly here so the prompt only appears when the user enables an alert.
class FlutterLocalNotificationsGateway implements NotificationGateway {
  FlutterLocalNotificationsGateway({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  static const String _channelId = 'pesa_planner_alerts';
  static const String _channelName = 'Alerts & reminders';
  static const String _channelDescription =
      'Budget alerts, weekly summaries and NSE updates';

  Future<void> _ensureReady() async {
    if (_ready) return;
    tz_data.initializeTimeZones();
    final android = AndroidInitializationSettings('@mipmap/ic_launcher');
    final iOS = DarwinInitializationSettings(
      // Ask later, when the user turns an alert on.
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: InitializationSettings(android: android, iOS: iOS),
      onDidReceiveNotificationResponse: (response) async {},
    );
    _ready = true;
  }

  NotificationDetails _details() => NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          // On a secure lock screen Android hides the text of a private
          // notification (budget amounts, share prices) until unlocked.
          visibility: NotificationVisibility.private,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );

  @override
  Future<NotificationPermissionStatus> currentPermission() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final enabled = await android.areNotificationsEnabled();
        return enabled == true
            ? NotificationPermissionStatus.granted
            : NotificationPermissionStatus.denied;
      }
      final iOS = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iOS != null) {
        final options = await iOS.checkPermissions();
        if (options == null) {
          return NotificationPermissionStatus.unknown;
        }
        final alert = options.isAlertEnabled;
        final sound = options.isSoundEnabled;
        return (alert || sound)
            ? NotificationPermissionStatus.granted
            : NotificationPermissionStatus.denied;
      }
      return NotificationPermissionStatus.unsupported;
    } catch (_) {
      return NotificationPermissionStatus.unknown;
    }
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        return granted == true
            ? NotificationPermissionStatus.granted
            : NotificationPermissionStatus.denied;
      }
      final iOS = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iOS != null) {
        final granted = await iOS.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted == true
            ? NotificationPermissionStatus.granted
            : NotificationPermissionStatus.denied;
      }
      return NotificationPermissionStatus.unsupported;
    } catch (_) {
      return NotificationPermissionStatus.unknown;
    }
  }

  @override
  Future<NotificationResult> showNow(NotificationRequest request) async {
    try {
      await _ensureReady();
      await _plugin.show(
        id: request.id,
        title: request.title,
        body: request.body,
        notificationDetails: _details(),
        payload: request.payload,
      );
      return const NotificationResult.ok();
    } catch (e) {
      return NotificationResult.failure('$e');
    }
  }

  @override
  Future<NotificationResult> schedule(NotificationRequest request) async {
    try {
      final at = request.scheduledAt;
      if (at == null) {
        return const NotificationResult.failure(
          'A scheduled notification needs a time.',
        );
      }
      await _ensureReady();
      final components = switch (request.repeat) {
        NotificationRepeat.daily => DateTimeComponents.time,
        NotificationRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
        NotificationRepeat.none => null,
      };
      await _plugin.zonedSchedule(
        id: request.id,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: _details(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: request.title,
        body: request.body,
        payload: request.payload,
        matchDateTimeComponents: components,
      );
      return const NotificationResult.ok();
    } catch (e) {
      return NotificationResult.failure('$e');
    }
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<bool> openNotificationSettings() async {
    try {
      final opened = await _plugin.openAppNotificationSettings();
      return opened == true;
    } catch (_) {
      return false;
    }
  }
}

import 'notification_models.dart';

/// Platform boundary for local notifications.
///
/// The app talks only to this interface so the scheduling/decision logic can
/// be tested with a fake gateway and so a different plugin (or a web build)
/// can be substituted without touching the service.
abstract class NotificationGateway {
  Future<NotificationPermissionStatus> currentPermission();

  /// Asks the OS. On Android 13+ this is the runtime notification permission;
  /// on iOS it is the alert/sound/badge prompt.
  Future<NotificationPermissionStatus> requestPermission();

  /// Shows a notification immediately (for test alerts and budget alerts).
  Future<NotificationResult> showNow(NotificationRequest request);

  /// Schedules a one-off or repeating notification.
  Future<NotificationResult> schedule(NotificationRequest request);

  Future<void> cancel(int id);

  Future<void> cancelAll();

  /// Opens the OS notification settings page, when the platform supports it.
  Future<bool> openNotificationSettings();
}

import 'dart:io';

import 'package:mpesa_planner/core/backup/periodic_backup_service.dart';
import 'package:mpesa_planner/core/notifications/notification_gateway.dart';
import 'package:mpesa_planner/core/notifications/notification_models.dart';

/// In-memory notification gateway: records what the service tries to schedule
/// or show and can fail on demand to exercise error states.
class FakeNotificationGateway implements NotificationGateway {
  FakeNotificationGateway({
    this.permission = NotificationPermissionStatus.granted,
    this.requestResult = NotificationPermissionStatus.granted,
  });

  NotificationPermissionStatus permission;
  NotificationPermissionStatus requestResult;
  bool scheduleFails = false;
  bool showFails = false;

  final List<NotificationRequest> scheduled = <NotificationRequest>[];
  final List<NotificationRequest> shown = <NotificationRequest>[];
  final List<int> cancelled = <int>[];

  @override
  Future<NotificationPermissionStatus> currentPermission() async => permission;

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    permission = requestResult;
    return permission;
  }

  @override
  Future<NotificationResult> showNow(NotificationRequest request) async {
    shown.add(request);
    return showFails
        ? const NotificationResult.failure(
            'the notification could not be shown')
        : const NotificationResult.ok();
  }

  @override
  Future<NotificationResult> schedule(NotificationRequest request) async {
    scheduled.add(request);
    return scheduleFails
        ? const NotificationResult.failure('the schedule could not be saved')
        : const NotificationResult.ok();
  }

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Future<void> cancelAll() async {}

  @override
  Future<bool> openNotificationSettings() async => true;
}

/// In-memory backup sink: every write is appended and every prune is recorded
/// in the list, so retention can be asserted without touching the disk.
class FakeBackupSink implements BackupSink {
  FakeBackupSink({DateTime Function()? clock, Iterable<BackupFile>? seed})
      : items = <BackupFile>[...?seed];

  final List<BackupFile> items;
  int writes = 0;

  @override
  Future<BackupFile> write(DateTime now) async {
    writes++;
    final backup = BackupFile(
      database: File('/fake/${now.microsecondsSinceEpoch}_$writes.db'),
      csv: File('/fake/${now.microsecondsSinceEpoch}_$writes.csv'),
      createdAt: now,
      transactionCount: 7,
    );
    items.add(backup);
    return backup;
  }

  @override
  Future<List<BackupFile>> list() async => List<BackupFile>.of(items);

  @override
  Future<void> delete(BackupFile backup) async =>
      items.removeWhere((existing) => identical(existing, backup));

  @override
  Future<int> deleteOrphans() async => 0;
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/backup/periodic_backup_service.dart';
import 'package:mpesa_planner/core/notifications/notification_models.dart';
import 'package:mpesa_planner/core/notifications/notification_planner.dart';

class _FakeBackupSink implements BackupSink {
  final List<BackupFile> items = <BackupFile>[];
  int writes = 0;

  @override
  Future<BackupFile> write(DateTime now) async {
    final backup = BackupFile(
      database: File('/fake/${now.millisecondsSinceEpoch}.db'),
      csv: File('/fake/${now.millisecondsSinceEpoch}.csv'),
      createdAt: now,
      transactionCount: 0,
    );
    items.add(backup);
    writes++;
    return backup;
  }

  @override
  Future<List<BackupFile>> list() async => List<BackupFile>.of(items);

  @override
  Future<void> delete(BackupFile backup) async => items.remove(backup);

  @override
  Future<int> deleteOrphans() async => 0;
}

void main() {
  group('PeriodicBackupService retention', () {
    test('keeps only the newest backups and deletes older ones', () async {
      final sink = _FakeBackupSink();
      final service = PeriodicBackupService(
        sink: sink,
        clock: () => DateTime(2026, 1, 10),
        retentionCount: 2,
        interval: const Duration(days: 1),
      );

      for (var day = 0; day < 4; day++) {
        await service.runIfDue(
          now: DateTime(2026, 1, 1).add(Duration(days: day)),
          force: true,
        );
      }

      expect(sink.writes, 4);
      expect(sink.items, hasLength(2));
      final stamps = sink.items.map((b) => b.createdAt).toList()..sort();
      expect(stamps, [DateTime(2026, 1, 3), DateTime(2026, 1, 4)]);
    });

    test('does not run before the interval has elapsed', () async {
      final sink = _FakeBackupSink();
      final service = PeriodicBackupService(
        sink: sink,
        clock: () => DateTime(2026, 1, 1),
        retentionCount: 5,
        interval: const Duration(days: 1),
      );

      final result = await service.runIfDue(
        now: DateTime(2026, 1, 1),
        lastRunAt: DateTime(2026, 1, 1, 23),
      );

      expect(result.status, BackupRunStatus.skipped);
      expect(sink.writes, 0);
    });
  });

  group('NotificationPlanner budget rules', () {
    test('emits 80% and 100% alerts, most severe first', () {
      final alerts = NotificationPlanner.budgetAlerts(
        <BudgetUsage>[
          const BudgetUsage(category: 'Groceries', limit: 1000, spent: 900),
          const BudgetUsage(category: 'Transport', limit: 500, spent: 500),
          const BudgetUsage(category: 'Savings', limit: 1000, spent: 100),
        ],
        budget80: true,
        budget100: true,
        now: DateTime(2026, 1, 1),
      );

      expect(alerts.map((a) => a.usage.category).toList(),
          ['Transport', 'Groceries']);
      expect(alerts.map((a) => a.thresholdPercent).toList(), [100, 80]);
    });

    test('honours the enabled switches and ignores unused budgets', () {
      final usages = <BudgetUsage>[
        const BudgetUsage(category: 'Groceries', limit: 1000, spent: 900),
        const BudgetUsage(category: 'Transport', limit: 500, spent: 500),
      ];

      expect(
        NotificationPlanner.budgetAlerts(
          usages,
          budget80: false,
          budget100: true,
          now: DateTime(2026, 1, 1),
        ),
        hasLength(1),
      );
      expect(
        NotificationPlanner.budgetAlerts(
          usages,
          budget80: true,
          budget100: false,
          now: DateTime(2026, 1, 1),
        ),
        hasLength(1),
      );
      expect(
        NotificationPlanner.budgetAlerts(
          usages,
          budget80: false,
          budget100: false,
          now: DateTime(2026, 1, 1),
        ),
        isEmpty,
      );
    });
  });
}

import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/backup/periodic_backup_service.dart';
import '../../core/localization.dart';
import '../../core/styling.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import '../import/sms_auto_sync.dart';

/// Snapshot of things that decide whether the user can trust the numbers.
class DataHealth {
  const DataHealth({
    required this.unparsed,
    required this.lastBackup,
    required this.backupKnown,
  });

  final int unparsed;
  final DateTime? lastBackup;

  /// False when the backup folder could not be read, so no claim is made.
  final bool backupKnown;

  static const staleBackupAfter = Duration(days: 30);

  bool backupStale(DateTime now) =>
      backupKnown &&
      (lastBackup == null || now.difference(lastBackup!) > staleBackupAfter);

  /// Cheap first paint: only the local database, never the file system.
  static Future<DataHealth> loadQuick(AppDb db) async {
    var unparsed = 0;
    try {
      unparsed = (await db.unparsedBodies()).length;
    } catch (_) {}
    return DataHealth(unparsed: unparsed, lastBackup: null, backupKnown: false);
  }

  static Future<DataHealth> load(AppDb db, {Directory? backupDir}) async {
    var unparsed = 0;
    try {
      unparsed = (await db.unparsedBodies()).length;
    } catch (_) {}
    DateTime? last;
    var known = false;
    try {
      final dir = backupDir ?? await defaultAutoBackupDirectory();
      final files = await FolderBackupSink(db: db, directory: dir).list();
      known = true;
      for (final f in files) {
        if (last == null || f.createdAt.isAfter(last)) last = f.createdAt;
      }
    } catch (_) {}
    return DataHealth(unparsed: unparsed, lastBackup: last, backupKnown: known);
  }
}

/// Compact strip of trust cues on Home. Each chip is a 48dp action.
class DataHealthStrip extends StatelessWidget {
  const DataHealthStrip({
    super.key,
    required this.health,
    required this.lockEnabled,
    required this.onSync,
    required this.onReview,
    required this.onBackup,
    required this.onLock,
    this.now,
  });

  final DataHealth health;
  final bool lockEnabled;
  final VoidCallback onSync;
  final VoidCallback onReview;
  final VoidCallback onBackup;
  final VoidCallback onLock;
  final DateTime? now;

  String _ago(AppStrings s, DateTime at, DateTime now) {
    final d = now.difference(at);
    if (d.inMinutes < 1) return s.t('health.justNow');
    if (d.inMinutes < 60) return s.f('health.minAgo', {'n': '${d.inMinutes}'});
    if (d.inHours < 24) return s.f('health.hrAgo', {'n': '${d.inHours}'});
    return s.f('health.dayAgo', {'n': '${d.inDays}'});
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final clock = now ?? DateTime.now();
    return ValueListenableBuilder<SmsSyncInfo?>(
      valueListenable: SmsSyncStatus.last,
      builder: (context, sync, _) {
        final chips = <Widget>[
          _chip(
            context,
            key: 'sync',
            icon:
                sync == null ? Icons.sync_disabled_rounded : Icons.sync_rounded,
            label: sync == null
                ? s.t('health.syncNone')
                : s.f('health.sync', {
                    'when': _ago(s, sync.at, clock),
                    'n': '${sync.added}',
                  }),
            warn: sync == null,
            onTap: onSync,
          ),
          if (health.unparsed > 0)
            _chip(
              context,
              key: 'review',
              icon: Icons.rule_rounded,
              label: s.f('health.review', {'n': '${health.unparsed}'}),
              warn: true,
              onTap: onReview,
            ),
          if (health.backupKnown)
            _chip(
              context,
              key: 'backup',
              icon: Icons.backup_outlined,
              label: health.lastBackup == null
                  ? s.t('health.backupNever')
                  : health.backupStale(clock)
                      ? s.f('health.backupOld',
                          {'when': _ago(s, health.lastBackup!, clock)})
                      : s.f('health.backupOk',
                          {'when': _ago(s, health.lastBackup!, clock)}),
              warn: health.backupStale(clock),
              onTap: onBackup,
            ),
          _chip(
            context,
            key: 'lock',
            icon: lockEnabled ? Icons.lock_rounded : Icons.lock_open_rounded,
            label: lockEnabled ? s.t('health.lockOn') : s.t('health.lockOff'),
            warn: false,
            onTap: onLock,
          ),
        ];
        return Semantics(
          container: true,
          label: s.t('health.title'),
          child: Wrap(spacing: 8, runSpacing: 8, children: chips),
        );
      },
    );
  }

  Widget _chip(
    BuildContext context, {
    required String key,
    required IconData icon,
    required String label,
    required bool warn,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final color = warn ? AppColors.warning(context) : cs.onSurfaceVariant;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppTouch.minimum),
      child: ActionChip(
        key: ValueKey('health-$key'),
        avatar: Icon(icon, size: 18, color: color),
        label: Text(label),
        onPressed: onTap,
        side: BorderSide(color: warn ? color : cs.outlineVariant),
        backgroundColor: cs.surfaceContainer,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }
}

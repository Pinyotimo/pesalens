import 'package:flutter/widgets.dart';
import '../../data/database.dart';
import 'sms_importer.dart';

/// Outcome of the latest automatic SMS sync, for the Home data-health strip.
class SmsSyncInfo {
  const SmsSyncInfo(this.at, this.added, this.unparsed);
  final DateTime at;
  final int added;
  final int unparsed;
}

/// In-memory status shared with the UI; null until a sync has completed.
abstract final class SmsSyncStatus {
  static final ValueNotifier<SmsSyncInfo?> last =
      ValueNotifier<SmsSyncInfo?>(null);
}

/// Imports new M-Pesa/bank SMS silently when the app starts and each time it
/// returns to the foreground (throttled). Does nothing without SMS permission.
class SmsAutoSync extends StatefulWidget {
  final AppDb db;
  final bool enabled;
  final Widget child;
  final Duration minGap;
  const SmsAutoSync(
      {super.key,
      required this.db,
      required this.child,
      this.enabled = true,
      this.minGap = const Duration(seconds: 30)});

  @override
  State<SmsAutoSync> createState() => _SmsAutoSyncState();
}

class _SmsAutoSyncState extends State<SmsAutoSync> with WidgetsBindingObserver {
  DateTime? _last;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(SmsAutoSync old) {
    super.didUpdateWidget(old);
    if (widget.enabled && !old.enabled) _sync(force: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync({bool force = false}) async {
    if (!widget.enabled || _running) return;
    final now = DateTime.now();
    if (!force && _last != null && now.difference(_last!) < widget.minGap) {
      return;
    }
    _running = true;
    try {
      // Only throttle after a real import, so granting permission is picked
      // up the moment the app resumes.
      final res = await SmsImporter(widget.db).importIfPermitted();
      if (res != null) {
        _last = DateTime.now();
        SmsSyncStatus.last.value = SmsSyncInfo(_last!, res.added, res.unparsed);
      }
    } finally {
      _running = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

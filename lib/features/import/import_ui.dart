import 'package:flutter/material.dart';
import '../../data/database.dart';
import 'sms_importer.dart';

/// Runs the SMS import behind a progress dialog and reports the outcome.
/// Returns null if it failed (a snackbar explains why).
Future<ImportResult?> runImport(BuildContext context, AppDb db) async {
  final progress = ValueNotifier<(int, int)>((0, 0));
  final nav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: ValueListenableBuilder<(int, int)>(
          valueListenable: progress,
          builder: (_, p, __) {
            final (done, total) = p;
            return Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 8),
              const Icon(Icons.sms_rounded, size: 40),
              const SizedBox(height: 16),
              Text(
                  total == 0
                      ? 'Reading your messages…'
                      : 'Importing $done of $total',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                    minHeight: 8, value: total == 0 ? null : done / total),
              ),
              const SizedBox(height: 8),
            ]);
          },
        ),
      ),
    ),
  );

  try {
    final res = await SmsImporter(db)
        .importAll(onProgress: (d, t) => progress.value = (d, t));
    nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(res.summary)));
    return res;
  } catch (e) {
    nav.pop();
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return null;
  } finally {
    progress.dispose();
  }
}

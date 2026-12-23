import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/parser/mpesa_parser.dart';
import '../../core/parser/bank_parser.dart';
import '../../data/database.dart';
import '../categorize/categorizer.dart';

class ImportResult {
  final int scanned, added, duplicates, unparsed;
  const ImportResult(this.scanned, this.added, this.duplicates, this.unparsed);

  String get summary {
    if (scanned == 0) return 'No messages found in your inbox.';
    return 'Found $scanned messages: $added new, '
        '$duplicates already saved'
        '${unparsed > 0 ? ', $unparsed not recognised' : ''}.';
  }

  @override
  String toString() => summary;
}

class SmsImporter {
  final AppDb db;
  SmsImporter(this.db);

  static final _codeStart =
      RegExp(r'^\s*[A-Z0-9]{10}\s+confirmed', caseSensitive: false);

  /// Sender ids vary ("MPESA", "M-PESA", "MPESA "), so match loosely and
  /// also accept anything whose body starts like an M-Pesa confirmation.
  static bool _isMpesa(String? address, String body) {
    final a =
        (address ?? '').toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return a.contains('MPESA') || _codeStart.hasMatch(body);
  }

  /// Silent import for app start/resume: never prompts. Returns null when
  /// SMS permission has not been granted (or on any read failure).
  Future<ImportResult?> importIfPermitted() async {
    try {
      if (!await Permission.sms.isGranted) return null;
      return await importAll(prompt: false);
    } catch (_) {
      return null;
    }
  }

  /// Reads the entire inbox, so every historical M-Pesa message is imported.
  Future<ImportResult> importAll(
      {void Function(int done, int total)? onProgress,
      bool prompt = true}) async {
    final status =
        prompt ? await Permission.sms.request() : await Permission.sms.status;
    if (!status.isGranted) {
      throw StateError(status.isPermanentlyDenied
          ? 'SMS permission is blocked. Enable it in Settings > Apps > Pesa Planner > Permissions.'
          : 'SMS permission denied');
    }

    final inbox = await SmsQuery().querySms(kinds: [SmsQueryKind.inbox]);
    final msgs = inbox.where((s) {
      final b = s.body;
      if (b == null || b.trim().isEmpty) return false;
      // Bank senders arrive in the same inbox as M-Pesa.
      return BankParser.sourceFor(s.address) != null || _isMpesa(s.address, b);
    }).toList()
      ..sort((a, b) =>
          (a.date ?? DateTime(2000)).compareTo(b.date ?? DateTime(2000)));

    final categorizer = Categorizer(await db.learnedRules());
    var added = 0, dupes = 0, unparsed = 0, done = 0;

    await db.transaction(() async {
      for (final s in msgs) {
        final body = s.body!;
        final source = BankParser.sourceFor(s.address);
        final tx = source != null
            ? BankParser.parse(s.address!, body)
            : MpesaParser.parse(body);
        if (tx == null) {
          await db.addUnparsed(body, s.date);
          unparsed++;
        } else {
          final ok = await db.addTransaction(
            tx,
            categorizer.categorize(tx),
            s.date ?? DateTime.now(),
            source: source ?? 'mpesa',
          );
          ok ? added++ : dupes++;
        }
        done++;
        if (done % 25 == 0 || done == msgs.length) {
          onProgress?.call(done, msgs.length);
          await Future<void>.delayed(Duration.zero); // let the UI paint
        }
      }
    });
    return ImportResult(msgs.length, added, dupes, unparsed);
  }
}

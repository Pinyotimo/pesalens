import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/parser/mpesa_parser.dart';
import '../../data/database.dart';
import '../categorize/categorizer.dart';

class ImportResult {
  final int added, duplicates, unparsed;
  const ImportResult(this.added, this.duplicates, this.unparsed);
  @override
  String toString() =>
      'added: $added, duplicates: $duplicates, unparsed: $unparsed';
}

class SmsImporter {
  final AppDb db;
  SmsImporter(this.db);

  Future<ImportResult> importAll() async {
    final status = await Permission.sms.request();
    if (!status.isGranted) {
      throw StateError('SMS permission denied');
    }

    final msgs = await SmsQuery().querySms(
      kinds: [SmsQueryKind.inbox],
      address: 'MPESA',
    );

    final categorizer = Categorizer(await db.learnedRules());
    var added = 0, dupes = 0, unparsed = 0;

    msgs.sort((a, b) =>
        (a.date ?? DateTime(2000)).compareTo(b.date ?? DateTime(2000)));

    for (final s in msgs) {
      final body = s.body;
      if (body == null || body.trim().isEmpty) continue;

      final tx = MpesaParser.parse(body);
      if (tx == null) {
        await db.addUnparsed(body, s.date);
        unparsed++;
        continue;
      }
      final ok = await db.addTransaction(
        tx,
        categorizer.categorize(tx),
        s.date ?? DateTime.now(),
      );
      ok ? added++ : dupes++;
    }
    return ImportResult(added, dupes, unparsed);
  }
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../data/database.dart';

// Android emulator -> host machine. For a real phone use your PC's LAN IP
// (e.g. http://192.168.1.10:3000) or a deployed URL.
const kProxyUrl = 'http://10.0.2.2:3000/categorize';

class LlmCategorizer {
  final AppDb db;
  final String endpoint;

  LlmCategorizer(this.db, {String? endpoint})
      : endpoint = endpoint ?? kProxyUrl;

  Future<int> run() async {
    final categories = await db.allCategories();
    final names = await db.uncategorizedCounterparties();
    if (names.isEmpty) return 0;

    var applied = 0;
    for (var i = 0; i < names.length; i += 40) {
      final batch =
          names.sublist(i, i + 40 > names.length ? names.length : i + 40);
      final res = await http
          .post(Uri.parse(endpoint),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'payees': batch, 'categories': categories}))
          .timeout(const Duration(seconds: 45));
      if (res.statusCode != 200) {
        throw StateError('Proxy ${res.statusCode}: ${res.body}');
      }
      final map = (jsonDecode(res.body) as Map).cast<String, dynamic>();
      for (final e in map.entries) {
        final cat = e.value as String;
        if (categories.contains(cat) && cat != 'Other') {
          await db.applyAiCategory(e.key, cat);
          applied++;
        }
      }
    }
    return applied;
  }
}

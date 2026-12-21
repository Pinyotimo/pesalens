import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database.dart';
import '../../core/network_policy.dart';

// Android emulator -> host machine. For a real phone use your PC's LAN IP
// (e.g. http://192.168.1.10:3000) or a deployed URL.
const kProxyUrl = 'http://10.0.2.2:3000/categorize';

/// Key holding the shared proxy secret sent as the `x-ai-key` header
/// (must match AI_PROXY_SECRET on the proxy).
const kAiProxySecretKey = 'ai_proxy_secret';

class LlmCategorizer {
  final AppDb db;
  final String endpoint;
  final String apiKey;
  final http.Client _client;

  LlmCategorizer(
    this.db, {
    String? endpoint,
    String? apiKey,
    http.Client? client,
  })  : endpoint = endpoint ?? kProxyUrl,
        apiKey = apiKey ?? '',
        _client = client ?? http.Client();

  Future<int> run() async {
    final categories = await db.allCategories();
    final names = await db.uncategorizedCounterparties();
    if (names.isEmpty) return 0;

    final String secret;
    if (apiKey.isNotEmpty) {
      secret = apiKey;
    } else {
      secret = await _storedSecret();
    }
    final problem = transportProblem(Uri.parse(endpoint));
    if (problem != null) throw StateError(problem);
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (secret.isNotEmpty) headers['x-ai-key'] = secret;

    var applied = 0;
    for (var i = 0; i < names.length; i += 40) {
      final batch =
          names.sublist(i, i + 40 > names.length ? names.length : i + 40);
      final res = await _client
          .post(
            Uri.parse(endpoint),
            headers: headers,
            body: jsonEncode({'payees': batch, 'categories': categories}),
          )
          .timeout(const Duration(seconds: 45));
      if (res.statusCode != 200) {
        throw StateError(_errorMessage(res));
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

  Future<String> _storedSecret() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(kAiProxySecretKey) ?? '';
  }

  String _errorMessage(http.Response res) {
    var detail = res.body.trim();
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['error'] is String) {
        detail = decoded['error'] as String;
      }
    } catch (_) {
      // Keep the raw body when the proxy did not return JSON.
    }
    final hint = switch (res.statusCode) {
      401 =>
        '\nCheck that AI_PROXY_SECRET on the proxy matches the secret saved in AI Insights.',
      429 => '\nThe AI proxy is rate limited; wait a minute and try again.',
      502 =>
        '\nThe AI provider failed; check the proxy logs and provider credentials.',
      _ => '',
    };
    return 'AI proxy ${res.statusCode}: $detail$hint';
  }
}

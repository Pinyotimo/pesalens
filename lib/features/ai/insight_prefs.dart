import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persists the AI opt-in and per-insight dismiss/thumbs state.
///
/// IDs are stable strings produced by [InsightEngine], so dismissal survives
/// reloads. Nothing here contacts the network.
class InsightStore {
  static const optInKey = 'ai_insights_opt_in';
  static const dismissedKey = 'ai_insights_dismissed';
  static const reactionsKey = 'ai_insights_reactions';

  final SharedPreferences _prefs;

  InsightStore(this._prefs);

  static Future<InsightStore> open() async =>
      InsightStore(await SharedPreferences.getInstance());

  bool get optIn => _prefs.getBool(optInKey) ?? false;

  Future<void> setOptIn(bool value) => _prefs.setBool(optInKey, value);

  Set<String> get dismissed {
    final raw = _prefs.getString(dismissedKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toSet();
      }
    } catch (_) {
      // Corrupt value: treat as no dismissals rather than blocking the UI.
    }
    return {};
  }

  Future<void> dismiss(String id) async {
    final next = {...dismissed}..add(id);
    await _prefs.setString(dismissedKey, jsonEncode(next.toList()..sort()));
  }

  Future<void> undismiss(String id) async {
    final next = {...dismissed}..remove(id);
    await _prefs.setString(dismissedKey, jsonEncode(next.toList()..sort()));
  }

  Future<void> clearDismissed() async {
    await _prefs.remove(dismissedKey);
  }

  Map<String, String> get reactions {
    final raw = _prefs.getString(reactionsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final result = <String, String>{};
        for (final e in decoded.entries) {
          if (e.key is String && e.value is String) {
            result[e.key as String] = e.value as String;
          }
        }
        return result;
      }
    } catch (_) {
      // Corrupt value: ignore it.
    }
    return {};
  }

  Future<void> setReaction(String id, String? value) async {
    final next = Map<String, String>.from(reactions);
    if (value == null || value.isEmpty) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    await _prefs.setString(reactionsKey, jsonEncode(next));
  }
}

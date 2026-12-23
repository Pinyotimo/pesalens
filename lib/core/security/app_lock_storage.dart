import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_lock_config.dart';

abstract class AppLockStorage {
  Future<AppLockConfig?> load();
  Future<void> save(AppLockConfig config);
  Future<void> clear();
}

class SecureAppLockStorage implements AppLockStorage {
  static const _key = 'app_lock_config_v1';
  final FlutterSecureStorage _secure;

  SecureAppLockStorage({FlutterSecureStorage? secure})
      : _secure = secure ?? const FlutterSecureStorage();

  @override
  Future<AppLockConfig?> load() async {
    try {
      final raw = await _secure.read(key: _key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return AppLockConfig.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(AppLockConfig config) =>
      _secure.write(key: _key, value: jsonEncode(config.toJson()));

  @override
  Future<void> clear() => _secure.delete(key: _key);
}

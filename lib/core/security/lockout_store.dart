import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// PIN brute-force state that must survive an app restart, otherwise
/// force-closing the app resets the attempt counter.
class LockoutState {
  final int failures;
  final int strikes;
  final DateTime? until;
  const LockoutState({this.failures = 0, this.strikes = 0, this.until});

  Map<String, dynamic> toJson() => {
        'failures': failures,
        'strikes': strikes,
        'until': until?.millisecondsSinceEpoch,
      };

  factory LockoutState.fromJson(Map<String, dynamic> j) => LockoutState(
        failures: j['failures'] is int ? j['failures'] as int : 0,
        strikes: j['strikes'] is int ? j['strikes'] as int : 0,
        until: j['until'] is int
            ? DateTime.fromMillisecondsSinceEpoch(j['until'] as int)
            : null,
      );
}

abstract class LockoutStore {
  Future<LockoutState> load();
  Future<void> save(LockoutState state);
}

/// Used when a custom [AppLockStorage] is injected (tests): nothing touches
/// platform channels.
class InMemoryLockoutStore implements LockoutStore {
  LockoutState _state = const LockoutState();
  @override
  Future<LockoutState> load() async => _state;
  @override
  Future<void> save(LockoutState state) async => _state = state;
}

class SecureLockoutStore implements LockoutStore {
  static const _key = 'app_lock_lockout_v1';
  final FlutterSecureStorage _secure;
  SecureLockoutStore({FlutterSecureStorage? secure})
      : _secure = secure ?? const FlutterSecureStorage();

  @override
  Future<LockoutState> load() async {
    try {
      final raw = await _secure.read(key: _key);
      if (raw == null || raw.isEmpty) return const LockoutState();
      final d = jsonDecode(raw);
      return d is Map<String, dynamic>
          ? LockoutState.fromJson(d)
          : const LockoutState();
    } catch (_) {
      return const LockoutState();
    }
  }

  @override
  Future<void> save(LockoutState state) async {
    try {
      await _secure.write(key: _key, value: jsonEncode(state.toJson()));
    } catch (_) {}
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_lock_config.dart';
import 'app_lock_storage.dart';
import 'biometric_auth.dart';
import 'lockout_store.dart';
import 'pin_hasher.dart';
import 'secure_window.dart';

class AppLockController extends ChangeNotifier {
  AppLockController({
    AppLockStorage? storage,
    BiometricAuth? biometrics,
    SecureWindowService? secureWindow,
    LockoutStore? lockoutStore,
    DateTime Function()? now,
  })  : _storage = storage ?? SecureAppLockStorage(),
        _lockoutStore = lockoutStore ??
            (storage == null
                ? SecureLockoutStore()
                : InMemoryLockoutStore()),
        _biometrics = biometrics ?? LocalAuthBiometric(),
        _secureWindow = secureWindow ?? MethodChannelSecureWindow(),
        _now = now ?? DateTime.now;

  final AppLockStorage _storage;
  final BiometricAuth _biometrics;
  final SecureWindowService _secureWindow;
  final LockoutStore _lockoutStore;
  int _strikes = 0;
  final DateTime Function() _now;

  AppLockConfig? _config;
  bool _locked = false;
  bool _biometricsAvailable = false;
  int _failures = 0;
  DateTime? _lockoutUntil;
  DateTime? _backgroundAt;

  AppLockConfig? get config => _config;
  bool get enabled => _config?.enabled ?? false;
  bool get locked => _locked;
  bool get biometricsEnabled => _config?.biometricsEnabled ?? false;
  bool get biometricsAvailable => _biometricsAvailable;
  Duration get lockDelay =>
      _config?.lockDelay ?? AppLockDefaults.defaultLockDelay;
  bool get isLockedOut =>
      _lockoutUntil != null && _now().isBefore(_lockoutUntil!);
  Duration get lockoutRemaining {
    final until = _lockoutUntil;
    if (until == null) return Duration.zero;
    final remaining = until.difference(_now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> load() async {
    try {
      _config = await _storage.load();
    } catch (_) {
      _config = null;
    }
    _locked = _config?.enabled ?? false;
    if (_locked) {
      final st = await _lockoutStore.load();
      _failures = st.failures;
      _strikes = st.strikes;
      _lockoutUntil = st.until;
    }
    _biometricsAvailable =
        _config?.enabled == true ? await _biometrics.available : false;
    if (_locked) await _secureWindow.setSecure(true);
    notifyListeners();
  }

  Future<bool> enable({
    required String pin,
    bool useBiometrics = false,
    Duration? lockDelay,
  }) async {
    if (!_isValidPin(pin)) return false;
    final config = AppLockConfig.create(
      pin: pin,
      biometricsEnabled: useBiometrics,
      lockDelay:
          lockDelay ?? _config?.lockDelay ?? AppLockDefaults.defaultLockDelay,
    );
    try {
      await _storage.save(config);
    } catch (_) {
      return false;
    }
    _config = config;
    _locked = false;
    _failures = 0;
    _strikes = 0;
    _lockoutUntil = null;
    _backgroundAt = null;
    _biometricsAvailable = useBiometrics ? await _biometrics.available : false;
    await _persistLockout();
    await _secureWindow.setSecure(false);
    notifyListeners();
    return true;
  }

  Future<bool> unlockPin(String pin) async {
    final config = _config;
    if (config == null || !config.enabled || _lockedOutNow) return false;
    if (PinHasher.verify(
      pin,
      config.pinSalt,
      config.pinHash,
      config.pinIterations,
    )) {
      _resetLockout();
      _locked = false;
      await _upgradeHashIfWeak(pin, config);
      await _secureWindow.setSecure(false);
      notifyListeners();
      return true;
    }
    _recordFailure();
    return false;
  }

  /// PINs saved with the old, cheap iteration count are re-hashed on the
  /// next successful unlock.
  Future<void> _upgradeHashIfWeak(String pin, AppLockConfig config) async {
    if (config.pinIterations >= AppLockDefaults.pinIterations) return;
    final salt = PinHasher.newSalt();
    final updated = config.copyWith(
      pinSalt: salt,
      pinIterations: AppLockDefaults.pinIterations,
      pinHash: PinHasher.hash(pin, salt, AppLockDefaults.pinIterations),
    );
    try {
      await _storage.save(updated);
      _config = updated;
    } catch (_) {}
  }

  void _resetLockout() {
    _failures = 0;
    _strikes = 0;
    _lockoutUntil = null;
    unawaited(_persistLockout());
  }

  Future<void> _persistLockout() => _lockoutStore.save(LockoutState(
      failures: _failures, strikes: _strikes, until: _lockoutUntil));

  Future<bool> unlockWithBiometric() async {
    final config = _config;
    if (config == null ||
        !config.enabled ||
        !config.biometricsEnabled ||
        _lockedOutNow) {
      return false;
    }
    if (!_biometricsAvailable) {
      _biometricsAvailable = await _biometrics.available;
    }
    if (!_biometricsAvailable) return false;
    if (await _biometrics.authenticate('Unlock Pesa Planner')) {
      _resetLockout();
      _locked = false;
      await _secureWindow.setSecure(false);
      notifyListeners();
      return true;
    }
    // A cancelled or failed scan is not a PIN guess: the OS enforces its own
    // biometric lockout, so it does not count toward the PIN lockout.
    return false;
  }

  Future<bool> disable({required String pin}) async {
    final config = _config;
    if (config == null || !config.enabled) return false;
    if (!PinHasher.verify(
      pin,
      config.pinSalt,
      config.pinHash,
      config.pinIterations,
    )) {
      return false;
    }
    _config = null;
    _locked = false;
    _failures = 0;
    _strikes = 0;
    _lockoutUntil = null;
    _backgroundAt = null;
    await _persistLockout();
    try {
      await _storage.clear();
    } catch (_) {}
    await _secureWindow.setSecure(false);
    notifyListeners();
    return true;
  }

  Future<bool> changePin({
    required String current,
    required String next,
  }) async {
    final config = _config;
    if (config == null || !config.enabled) return false;
    if (!PinHasher.verify(
      current,
      config.pinSalt,
      config.pinHash,
      config.pinIterations,
    )) {
      return false;
    }
    if (!_isValidPin(next)) return false;
    final salt = PinHasher.newSalt();
    final updated = config.copyWith(
      pinSalt: salt,
      pinHash: PinHasher.hash(next, salt, config.pinIterations),
    );
    try {
      await _storage.save(updated);
    } catch (_) {
      return false;
    }
    _config = updated;
    notifyListeners();
    return true;
  }

  Future<bool> setBiometricsEnabled(bool enabled) async {
    final config = _config;
    if (config == null || !config.enabled) return false;
    if (enabled) {
      // Prove it works on this device before relying on it to unlock.
      _biometricsAvailable = await _biometrics.available;
      if (!_biometricsAvailable ||
          !await _biometrics
              .authenticate('Confirm biometrics for Pesa Planner')) {
        return false;
      }
    }
    final updated = config.copyWith(biometricsEnabled: enabled);
    try {
      await _storage.save(updated);
    } catch (_) {
      return false;
    }
    _config = updated;
    notifyListeners();
    return true;
  }

  Future<bool> setLockDelay(Duration delay) async {
    final config = _config;
    if (config == null || !config.enabled) return false;
    final updated = config.copyWith(lockDelay: delay);
    try {
      await _storage.save(updated);
    } catch (_) {
      return false;
    }
    _config = updated;
    notifyListeners();
    return true;
  }

  Future<void> lock() async {
    _locked = true;
    await _secureWindow.setSecure(true);
    notifyListeners();
  }

  void onPause() {
    if (_config?.enabled == true && !_locked) {
      _backgroundAt = _now();
      unawaited(_secureWindow.setSecure(true));
    }
  }

  void onResume() {
    final config = _config;
    if (config == null || !config.enabled) return;
    final at = _backgroundAt;
    if (at == null) return;
    _backgroundAt = null;
    if (_now().difference(at) >= config.lockDelay) {
      _locked = true;
      unawaited(_secureWindow.setSecure(true));
    } else {
      unawaited(_secureWindow.setSecure(false));
    }
    notifyListeners();
  }

  bool get _lockedOutNow {
    final until = _lockoutUntil;
    return until != null && _now().isBefore(until);
  }

  bool _isValidPin(String pin) => RegExp(r'^[0-9]{4,6}$').hasMatch(pin);

  void _recordFailure() {
    _failures++;
    if (_failures >= AppLockDefaults.maxPinFailures) {
      _lockoutUntil = _now().add(AppLockDefaults.lockoutFor(_strikes));
      _strikes++;
      _failures = 0;
    }
    unawaited(_persistLockout());
    notifyListeners();
  }
}

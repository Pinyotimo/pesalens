import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/security/app_lock_config.dart';
import 'package:mpesa_planner/core/security/app_lock_controller.dart';
import 'package:mpesa_planner/core/security/app_lock_storage.dart';
import 'package:mpesa_planner/core/security/biometric_auth.dart';
import 'package:mpesa_planner/core/security/lockout_store.dart';
import 'package:mpesa_planner/core/security/pin_hasher.dart';
import 'package:mpesa_planner/core/security/secure_window.dart';

class _Storage implements AppLockStorage {
  AppLockConfig? config;
  @override
  Future<AppLockConfig?> load() async => config;
  @override
  Future<void> save(AppLockConfig c) async => config = c;
  @override
  Future<void> clear() async => config = null;
}

class _Bio implements BiometricAuth {
  bool availableResult = true, authResult = true;
  int attempts = 0;
  @override
  Future<bool> get available async => availableResult;
  @override
  Future<bool> authenticate(String reason) async {
    attempts++;
    return authResult;
  }
}

class _Window implements SecureWindowService {
  @override
  Future<void> setSecure(bool secure) async {}
}

class _Store implements LockoutStore {
  LockoutState state = const LockoutState();
  @override
  Future<LockoutState> load() async => state;
  @override
  Future<void> save(LockoutState s) async => state = s;
}

void main() {
  late _Storage storage;
  late _Bio bio;
  late _Store store;
  late DateTime now;

  AppLockController build() => AppLockController(
      storage: storage,
      biometrics: bio,
      secureWindow: _Window(),
      lockoutStore: store,
      now: () => now);

  setUp(() {
    storage = _Storage();
    bio = _Bio();
    store = _Store();
    now = DateTime(2026, 1, 1, 12);
  });

  test('lockout survives an app restart', () async {
    final c = build();
    await c.load();
    await c.enable(pin: '1234');
    await c.lock();
    for (var i = 0; i < 5; i++) {
      await c.unlockPin('0000');
    }
    expect(c.isLockedOut, isTrue);

    final restarted = build();
    await restarted.load();
    expect(restarted.isLockedOut, isTrue);
    expect(await restarted.unlockPin('1234'), isFalse);
  });

  test('failure counter survives restart too', () async {
    final c = build();
    await c.load();
    await c.enable(pin: '1234');
    await c.lock();
    for (var i = 0; i < 4; i++) {
      await c.unlockPin('0000');
    }
    final restarted = build();
    await restarted.load();
    await restarted.unlockPin('0000');
    expect(restarted.isLockedOut, isTrue);
  });

  test('lockout duration escalates', () {
    expect(AppLockDefaults.lockoutFor(0), const Duration(seconds: 30));
    expect(AppLockDefaults.lockoutFor(1), const Duration(minutes: 1));
    expect(AppLockDefaults.lockoutFor(2), const Duration(minutes: 2));
    expect(AppLockDefaults.lockoutFor(30), AppLockDefaults.maxLockout);
  });

  test('cancelled biometric does not count toward PIN lockout', () async {
    final c = build();
    await c.load();
    await c.enable(pin: '1234', useBiometrics: true);
    await c.lock();
    bio.authResult = false;
    for (var i = 0; i < 10; i++) {
      expect(await c.unlockWithBiometric(), isFalse);
    }
    expect(c.isLockedOut, isFalse);
    expect(await c.unlockPin('1234'), isTrue);
  });

  test('enabling biometrics requires a working scan', () async {
    final c = build();
    await c.load();
    await c.enable(pin: '1234');
    bio.authResult = false;
    expect(await c.setBiometricsEnabled(true), isFalse);
    expect(c.biometricsEnabled, isFalse);
    bio.authResult = true;
    bio.availableResult = false;
    expect(await c.setBiometricsEnabled(true), isFalse);
    bio.availableResult = true;
    expect(await c.setBiometricsEnabled(true), isTrue);
    expect(c.biometricsEnabled, isTrue);
  });

  test('biometric unlock works after enable without restart', () async {
    final c = build();
    await c.load();
    await c.enable(pin: '1234', useBiometrics: true);
    expect(c.biometricsAvailable, isTrue);
    await c.lock();
    expect(await c.unlockWithBiometric(), isTrue);
    expect(c.locked, isFalse);
  });

  test('weak legacy PIN hash is upgraded after a successful unlock', () async {
    final salt = PinHasher.newSalt();
    storage.config = AppLockConfig(
        enabled: true,
        pinSalt: salt,
        pinHash: PinHasher.hash('4321', salt, 1200),
        pinIterations: 1200,
        biometricsEnabled: false,
        lockDelay: const Duration(seconds: 30));
    final c = build();
    await c.load();
    expect(c.locked, isTrue);
    expect(await c.unlockPin('4321'), isTrue);
    expect(storage.config!.pinIterations, AppLockDefaults.pinIterations);
    await c.lock();
    expect(await c.unlockPin('4321'), isTrue);
    expect(await c.unlockPin('0000'), isFalse);
  });
}

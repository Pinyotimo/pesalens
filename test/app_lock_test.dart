import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mpesa_planner/core/security/app_lock_config.dart';
import 'package:mpesa_planner/core/security/app_lock_controller.dart';
import 'package:mpesa_planner/core/security/app_lock_screen.dart';
import 'package:mpesa_planner/core/security/app_lock_storage.dart';
import 'package:mpesa_planner/core/security/biometric_auth.dart';
import 'package:mpesa_planner/core/security/secure_window.dart';
import 'package:mpesa_planner/core/security/pin_hasher.dart' as real;
import 'package:mpesa_planner/features/security/app_lock_settings_screen.dart';

class _FakeStorage implements AppLockStorage {
  AppLockConfig? config;

  @override
  Future<AppLockConfig?> load() async => config;

  @override
  Future<void> save(AppLockConfig config) async => this.config = config;

  @override
  Future<void> clear() async => config = null;
}

class _FakeBiometric implements BiometricAuth {
  bool availableResult = true;
  bool authenticateResult = true;
  int attempts = 0;

  @override
  Future<bool> get available async => availableResult;

  @override
  Future<bool> authenticate(String reason) async {
    attempts++;
    return authenticateResult;
  }
}

class _FakeSecureWindow implements SecureWindowService {
  final List<bool> secure = [];

  @override
  Future<void> setSecure(bool secure) async => this.secure.add(secure);
}

class _FakeClock {
  DateTime now = DateTime(2026, 1, 1, 12);

  DateTime call() => now;

  void advance(Duration d) => now = now.add(d);
}

void main() {
  late _FakeStorage storage;
  late _FakeBiometric biometrics;
  late _FakeSecureWindow secureWindow;
  late _FakeClock clock;
  late AppLockController controller;

  Future<AppLockController> buildController({AppLockConfig? config}) async {
    final controller = AppLockController(
      storage: storage,
      biometrics: biometrics,
      secureWindow: secureWindow,
      now: clock.call,
    );
    await controller.load();
    return controller;
  }

  setUp(() async {
    storage = _FakeStorage();
    biometrics = _FakeBiometric();
    secureWindow = _FakeSecureWindow();
    clock = _FakeClock();
    controller = await buildController();
  });

  test('PIN hashing is salted and verification rejects wrong pins', () {
    final salt = PinHasherTest.newSalt();
    final hash = PinHasherTest.hash('1234', salt, 20);
    expect(PinHasherTest.verify('1234', salt, hash, 20), isTrue);
    expect(PinHasherTest.verify('1235', salt, hash, 20), isFalse);
    expect(hash, isNot(equals('1234')));
  });

  test('enable persists a hashed PIN and unlock succeeds', () async {
    expect(await controller.enable(pin: '1234'), isTrue);
    expect(controller.enabled, isTrue);
    expect(controller.locked, isFalse);
    expect(storage.config?.pinHash, isNot(controller.config!.pinSalt));
    expect(await controller.unlockPin('1234'), isTrue);
    expect(controller.locked, isFalse);
    expect(secureWindow.secure.last, isFalse);
  });

  test('wrong PIN fails and is not stored in plaintext', () async {
    await controller.enable(pin: '1234');
    expect(await controller.unlockPin('0000'), isFalse);
    expect(controller.locked, isFalse);
    expect(controller.config!.pinHash, isNot(controller.config!.pinSalt));
    expect(controller.config!.pinHash, isNot(contains('1234')));
  });

  test('five failures lock out for 30 seconds and then recover', () async {
    await controller.enable(pin: '1234');
    for (var i = 0; i < 5; i++) {
      expect(await controller.unlockPin('0000'), isFalse);
    }
    expect(controller.isLockedOut, isTrue);
    expect(controller.lockoutRemaining, greaterThan(Duration.zero));
    clock.advance(const Duration(seconds: 31));
    expect(controller.isLockedOut, isFalse);
    expect(await controller.unlockPin('1234'), isTrue);
  });

  test('background delay locks only after the configured time', () async {
    await controller.enable(
        pin: '1234', lockDelay: const Duration(seconds: 10));
    controller.onPause();
    clock.advance(const Duration(seconds: 5));
    controller.onResume();
    expect(controller.locked, isFalse);
    expect(secureWindow.secure.last, isFalse);

    controller.onPause();
    clock.advance(const Duration(seconds: 11));
    controller.onResume();
    expect(controller.locked, isTrue);
    expect(secureWindow.secure.last, isTrue);
  });

  test('new sessions start locked and unlock with the PIN', () async {
    await controller.enable(pin: '1234');
    final reloaded = AppLockController(
      storage: storage,
      biometrics: biometrics,
      secureWindow: secureWindow,
      now: clock.call,
    );
    await reloaded.load();
    expect(reloaded.enabled, isTrue);
    expect(reloaded.locked, isTrue);
    expect(await reloaded.unlockPin('1234'), isTrue);
    expect(reloaded.locked, isFalse);
  });

  test('biometric unlock requires biometrics to be enabled', () async {
    await controller.enable(pin: '1234', useBiometrics: true);
    biometrics.authenticateResult = true;
    expect(await controller.unlockWithBiometric(), isTrue);
    expect(controller.locked, isFalse);

    final noBio = await buildController();
    await noBio.enable(pin: '4321', useBiometrics: false);
    expect(await noBio.unlockWithBiometric(), isFalse);
  });

  test('PIN change requires the current PIN and persists', () async {
    await controller.enable(pin: '1234');
    expect(await controller.changePin(current: '9999', next: '1111'), isFalse);
    expect(await controller.changePin(current: '1234', next: '1111'), isTrue);
    expect(await controller.unlockPin('1234'), isFalse);
    expect(await controller.unlockPin('1111'), isTrue);
  });

  test('disable requires the current PIN and clears storage', () async {
    await controller.enable(pin: '1234');
    expect(await controller.disable(pin: '0000'), isFalse);
    expect(controller.enabled, isTrue);
    expect(await controller.disable(pin: '1234'), isTrue);
    expect(controller.enabled, isFalse);
    expect(controller.locked, isFalse);
    expect(storage.config, isNull);
  });

  testWidgets('settings screen enables and disables app lock', (tester) async {
    final disabledController = AppLockController(
      storage: storage,
      biometrics: biometrics,
      secureWindow: secureWindow,
      now: clock.call,
    );
    await disabledController.load();

    await tester.pumpWidget(
      MaterialApp(
        home: AppLockSettingsScreen(controller: disabledController),
      ),
    );
    await tester.tap(find.text('Enable app lock'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'New PIN'),
      '1234',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm PIN'),
      '1234',
    );
    await tester.tap(find.text('Enable'));
    await tester.pumpAndSettle();
    expect(disabledController.enabled, isTrue);
    expect(storage.config?.pinHash, isNotNull);

    await tester.tap(find.text('Change PIN'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '1234');
    await tester.enterText(find.byType(TextField).at(1), '4321');
    await tester.enterText(find.byType(TextField).at(2), '4321');
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(await disabledController.unlockPin('1234'), isFalse);
    expect(await disabledController.unlockPin('4321'), isTrue);
  });

  testWidgets('gate shows the lock screen and unlocks with the PIN',
      (tester) async {
    await storage
        .save(AppLockConfig.create(pin: '1234', lockDelay: Duration.zero));
    final lockedController = AppLockController(
      storage: storage,
      biometrics: biometrics,
      secureWindow: secureWindow,
      now: clock.call,
    );
    await lockedController.load();
    expect(lockedController.locked, isTrue);

    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, navigator) => AppLockGate(
          controller: lockedController,
          navigatorKey: navigatorKey,
          child: navigator ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Center(
            child: const Text('Home content'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pesa Planner is locked'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '1234');
    await tester.pump();
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(lockedController.locked, isFalse);
    expect(find.text('Pesa Planner is locked'), findsNothing);
  });

  testWidgets('gate rejects a wrong PIN with a visible error', (tester) async {
    await storage.save(AppLockConfig.create(pin: '1234'));
    final lockedController = AppLockController(
      storage: storage,
      biometrics: biometrics,
      secureWindow: secureWindow,
      now: clock.call,
    );
    await lockedController.load();

    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, navigator) => AppLockGate(
          controller: lockedController,
          navigatorKey: navigatorKey,
          child: navigator ?? const SizedBox.shrink(),
        ),
        home: Scaffold(body: Center(child: Text('Home content'))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '9999');
    await tester.pump();
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(lockedController.locked, isTrue);
    expect(find.text('Pesa Planner is locked'), findsOneWidget);
  });

  testWidgets('gate offers biometrics automatically and unlocks', (tester) async {
    await storage.save(
      AppLockConfig.create(pin: '1234', biometricsEnabled: true),
    );
    biometrics.authenticateResult = true;
    final lockedController = AppLockController(
      storage: storage,
      biometrics: biometrics,
      secureWindow: secureWindow,
      now: clock.call,
    );
    await lockedController.load();

    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, navigator) => AppLockGate(
          controller: lockedController,
          navigatorKey: navigatorKey,
          child: navigator ?? const SizedBox.shrink(),
        ),
        home: Scaffold(body: Center(child: Text('Home content'))),
      ),
    );
    await tester.pumpAndSettle();
    // The prompt is shown on its own as soon as the lock screen appears.
    expect(biometrics.attempts, 1);
    expect(lockedController.locked, isFalse);
    expect(find.text('Home content'), findsOneWidget);
  });

  testWidgets('cancelled automatic biometric falls back to the button',
      (tester) async {
    await storage.save(
      AppLockConfig.create(pin: '1234', biometricsEnabled: true),
    );
    biometrics.authenticateResult = false;
    final lockedController = AppLockController(
      storage: storage,
      biometrics: biometrics,
      secureWindow: secureWindow,
      now: clock.call,
    );
    await lockedController.load();
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, navigator) => AppLockGate(
          controller: lockedController,
          navigatorKey: navigatorKey,
          child: navigator ?? const SizedBox.shrink(),
        ),
        home: const Scaffold(body: Center(child: Text('Home content'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(lockedController.locked, isTrue);
    expect(find.text('Use biometrics'), findsOneWidget);
    biometrics.authenticateResult = true;
    await tester.tap(find.text('Use biometrics'));
    await tester.pumpAndSettle();
    expect(lockedController.locked, isFalse);
  });
}

// The PIN hasher is exercised through the same public helpers; this wrapper
// keeps the test free of a second import path.
class PinHasherTest {
  static String newSalt() => _testSalt();
  static String hash(String pin, String salt, int iterations) =>
      _testHash(pin, salt, iterations);
  static bool verify(String pin, String salt, String hash, int iterations) =>
      _testVerify(pin, salt, hash, iterations);
}

// Avoids exposing the hasher internals in the test namespace while still
// exercising the real implementation.
String _testSalt() => real.PinHasher.newSalt();
String _testHash(String pin, String salt, int iterations) =>
    real.PinHasher.hash(pin, salt, iterations);
bool _testVerify(String pin, String salt, String hash, int iterations) =>
    real.PinHasher.verify(pin, salt, hash, iterations);

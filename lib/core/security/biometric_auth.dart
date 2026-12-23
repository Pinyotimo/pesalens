import 'package:local_auth/local_auth.dart';

abstract class BiometricAuth {
  Future<bool> get available;
  Future<bool> authenticate(String reason);
}

class LocalAuthBiometric implements BiometricAuth {
  const LocalAuthBiometric();

  @override
  Future<bool> get available async {
    try {
      // The prompt is biometric-only (PIN is our own fallback), so the device
      // must actually have an enrolled fingerprint/face, not just a screen lock.
      final enrolled = await LocalAuthentication().getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
    } catch (_) {
      return false;
    }
  }
}

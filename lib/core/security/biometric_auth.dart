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
      final auth = LocalAuthentication();
      return await auth.canCheckBiometrics || await auth.isDeviceSupported();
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
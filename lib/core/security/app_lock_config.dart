import 'pin_hasher.dart';

class AppLockDefaults {
  static const int pinIterations = 60000;
  static const Duration defaultLockDelay = Duration(seconds: 30);
  static const int maxPinFailures = 5;
  static const Duration lockoutDuration = Duration(seconds: 30);
  static const Duration maxLockout = Duration(minutes: 15);

  /// 30s, 1m, 2m, 4m ... capped; each further round of failures doubles it.
  static Duration lockoutFor(int strikes) {
    final secs = lockoutDuration.inSeconds * (1 << strikes.clamp(0, 10));
    final d = Duration(seconds: secs);
    return d > maxLockout ? maxLockout : d;
  }
}

class AppLockConfig {
  final bool enabled;
  final String pinSalt;
  final String pinHash;
  final int pinIterations;
  final bool biometricsEnabled;
  final Duration lockDelay;

  const AppLockConfig({
    required this.enabled,
    required this.pinSalt,
    required this.pinHash,
    required this.pinIterations,
    required this.biometricsEnabled,
    required this.lockDelay,
  });

  factory AppLockConfig.create({
    required String pin,
    bool biometricsEnabled = false,
    Duration lockDelay = AppLockDefaults.defaultLockDelay,
    int pinIterations = AppLockDefaults.pinIterations,
  }) {
    final salt = PinHasher.newSalt();
    return AppLockConfig(
      enabled: true,
      pinSalt: salt,
      pinHash: PinHasher.hash(pin, salt, pinIterations),
      pinIterations: pinIterations,
      biometricsEnabled: biometricsEnabled,
      lockDelay: lockDelay,
    );
  }

  AppLockConfig copyWith({
    bool? enabled,
    String? pinSalt,
    String? pinHash,
    int? pinIterations,
    bool? biometricsEnabled,
    Duration? lockDelay,
  }) {
    return AppLockConfig(
      enabled: enabled ?? this.enabled,
      pinSalt: pinSalt ?? this.pinSalt,
      pinHash: pinHash ?? this.pinHash,
      pinIterations: pinIterations ?? this.pinIterations,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      lockDelay: lockDelay ?? this.lockDelay,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'pinSalt': pinSalt,
        'pinHash': pinHash,
        'pinIterations': pinIterations,
        'biometricsEnabled': biometricsEnabled,
        'lockDelayMillis': lockDelay.inMilliseconds,
      };

  factory AppLockConfig.fromJson(Map<String, dynamic> json) {
    final delayMs = json['lockDelayMillis'];
    return AppLockConfig(
      enabled: json['enabled'] == true,
      pinSalt: json['pinSalt'] as String? ?? '',
      pinHash: json['pinHash'] as String? ?? '',
      pinIterations: json['pinIterations'] is int
          ? json['pinIterations'] as int
          : AppLockDefaults.pinIterations,
      biometricsEnabled: json['biometricsEnabled'] == true,
      lockDelay: delayMs is int && delayMs >= 0
          ? Duration(milliseconds: delayMs)
          : AppLockDefaults.defaultLockDelay,
    );
  }
}

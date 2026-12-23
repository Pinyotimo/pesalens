import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

class PinHasher {
  const PinHasher();

  static final Random _random = Random.secure();

  static String newSalt() =>
      base64Encode(List<int>.generate(16, (_) => _random.nextInt(256)));

  static String hash(String pin, String salt, int iterations) {
    final saltBytes = base64Decode(salt);
    var digest = sha256.convert(<int>[...saltBytes, ...utf8.encode(pin)]);
    for (var i = 1; i < iterations; i++) {
      digest = sha256.convert(<int>[...digest.bytes, ...saltBytes]);
    }
    return base64Encode(digest.bytes);
  }

  static bool verify(
    String pin,
    String salt,
    String expectedHash,
    int iterations,
  ) {
    if (iterations <= 0) return false;
    return _constantEquals(hash(pin, salt, iterations), expectedHash);
  }

  static bool _constantEquals(String a, String b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }
}

import 'dart:io' show Platform;

import 'package:flutter/services.dart';

abstract class SecureWindowService {
  Future<void> setSecure(bool secure);
}

class MethodChannelSecureWindow implements SecureWindowService {
  static const _channel = MethodChannel('pesa/secure_window');

  const MethodChannelSecureWindow();

  @override
  Future<void> setSecure(bool secure) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('setSecure', secure);
    } catch (_) {
      // The lock screen still covers the app; hiding the preview is best-effort.
    }
  }
}

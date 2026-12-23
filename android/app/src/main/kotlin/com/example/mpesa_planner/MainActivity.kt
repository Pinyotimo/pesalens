package com.example.mpesa_planner

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth shows the BiometricPrompt from a FragmentActivity; a plain
// FlutterActivity makes every biometric call fail.
class MainActivity : FlutterFragmentActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pesa/secure_window")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "setSecure" -> {
            val secure = call.arguments as? Boolean ?: false
            if (secure) {
              window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
              window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            result.success(null)
          }
          else -> result.notImplemented()
        }
      }
  }
}

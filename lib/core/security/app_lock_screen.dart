import 'package:flutter/material.dart';

import 'app_lock_controller.dart';

class AppLockGate extends StatefulWidget {
  final AppLockController controller;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final bool lockIsHome;

  const AppLockGate({
    super.key,
    required this.controller,
    required this.navigatorKey,
    required this.child,
    this.lockIsHome = false,
  });

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _lockRoutePushed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _sync() {
    if (!mounted) return;
    setState(() {});
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) return;
    if (widget.controller.locked) {
      if (widget.lockIsHome) return;
      if (_lockRoutePushed) return;
      _lockRoutePushed = true;
      navigator
          .push(
            MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => AppLockScreen(controller: widget.controller),
            ),
          )
          .whenComplete(() => _lockRoutePushed = false);
    } else if (_lockRoutePushed) {
      _lockRoutePushed = false;
      // Pop after the gate's rebuild so its PopScope sees canPop: true.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.navigatorKey.currentState?.pop();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        widget.controller.onPause();
      case AppLifecycleState.resumed:
        widget.controller.onResume();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.controller.locked,
      onPopInvokedWithResult: (didPop, result) {
        // While locked, the lock screen stays above the navigator and the
        // back button cannot leave it.
        if (!didPop && widget.controller.locked) return;
      },
      child: widget.child,
    );
  }
}

class AppLockScreen extends StatefulWidget {
  final AppLockController controller;

  const AppLockScreen({super.key, required this.controller});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final _pin = TextEditingController();
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _pin.addListener(_onPinChanged);
    // Offer the fingerprint/face prompt straight away, PIN stays as fallback.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = widget.controller;
      if (mounted &&
          c.locked &&
          c.biometricsEnabled &&
          c.biometricsAvailable &&
          !c.isLockedOut) {
        _unlockWithBiometric();
      }
    });
  }

  @override
  void dispose() {
    _pin.removeListener(_onPinChanged);
    _pin.dispose();
    super.dispose();
  }

  void _onPinChanged() {
    // The Unlock button's enabled state depends on the PIN text; the TextField
    // does not rebuild its parent, so rebuild here to keep it enabled.
    if (mounted) setState(() {});
  }

  Future<void> _unlockWithPin() async {
    if (_busy) return;
    final pin = _pin.text;
    if (pin.isEmpty) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final ok = await widget.controller.unlockPin(pin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pin.clear();
      if (ok) {
        _error = '';
      } else if (widget.controller.isLockedOut) {
        _error = 'Too many attempts. Try again in '
            '${_format(widget.controller.lockoutRemaining)}.';
      } else {
        _error = 'Incorrect PIN. Try again.';
      }
    });
  }

  Future<void> _unlockWithBiometric() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final ok = await widget.controller.unlockWithBiometric();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pin.clear();
      if (!ok) {
        _error = widget.controller.isLockedOut
            ? 'Too many attempts. Try again in '
                '${_format(widget.controller.lockoutRemaining)}.'
            : 'Biometric unlock was cancelled or failed. Enter your PIN.';
      }
    });
  }

  String _format(Duration d) {
    final seconds = d.inSeconds;
    if (seconds < 60) return '${seconds}s';
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return rest == 0 ? '${minutes}m' : '${minutes}m $rest s';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final controller = widget.controller;
    final canBiometric =
        controller.biometricsEnabled && controller.biometricsAvailable;
    final lockedOut = controller.isLockedOut;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 56,
                    color: cs.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Pesa Planner is locked',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Unlock to continue. Your data stays on this device.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _pin,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textInputAction: TextInputAction.done,
                    autofocus: true,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'PIN',
                      hintText: '4–6 digits',
                      prefixIcon: const Icon(Icons.pin_rounded),
                      errorText: _error.isEmpty ? null : _error,
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _unlockWithPin(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy || lockedOut || _pin.text.isEmpty
                        ? null
                        : _unlockWithPin,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Unlock'),
                  ),
                  if (canBiometric) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed:
                          _busy || lockedOut ? null : _unlockWithBiometric,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text('Use biometrics'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    lockedOut
                        ? 'Locked for security. Try again shortly.'
                        : 'Your PIN is stored only on this device.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

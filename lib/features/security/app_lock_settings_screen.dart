import 'package:flutter/material.dart';

import '../../core/security/app_lock_config.dart';
import '../../core/security/app_lock_controller.dart';
import '../../core/widgets.dart';

class AppLockSettingsScreen extends StatefulWidget {
  final AppLockController controller;

  const AppLockSettingsScreen({super.key, required this.controller});

  @override
  State<AppLockSettingsScreen> createState() => _AppLockSettingsScreenState();
}

class _AppLockSettingsScreenState extends State<AppLockSettingsScreen> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _run(Future<bool> Function() action, String success) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(success)));
    } else {
      setState(() => _error = 'Could not update app lock. Try again.');
    }
  }

  Future<void> _enable() async {
    final newPin = TextEditingController();
    final confirm = TextEditingController();
    var biometrics = false;
    var delay = AppLockDefaults.defaultLockDelay;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('Enable app lock'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose a 4–6 digit PIN. You can add biometrics after '
                  'enabling.',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: newPin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'New PIN',
                    prefixIcon: Icon(Icons.pin_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirm,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Confirm PIN',
                    prefixIcon: Icon(Icons.pin_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  value: biometrics,
                  onChanged: (v) => setState(() => biometrics = v),
                  title: const Text('Use biometrics when available'),
                  subtitle: const Text('You can always fall back to your PIN.'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<Duration>(
                  initialValue: delay,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Lock after'),
                  items: const [
                    DropdownMenuItem(
                      value: Duration(seconds: 0),
                      child: Text('Immediately'),
                    ),
                    DropdownMenuItem(
                      value: Duration(seconds: 30),
                      child: Text('30 seconds'),
                    ),
                    DropdownMenuItem(
                      value: Duration(minutes: 1),
                      child: Text('1 minute'),
                    ),
                    DropdownMenuItem(
                      value: Duration(minutes: 5),
                      child: Text('5 minutes'),
                    ),
                    DropdownMenuItem(
                      value: Duration(minutes: 10),
                      child: Text('10 minutes'),
                    ),
                    DropdownMenuItem(
                      value: Duration(hours: 1),
                      child: Text('1 hour'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => delay = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Enable'),
            ),
          ],
        ),
      ),
    );
    final enteredPin = newPin.text;
    final confirmedPin = confirm.text;
    // The controllers are owned by this dialog's local scope; they are not
    // disposed here because the route is still animating when showDialog
    // returns, and disposing early leaves the TextField listening to a dead
    // controller. The unmounted field removes its listener, so the objects
    // become unreachable without an explicit dispose.
    if (ok != true) return;
    if (enteredPin != confirmedPin ||
        !RegExp(r'^[0-9]{4,6}$').hasMatch(enteredPin)) {
      setState(() => _error = 'Enter matching 4–6 digit PINs.');
      return;
    }
    final success = await widget.controller.enable(
      pin: enteredPin,
      useBiometrics: biometrics,
      lockDelay: delay,
    );
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('App lock enabled')),
      );
    } else {
      setState(() => _error = 'Enter a 4–6 digit PIN and try again.');
    }
  }

  Future<void> _changePin() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Change PIN'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: current,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'Current PIN'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: next,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'New PIN'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirm,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'Confirm new PIN'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Change'),
          ),
        ],
      ),
    );
    final currentPin = current.text;
    final nextPin = next.text;
    final confirmPin = confirm.text;
    // See _enable: let the dialog route tear down the fields instead of
    // disposing the controllers while the pop animation is still running.
    if (ok != true) return;
    if (nextPin != confirmPin ||
        !RegExp(r'^[0-9]{4,6}$').hasMatch(nextPin)) {
      setState(() => _error = 'Enter matching 4–6 digit PINs.');
      return;
    }
    await _run(
      () => widget.controller.changePin(
        current: currentPin,
        next: nextPin,
      ),
      'PIN updated',
    );
  }

  Future<void> _disable() async {
    final current = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disable app lock'),
        content: TextField(
          controller: current,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'Current PIN'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Disable'),
          ),
        ],
      ),
    );
    final currentPin = current.text;
    // See _enable: do not dispose while the dialog is dismissing.
    if (ok != true) return;
    await _run(
      () => widget.controller.disable(pin: currentPin),
      'App lock disabled',
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final controller = widget.controller;
    final enabled = controller.enabled;
    return Scaffold(
      appBar: AppBar(title: const Text('App lock')),
      body: ContentWidth(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: cs.error, fontWeight: FontWeight.w600),
                ),
              ),
            SoftCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      enabled ? 'App lock is on' : 'App lock is off',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      enabled
                          ? 'You will be asked for your PIN or biometrics after '
                              'a background gap or on the next launch.'
                          : 'Add biometric or PIN protection so your transactions '
                              'stay private when the app is not in use.',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    if (enabled) ...[
                      SwitchListTile(
                        value: controller.biometricsEnabled,
                        onChanged: _busy
                            ? null
                            : (v) => _run(
                                  () => controller.setBiometricsEnabled(v),
                                  v ? 'Biometrics enabled' : 'Biometrics disabled',
                                ),
                        title: const Text('Use biometrics'),
                        subtitle: const Text('Falls back to your PIN.'),
                      ),
                      ListTile(
                        leading: const Icon(Icons.timer_outlined),
                        title: const Text('Lock after'),
                        subtitle: Text(_formatDelay(controller.lockDelay)),
                        trailing: DropdownButton<Duration>(
                          value: controller.lockDelay,
                          onChanged: _busy
                              ? null
                              : (v) {
                                  if (v == null) return;
                                  _run(
                                    () => controller.setLockDelay(v),
                                    'Lock delay updated',
                                  );
                                },
                          items: const [
                            DropdownMenuItem(
                              value: Duration(seconds: 0),
                              child: Text('Immediately'),
                            ),
                            DropdownMenuItem(
                              value: Duration(seconds: 30),
                              child: Text('30 seconds'),
                            ),
                            DropdownMenuItem(
                              value: Duration(minutes: 1),
                              child: Text('1 minute'),
                            ),
                            DropdownMenuItem(
                              value: Duration(minutes: 5),
                              child: Text('5 minutes'),
                            ),
                            DropdownMenuItem(
                              value: Duration(minutes: 10),
                              child: Text('10 minutes'),
                            ),
                            DropdownMenuItem(
                              value: Duration(hours: 1),
                              child: Text('1 hour'),
                            ),
                          ],
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.lock_clock_rounded),
                        title: const Text('Lock now'),
                        subtitle: const Text('Lock immediately and require PIN or biometrics.'),
                        onTap: _busy
                            ? null
                            : () => _run(
                                  () async {
                                    await controller.lock();
                                    return true;
                                  },
                                  'Locked',
                                ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : _changePin,
                        icon: const Icon(Icons.pin_rounded),
                        label: const Text('Change PIN'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _disable,
                        icon: const Icon(Icons.lock_open_rounded),
                        label: const Text('Disable app lock'),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: _busy ? null : _enable,
                        icon: const Icon(Icons.lock_outline_rounded),
                        label: const Text('Enable app lock'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDelay(Duration d) {
    if (d == Duration.zero) return 'Immediately';
    if (d.inMinutes >= 1 && d.inMinutes % 60 == 0) {
      return '${d.inMinutes ~/ 60} hour${d.inMinutes ~/ 60 == 1 ? '' : 's'}';
    }
    if (d.inMinutes >= 1) return '${d.inMinutes} minutes';
    return '${d.inSeconds} seconds';
  }
}
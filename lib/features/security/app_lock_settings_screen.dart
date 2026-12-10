import 'package:flutter/material.dart';

import '../../core/localization.dart';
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

  Future<void> _run(
      Future<bool> Function() action, String success, AppStrings s) async {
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
      setState(() => _error = s.t('appLock.updateError'));
    }
  }

  Future<void> _enable() async {
    final s = AppStrings.of(context);
    final newPin = TextEditingController();
    final confirm = TextEditingController();
    var biometrics = false;
    var delay = AppLockDefaults.defaultLockDelay;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: Text(s.t('appLock.enable')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('appLock.enableHint'),
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: newPin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: s.t('appLock.newPin'),
                    prefixIcon: const Icon(Icons.pin_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirm,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: s.t('appLock.confirmPin'),
                    prefixIcon: const Icon(Icons.pin_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  value: biometrics,
                  onChanged: (v) => setState(() => biometrics = v),
                  title: Text(s.t('appLock.biometrics')),
                  subtitle: Text(s.t('appLock.biometricsHint')),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<Duration>(
                  initialValue: delay,
                  isExpanded: true,
                  decoration:
                      InputDecoration(labelText: s.t('appLock.lockAfter')),
                  items: [
                    DropdownMenuItem(
                      value: Duration(seconds: 0),
                      child: Text(s.t('appLock.immediately')),
                    ),
                    DropdownMenuItem(
                      value: Duration(seconds: 30),
                      child: Text(s.t('appLock.thirtySeconds')),
                    ),
                    DropdownMenuItem(
                      value: Duration(minutes: 1),
                      child: Text(s.t('appLock.oneMinute')),
                    ),
                    DropdownMenuItem(
                      value: Duration(minutes: 5),
                      child: Text(s.t('appLock.fiveMinutes')),
                    ),
                    DropdownMenuItem(
                      value: Duration(minutes: 10),
                      child: Text(s.t('appLock.tenMinutes')),
                    ),
                    DropdownMenuItem(
                      value: Duration(hours: 1),
                      child: Text(s.t('appLock.oneHour')),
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
              child: Text(s.t('appLock.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(s.t('appLock.enableAction')),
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
      setState(() => _error = s.t('appLock.pinMismatch'));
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
        SnackBar(content: Text(s.t('appLock.enabled'))),
      );
    } else {
      setState(() => _error = s.t('appLock.pinInvalid'));
    }
  }

  Future<void> _changePin() async {
    final s = AppStrings.of(context);
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.t('appLock.changePin')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: current,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration:
                    InputDecoration(labelText: s.t('appLock.currentPin')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: next,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(labelText: s.t('appLock.newPin')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirm,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration:
                    InputDecoration(labelText: s.t('appLock.confirmNewPin')),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(s.t('appLock.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(s.t('appLock.change')),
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
    if (nextPin != confirmPin || !RegExp(r'^[0-9]{4,6}$').hasMatch(nextPin)) {
      setState(() => _error = s.t('appLock.pinMismatch'));
      return;
    }
    await _run(
      () => widget.controller.changePin(
        current: currentPin,
        next: nextPin,
      ),
      s.t('appLock.pinUpdated'),
      s,
    );
  }

  Future<void> _disable() async {
    final s = AppStrings.of(context);
    final current = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.t('appLock.disableTitle')),
        content: TextField(
          controller: current,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: InputDecoration(labelText: s.t('appLock.currentPin')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(s.t('appLock.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(s.t('appLock.disable')),
          ),
        ],
      ),
    );
    final currentPin = current.text;
    // See _enable: do not dispose while the dialog is dismissing.
    if (ok != true) return;
    await _run(
      () => widget.controller.disable(pin: currentPin),
      s.t('appLock.disabled'),
      s,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final controller = widget.controller;
    final enabled = controller.enabled;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('appLock.title'))),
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
                  style:
                      TextStyle(color: cs.error, fontWeight: FontWeight.w600),
                ),
              ),
            SoftCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      enabled ? s.t('appLock.on') : s.t('appLock.off'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      enabled ? s.t('appLock.onBody') : s.t('appLock.offBody'),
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
                                  v
                                      ? s.t('appLock.biometricsEnabled')
                                      : s.t('appLock.biometricsDisabled'),
                                  s,
                                ),
                        title: Text(s.t('appLock.biometrics')),
                        subtitle: Text(s.t('appLock.biometricsHint')),
                      ),
                      ListTile(
                        leading: const Icon(Icons.timer_outlined),
                        title: Text(s.t('appLock.lockAfter')),
                        subtitle: Text(_formatDelay(controller.lockDelay, s)),
                        trailing: DropdownButton<Duration>(
                          value: controller.lockDelay,
                          onChanged: _busy
                              ? null
                              : (v) {
                                  if (v == null) return;
                                  _run(
                                    () => controller.setLockDelay(v),
                                    s.t('appLock.delayUpdated'),
                                    s,
                                  );
                                },
                          items: [
                            DropdownMenuItem(
                              value: Duration(seconds: 0),
                              child: Text(s.t('appLock.immediately')),
                            ),
                            DropdownMenuItem(
                              value: Duration(seconds: 30),
                              child: Text(s.t('appLock.thirtySeconds')),
                            ),
                            DropdownMenuItem(
                              value: Duration(minutes: 1),
                              child: Text(s.t('appLock.oneMinute')),
                            ),
                            DropdownMenuItem(
                              value: Duration(minutes: 5),
                              child: Text(s.t('appLock.fiveMinutes')),
                            ),
                            DropdownMenuItem(
                              value: Duration(minutes: 10),
                              child: Text(s.t('appLock.tenMinutes')),
                            ),
                            DropdownMenuItem(
                              value: Duration(hours: 1),
                              child: Text(s.t('appLock.oneHour')),
                            ),
                          ],
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.lock_clock_rounded),
                        title: Text(s.t('appLock.lockNow')),
                        subtitle: Text(s.t('appLock.lockNowHint')),
                        onTap: _busy
                            ? null
                            : () => _run(
                                  () async {
                                    await controller.lock();
                                    return true;
                                  },
                                  s.t('appLock.locked'),
                                  s,
                                ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : _changePin,
                        icon: const Icon(Icons.pin_rounded),
                        label: Text(s.t('appLock.changePinItem')),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _disable,
                        icon: const Icon(Icons.lock_open_rounded),
                        label: Text(s.t('appLock.disableItem')),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: _busy ? null : _enable,
                        icon: const Icon(Icons.lock_outline_rounded),
                        label: Text(s.t('appLock.enableItem')),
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

  String _formatDelay(Duration d, AppStrings s) {
    if (d == Duration.zero) return s.t('appLock.seconds');
    if (d.inMinutes >= 1 && d.inMinutes % 60 == 0) {
      return s.f('appLock.hours', {'count': '${d.inMinutes ~/ 60}'});
    }
    if (d.inMinutes >= 1) {
      return s.f('appLock.minutes', {'count': '${d.inMinutes}'});
    }
    return s.f('appLock.secondsCount', {'count': '${d.inSeconds}'});
  }
}

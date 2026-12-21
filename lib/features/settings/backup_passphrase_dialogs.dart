import 'package:flutter/material.dart';

import 'backup_crypto.dart';

/// Result of [askNewPassphrase].
enum PassphraseChoice { cancel, none, encrypt }

class NewPassphrase {
  const NewPassphrase(this.choice, [this.passphrase]);
  final PassphraseChoice choice;
  final String? passphrase;
}

/// Asks whether to protect an export, and for a passphrase typed twice.
Future<NewPassphrase> askNewPassphrase(BuildContext context) async {
  final result = await showDialog<NewPassphrase>(
    context: context,
    builder: (_) => const _NewPassphraseDialog(),
  );
  return result ?? const NewPassphrase(PassphraseChoice.cancel);
}

/// Asks for the passphrase of an encrypted backup. Returns null on cancel.
Future<String?> askPassphrase(BuildContext context, {String? error}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _EnterPassphraseDialog(error: error),
  );
}

class _NewPassphraseDialog extends StatefulWidget {
  const _NewPassphraseDialog();

  @override
  State<_NewPassphraseDialog> createState() => _NewPassphraseDialogState();
}

class _NewPassphraseDialogState extends State<_NewPassphraseDialog> {
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  String? _error;

  @override
  void dispose() {
    _pass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    final problem = passphraseProblem(_pass.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    if (_pass.text != _confirm.text) {
      setState(() => _error = 'The two passphrases do not match.');
      return;
    }
    Navigator.pop(context, NewPassphrase(PassphraseChoice.encrypt, _pass.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Protect this backup?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A backup contains your payees, amounts and balances. Add a '
              'passphrase so only you can open it if the file is shared or '
              'lost. There is no way to recover a forgotten passphrase.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('passphrase'),
              controller: _pass,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Passphrase'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('passphrase-confirm'),
              controller: _confirm,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Repeat passphrase'),
              onSubmitted: (_) => _submit(),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _show,
              onChanged: (v) => setState(() => _show = v ?? false),
              title: const Text('Show passphrase'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(
              context, const NewPassphrase(PassphraseChoice.cancel)),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('no-encryption'),
          onPressed: () => Navigator.pop(
              context, const NewPassphrase(PassphraseChoice.none)),
          child: const Text('No passphrase'),
        ),
        FilledButton(
          key: const ValueKey('encrypt'),
          onPressed: _submit,
          child: const Text('Encrypt'),
        ),
      ],
    );
  }
}

class _EnterPassphraseDialog extends StatefulWidget {
  const _EnterPassphraseDialog({this.error});
  final String? error;

  @override
  State<_EnterPassphraseDialog> createState() => _EnterPassphraseDialogState();
}

class _EnterPassphraseDialogState extends State<_EnterPassphraseDialog> {
  final _pass = TextEditingController();
  bool _show = false;

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Passphrase needed'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('This backup is protected. Enter its passphrase.'),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('passphrase'),
            controller: _pass,
            autofocus: true,
            obscureText: !_show,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Passphrase',
              errorText: widget.error,
              suffixIcon: IconButton(
                tooltip: _show ? 'Hide passphrase' : 'Show passphrase',
                icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _show = !_show),
              ),
            ),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('unlock'),
          onPressed: () => Navigator.pop(context, _pass.text),
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}

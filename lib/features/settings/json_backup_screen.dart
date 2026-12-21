import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/widgets.dart';
import '../../data/database.dart';

import 'json_backup_format.dart';
import 'json_backup_codec.dart';
import 'json_backup_restore.dart';
import 'backup_passphrase_dialogs.dart';
import 'backup_crypto.dart';

/// Restore a JSON backup, choosing Merge (keep current data, add missing) or
/// Replace (delete current data first). Validation happens before the mode
/// choice is shown, so a corrupt or wrong-version file never reaches the app.
class JsonBackupScreen extends StatefulWidget {
  const JsonBackupScreen({super.key, required this.db});

  final AppDb db;

  @override
  State<JsonBackupScreen> createState() => _JsonBackupScreenState();
}

class _JsonBackupScreenState extends State<JsonBackupScreen> {
  final JsonBackupDecoder _decoder = const JsonBackupDecoder();
  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  Future<void> _restore() async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json', kEncryptedBackupExtension],
    );
    if (picked.isEmpty) return;
    final path = picked.single.path;
    if (path == null) return;

    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final json = await File(path).readAsString();
      final root = await _decodeAskingPassphrase(json);
      if (root == null) {
        // The user cancelled the passphrase prompt.
        if (mounted) setState(() => _busy = false);
        return;
      }
      final data = JsonBackupData.parse(
        root,
        appSchemaVersion: widget.db.schemaVersion,
      );
      if (!mounted) return;

      final mode = await _chooseMode(data);
      if (mode == null || !mounted) return;

      final messenger = ScaffoldMessenger.of(context);
      final progress = ValueNotifier<String>('Applying backup…');
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                ValueListenableBuilder<String>(
                  valueListenable: progress,
                  builder: (_, value, __) => Text(
                    value,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final result = await applyJsonBackup(widget.db, root, mode: mode);
      if (!mounted) return;
      Navigator.of(context).pop();
      WidgetsBinding.instance.addPostFrameCallback((_) => progress.dispose());
      setState(() {
        _busy = false;
        _status = result.summary;
        _statusIsError = false;
      });
      messenger.showSnackBar(SnackBar(content: Text(result.summary)));
    } on JsonBackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.message;
        _statusIsError = true;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Restore failed: $e';
        _statusIsError = true;
        _busy = false;
      });
    }
  }

  /// Decodes [json], asking for a passphrase when the backup is encrypted and
  /// asking again after a wrong one. Returns null if the user cancels.
  Future<Map<String, Object?>?> _decodeAskingPassphrase(String json) async {
    String? error;
    while (true) {
      String? passphrase;
      if (isEncryptedBackup(json)) {
        if (!mounted) return null;
        passphrase = await askPassphrase(context, error: error);
        if (passphrase == null) return null;
        if (mounted) {
          setState(() => _status = 'Unlocking backup…');
        }
      }
      try {
        return await _decoder.decode(json, passphrase: passphrase);
      } on WrongPassphraseException {
        error = 'Wrong passphrase. Try again.';
      }
    }
  }

  Future<RestoreMode?> _chooseMode(JsonBackupData data) {
    RestoreMode selected = RestoreMode.merge;
    final fmt = DateFormat('d MMM y');
    final filter = data.filterFrom != null ||
            data.filterTo != null ||
            data.filterCategory != null
        ? 'This backup is filtered'
            '${data.filterFrom != null ? ' from ${fmt.format(data.filterFrom!)}' : ''}'
            '${data.filterTo != null ? ' to ${fmt.format(data.filterTo!)}' : ''}'
            '${data.filterCategory != null ? ' · ${data.filterCategory}' : ''}.\n'
            'Only the matching transactions are included.'
        : null;

    return showDialog<RestoreMode>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Restore JSON backup'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${data.transactions.length} transactions · '
                  '${data.categories.length} categories · '
                  '${data.budgets.length} budgets · '
                  '${data.goals.length} goals · '
                  '${data.rules.length} rules · '
                  '${data.tags.length} tags · '
                  '${data.assets.length} assets · '
                  '${data.holdings.length} holdings',
                ),
                if (filter != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    filter,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.merge,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Merge'),
                  subtitle: const Text(
                    'Keep what is in Pesa Planner now and add only what the '
                    'backup is missing. Nothing already saved is changed.',
                  ),
                ),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.overwrite,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Replace everything'),
                  subtitle: const Text(
                    'Delete all current data and load this backup. This cannot '
                    'be undone.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(selected),
              child: Text(selected == RestoreMode.merge ? 'Merge' : 'Replace'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Restore JSON backup')),
      body: ContentWidth(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FadeSlideIn(
              index: 0,
              child: Text(
                'Choose a .json backup made by Pesa Planner. Check what is in '
                'it, then pick Merge or Replace. Merge keeps your current data; '
                'Replace deletes it first.',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              index: 1,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.data_object_rounded,
                          color: cs.primary,
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('JSON backup',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                'Readable backup of transactions and settings. '
                                'Restoring replaces or merges the whole database.',
                                style: TextStyle(
                                    fontSize: 12.5, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _restore,
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Choose JSON file…'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
            if (_status != null) ...[
              const SizedBox(height: 16),
              SoftCard(
                color:
                    _statusIsError ? cs.errorContainer : cs.secondaryContainer,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.error_outline_rounded
                          : Icons.info_outline_rounded,
                      color: _statusIsError
                          ? cs.onErrorContainer
                          : cs.onSecondaryContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _status!,
                        style: TextStyle(
                          color: _statusIsError
                              ? cs.onErrorContainer
                              : cs.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/widgets.dart';
import '../../data/database.dart';
import '../import/import_ui.dart';
import '../import/statement_import.dart';

/// SMS access status, the Play-compliant disclosure, re-import and the
/// messages the parsers could not recognise.
class SmsPermissionsScreen extends StatefulWidget {
  final AppDb db;
  const SmsPermissionsScreen({super.key, required this.db});

  @override
  State<SmsPermissionsScreen> createState() => _SmsPermissionsScreenState();
}

class _SmsPermissionsScreenState extends State<SmsPermissionsScreen> {
  PermissionStatus? _status;
  bool _busy = false;
  late Future<List<String>> _unparsed = widget.db.unparsedBodies();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final status = await Permission.sms.status;
    if (mounted) setState(() => _status = status);
  }

  Future<void> _request() async {
    final status = await Permission.sms.request();
    if (mounted) setState(() => _status = status);
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    await runImport(context, widget.db);
    if (mounted) {
      setState(() {
        _busy = false;
        _unparsed = widget.db.unparsedBodies();
      });
    }
  }

  /// Opens a CSV statement and imports it. PDF is not supported yet, so the
  /// picker is restricted to .csv and the result is shown in a dialog.
  Future<void> _importStatement() async {
    if (_busy) return;

    final List<PlatformFile>? files;
    try {
      files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
    } catch (e) {
      _snack('Could not open the file picker: $e');
      return;
    }
    if (!mounted) return;
    if (files.isEmpty) return; // the user cancelled

    final file = files.first;
    List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (e) {
      _snack('Could not read "${file.name}".');
      return;
    }

    final csv =
        utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');

    setState(() => _busy = true);
    try {
      final result = await StatementImporter(widget.db).importCsv(csv);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _unparsed = widget.db.unparsedBodies();
      });
      await _showResult(result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await _showImportError(e, file.name);
    }
  }

  Future<void> _showResult(StatementImportResult result) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Statement import'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Scanned: ${result.scanned} rows'),
            const SizedBox(height: 8),
            _resultLine(
                Icons.add_circle_outline_rounded, 'Added', result.added),
            _resultLine(
                Icons.copy_all_rounded, 'Duplicates', result.duplicates),
            if (result.skippedNotCompleted > 0)
              _resultLine(Icons.block_rounded, 'Not completed',
                  result.skippedNotCompleted),
            _resultLine(
                Icons.error_outline_rounded, 'Not recognised', result.unparsed),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _resultLine(IconData icon, String label, int value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(label)),
            Text('$value', style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );

  Future<void> _showImportError(Object error, String fileName) async {
    final message = error is StatementFormatException
        ? error.message
        : 'Could not read "$fileName": $error';
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Could not import statement'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  bool get _granted => _status == PermissionStatus.granted;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final granted = _granted;
    final permanent = _status == PermissionStatus.permanentlyDenied;
    return Scaffold(
      appBar: AppBar(title: const Text('M-Pesa Messages & Permissions')),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            FadeSlideIn(
              index: 0,
              child: SoftCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      granted
                          ? Icons.check_circle_rounded
                          : permanent
                              ? Icons.block_rounded
                              : Icons.lock_outline_rounded,
                      color: granted
                          ? Colors.green
                          : permanent
                              ? cs.error
                              : cs.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            granted
                                ? 'SMS access granted'
                                : 'SMS access not granted',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _status?.name ?? 'Not checked yet',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : (granted ? null : _request),
                  icon: const Icon(Icons.sms_outlined),
                  label: Text(granted ? 'Granted' : 'Allow SMS access'),
                ),
                OutlinedButton.icon(
                  onPressed: () => openAppSettings(),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Open settings'),
                ),
              ],
            ),
            if (permanent)
              const Padding(
                padding: EdgeInsets.only(top: 10, left: 4),
                child: Text(
                  'Access is blocked. Allow Pesa Planner in Android '
                  'Settings > Apps > Permissions > SMS, then return.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            const SizedBox(height: 16),
            const SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('How we use SMS access',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text(
                    'Pesa Planner reads the message inbox only to recognise '
                    'M-Pesa and bank messages, parses them on this device, and '
                    'never uploads message contents. Google Play requires this '
                    'disclosure for SMS access. On Android 14 and newer only the '
                    'default SMS app can read SMS, so if permission is denied '
                    'here, set Pesa Planner as the default SMS app or re-import '
                    'from that context.',
                    style: TextStyle(fontSize: 12.5, height: 1.35),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftCard(
              onTap: _busy ? null : _import,
              child: Row(
                children: [
                  const Icon(Icons.download_rounded),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('Re-import the whole inbox',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftCard(
              onTap: _busy ? null : _importStatement,
              child: Row(
                children: [
                  const Icon(Icons.upload_file_rounded),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Import statement (CSV)',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'CSV only — PDF statements are not supported yet.',
                          style: TextStyle(
                              fontSize: 12.5, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SectionHeader('Unparsed messages'),
            const SizedBox(height: 8),
            FutureBuilder<List<String>>(
              future: _unparsed,
              builder: (_, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final bodies = snap.data!;
                if (bodies.isEmpty) {
                  return const SoftCard(
                    child: Text(
                      'None. Every M-Pesa, bank and statement row was recognised.',
                      style: TextStyle(fontSize: 13),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final b in bodies)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SoftCard(
                          child: Text(b,
                              maxLines: 4, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

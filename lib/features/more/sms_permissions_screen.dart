import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/localization.dart';
import '../../core/parser/message_redactor.dart';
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
    final s = AppStrings.of(context);

    final List<PlatformFile>? files;
    try {
      files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
    } catch (e) {
      _snack(s.f('sms.pickerError', {'error': '$e'}));
      return;
    }
    if (!mounted) return;
    if (files.isEmpty) return; // the user cancelled

    final file = files.first;
    List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (e) {
      _snack(s.f('sms.readError', {'file': file.name}));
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
    final s = AppStrings.of(context);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('sms.resultTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.f('sms.scanned', {'n': '${result.scanned}'})),
            const SizedBox(height: 8),
            _resultLine(Icons.add_circle_outline_rounded, s.t('sms.added'),
                result.added),
            _resultLine(Icons.copy_all_rounded, s.t('sms.duplicates'),
                result.duplicates),
            if (result.skippedNotCompleted > 0)
              _resultLine(Icons.block_rounded, s.t('sms.notCompleted'),
                  result.skippedNotCompleted),
            _resultLine(Icons.error_outline_rounded, s.t('sms.notRecognised'),
                result.unparsed),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.t('sms.ok')),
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
    final s = AppStrings.of(context);
    final message = error is StatementFormatException
        ? error.message
        : s.f('sms.importError', {'file': fileName, 'error': '$error'});
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.t('sms.errorTitle')),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.t('sms.ok')),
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
    final s = AppStrings.of(context);
    final cs = Theme.of(context).colorScheme;
    final granted = _granted;
    final permanent = _status == PermissionStatus.permanentlyDenied;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('sms.title'))),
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
                                ? s.t('sms.granted')
                                : s.t('sms.notGranted'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _status == null
                                ? s.t('sms.status')
                                : s.f('sms.statusLabel',
                                    {'status': _status!.name}),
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
                  label: Text(
                      granted ? s.t('sms.grantedLabel') : s.t('sms.allow')),
                ),
                OutlinedButton.icon(
                  onPressed: () => openAppSettings(),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(s.t('sms.openSettings')),
                ),
              ],
            ),
            if (permanent)
              Padding(
                padding: EdgeInsets.only(top: 10, left: 4),
                child: Text(
                  s.t('sms.blockedBody'),
                  style: TextStyle(fontSize: 12),
                ),
              ),
            const SizedBox(height: 16),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('sms.howWeUse'),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text(
                    s.t('sms.howWeUseBody'),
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
                  Expanded(
                    child: Text(s.t('sms.reimport'),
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
                        Text(
                          s.t('sms.importStatement'),
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.t('sms.csvOnly'),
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
            SectionHeader(s.t('sms.unparsed')),
            const SizedBox(height: 8),
            FutureBuilder<List<String>>(
              future: _unparsed,
              builder: (_, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final bodies = snap.data!;
                if (bodies.isEmpty) {
                  return SoftCard(
                    child: Text(
                      s.t('sms.unparsedNone'),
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
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(b,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis),
                              ),
                              IconButton(
                                tooltip: s.t('sms.reportTooltip'),
                                icon: const Icon(Icons.flag_outlined),
                                onPressed: () => _report(b),
                              ),
                            ],
                          ),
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

  Future<void> _report(String body) async {
    final s = AppStrings.of(context);
    final redacted = redactSms(body);
    final share = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('sms.reportTitle')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('sms.reportBody')),
              const SizedBox(height: 12),
              SelectableText(redacted),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.t('sms.reportCancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('sms.reportShare')),
          ),
        ],
      ),
    );
    if (share != true) return;
    await SharePlus.instance.share(ShareParams(
      text: redacted,
      subject: 'Pesa Planner: unrecognised message',
    ));
  }
}

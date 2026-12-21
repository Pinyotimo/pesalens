import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../import/statement_preview.dart';
import '../import/statement_preview_screen.dart';
import 'json_backup.dart';

import 'backup_service.dart';
import 'export_files.dart';
import 'backup_passphrase_dialogs.dart';

/// Export transactions (CSV) and a SQLite snapshot through the system share
/// sheet, and restore a backup with a schema-version check and confirmation.
class ExportBackupScreen extends StatefulWidget {
  const ExportBackupScreen({super.key, required this.db});

  final AppDb db;

  @override
  State<ExportBackupScreen> createState() => _ExportBackupScreenState();
}

class _ExportBackupScreenState extends State<ExportBackupScreen> {
  late final BackupService _service = BackupService(widget.db);

  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  List<String> _categories = const [];
  DateTime? _filteredFrom;
  DateTime? _filteredTo;
  String? _filteredCategory;
  StatementCommitResult? _lastImport;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await widget.db.allCategories();
      if (!mounted) return;
      setState(() => _categories = categories);
    } catch (_) {
      // Category filtering is optional; the full export still works.
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final directory = await getTemporaryDirectory();
      final bundle = await _service.exportBundle(directory: directory.path);
      if (!mounted) return;

      final result = await SharePlus.instance.share(ShareParams(
        files: [
          XFile(bundle.csvFile.path, mimeType: 'text/csv'),
          XFile(bundle.databaseFile.path, mimeType: 'application/vnd.sqlite3'),
        ],
        subject: 'Pesa Planner backup',
        text:
            'My Pesa Planner backup (${bundle.transactionCount} transactions).',
      ));
      if (!mounted) return;
      setState(() {
        _status = result.status == ShareResultStatus.success
            ? 'Backup shared.'
            : 'Backup is saved in ${directory.path}.';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Export failed: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['db', 'sqlite', 'sqlite3'],
    );
    final path = picked.isEmpty ? null : picked.single.path;
    if (path == null) return;

    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final info = await _service.inspectBackup(path);
      if (!mounted) return;

      final mode = await _chooseRestoreMode(info);
      if (mode == null || !mounted) return;

      if (mode == RestoreMode.merge) {
        final result = await mergeDatabaseBackup(widget.db, path);
        if (!mounted) return;
        setState(() {
          _status = result.summary;
          _statusIsError = false;
        });
        return;
      }

      // Replace: close the live connection before swapping the file: an open
      // SQLite connection would keep the old database inode. The app must be
      // restarted after a successful restore to load the new file.
      final confirmed = await confirm(
        context,
        title: 'Replace all data?',
        message: 'This backup has ${info.transactionCount} transactions '
            '(schema version ${info.version}). Every transaction, category, '
            'budget and tag currently in Pesa Planner will be deleted. '
            'The app must be restarted afterwards.',
        action: 'Replace',
      );
      if (!confirmed || !mounted) return;

      await widget.db.close();
      await _service.restoreBackup(path,
          targetPath: await _service.liveDatabasePath());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Backup restored'),
          content: const Text(
            'Your data has been restored. Restart Pesa Planner to load it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } on IncompatibleBackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.message;
        _statusIsError = true;
      });
    } on BackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Restore failed: $e\nRestart the app to reload your data.';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<RestoreMode?> _chooseRestoreMode(BackupInfo info) {
    RestoreMode selected = RestoreMode.overwrite;
    return showDialog<RestoreMode>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Restore backup'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${info.transactionCount} transactions · '
                  'schema version ${info.version}',
                ),
                const SizedBox(height: 12),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.merge,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Merge'),
                  subtitle: const Text(
                    'Keep current data and add what is missing. No restart '
                    'needed; nothing already saved is changed.',
                  ),
                ),
                RadioListTile<RestoreMode>(
                  value: RestoreMode.overwrite,
                  groupValue: selected,
                  onChanged: (value) => setState(() => selected = value!),
                  title: const Text('Replace everything'),
                  subtitle: const Text(
                    'Delete all current data and load this backup. The app must '
                    'be restarted, and this cannot be undone.',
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

  Future<void> _exportFiltered({required bool json}) async {
    if (_busy) return;
    String? passphrase;
    if (json) {
      final choice = await askNewPassphrase(context);
      if (choice.choice == PassphraseChoice.cancel || !mounted) return;
      passphrase = choice.passphrase;
    }
    setState(() {
      _busy = true;
      _status = json && passphrase != null ? 'Encrypting backup…' : null;
      _statusIsError = false;
    });
    try {
      final directory = await getTemporaryDirectory();
      final exported = json
          ? await writeFilteredJsonExport(
              widget.db,
              from: _filteredFrom,
              to: _filteredTo,
              category: _filteredCategory,
              directory: directory.path,
              passphrase: passphrase,
            )
          : await writeFilteredCsvExport(
              widget.db,
              from: _filteredFrom,
              to: _filteredTo,
              category: _filteredCategory,
              directory: directory.path,
            );
      if (!mounted) return;
      final result = await SharePlus.instance.share(ShareParams(
        files: [
          XFile(
            exported.file.path,
            mimeType: passphrase != null
                ? 'application/octet-stream'
                : json
                    ? 'application/json'
                    : 'text/csv',
          ),
        ],
        subject: 'Pesa Planner ${json ? 'backup' : 'export'}',
        text: '${exported.transactionCount} transaction'
            '${exported.transactionCount == 1 ? '' : 's'} '
            '${json ? 'in a JSON backup' : 'in CSV'}.',
      ));
      if (!mounted) return;
      setState(() {
        _status = result.status == ShareResultStatus.success
            ? '${exported.format} exported and shared '
                '(${exported.transactionCount} transactions).'
            : '${exported.format} saved in ${directory.path} '
                '(${exported.transactionCount} transactions).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Export failed: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final directory = await getTemporaryDirectory();
      final exported = await writeFilteredPdfExport(
        widget.db,
        from: _filteredFrom,
        to: _filteredTo,
        category: _filteredCategory,
        directory: directory.path,
      );
      if (!mounted) return;
      final result = await SharePlus.instance.share(ShareParams(
        files: [XFile(exported.file.path, mimeType: 'application/pdf')],
        subject: 'Pesa Planner PDF export',
        text: '${exported.transactionCount} transactions in a PDF.',
      ));
      if (!mounted) return;
      setState(() {
        _status = result.status == ShareResultStatus.success
            ? 'PDF exported and shared (${exported.transactionCount} transactions).'
            : 'PDF saved in ${directory.path} '
                '(${exported.transactionCount} transactions).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Export failed: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importCsv() async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'pdf'],
    );
    if (picked.isEmpty) return;
    final file = picked.single;
    if (file.path == null) return;

    setState(() {
      _busy = true;
      _status = null;
      _statusIsError = false;
    });
    try {
      final bytes = await file.readAsBytes();
      final csv = utf8.decode(bytes, allowMalformed: true);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => StatementPreviewScreen(
          db: widget.db,
          csv: csv,
          bytes: bytes,
          sourceName: file.name,
          onFinished: (result) {
            if (mounted) setState(() => _lastImport = result);
          },
        ),
      ));
      if (!mounted) return;
      if (_lastImport != null) {
        setState(() {
          _status = _lastImport!.summary;
          _statusIsError = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Could not read that file: $e';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreJson() async {
    if (_busy) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => JsonBackupScreen(db: widget.db),
    ));
    if (!mounted) return;
    setState(() {
      _status = 'JSON restore finished. Check the transactions list.';
      _statusIsError = false;
    });
  }

  Future<void> _undoLastImport() async {
    final result = _lastImport;
    if (result == null) return;
    final removed = await widget.db.undoImport(
      result.insertedCodes,
      unparsedBodies: result.insertedUnparsedBodies,
    );
    if (!mounted) return;
    setState(() {
      _lastImport = null;
      _status = 'Import undone — $removed row'
          '${removed == 1 ? '' : 's'} removed.';
      _statusIsError = false;
    });
  }

  Future<void> _chooseFilter(bool start) async {
    final initial = start
        ? (_filteredFrom ?? DateTime.now())
        : (_filteredTo ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    final date = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      if (start) {
        _filteredFrom = date;
        if (_filteredTo != null && _filteredTo!.isBefore(date)) {
          _filteredTo = null;
        }
      } else {
        _filteredTo = DateTime(date.year, date.month, date.day, 23, 59, 59);
        if (_filteredFrom != null && _filteredFrom!.isAfter(_filteredTo!)) {
          _filteredFrom = null;
        }
      }
    });
  }

  String get _filterLabel {
    final parts = <String>[];
    if (_filteredFrom != null) {
      parts.add(DateFormat('d MMM y').format(_filteredFrom!));
    }
    if (_filteredTo != null) {
      parts.add('– ${DateFormat('d MMM y').format(_filteredTo!)}');
    }
    if (_filteredCategory != null) parts.add(_filteredCategory!);
    return parts.isEmpty ? 'All transactions' : parts.join(' · ');
  }

  Widget _filterSection(ColorScheme cs) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: Icons.filter_alt_rounded,
                color: cs.primary,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Export a filtered set',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      'Choose a range and category, then share a CSV or a full '
                      'JSON backup containing only those transactions. JSON '
                      'also includes your categories, budgets, rules, tags and '
                      'assets.',
                      style:
                          TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _chooseFilter(true),
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(_filteredFrom == null
                      ? 'Start date'
                      : DateFormat('d MMM y').format(_filteredFrom!)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _chooseFilter(false),
                  icon: const Icon(Icons.event_available_rounded, size: 18),
                  label: Text(_filteredTo == null
                      ? 'End date'
                      : DateFormat('d MMM y').format(_filteredTo!)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            value: _filteredCategory,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('All categories'),
              ),
              for (final category in _categories)
                DropdownMenuItem<String?>(
                  value: category,
                  child: Text(category),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _filteredCategory = value),
          ),
          const SizedBox(height: 4),
          Text(
            'Filter: $_filterLabel',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _exportFiltered(json: false),
                  icon: const Icon(Icons.table_view_rounded),
                  label: const Text('Share CSV'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _exportFiltered(json: true),
                  icon: const Icon(Icons.data_object_rounded),
                  label: const Text('Share JSON'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _exportPdf,
              icon: const Icon(Icons.picture_as_pdf_rounded),
              label: const Text('Share PDF'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _importSection(ColorScheme cs) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: Icons.upload_file_rounded,
                color: AppColors.chart[1],
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Import a statement CSV',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      'Pick a CSV from the M-Pesa app. You will see how many '
                      'rows are new, duplicates and errors before anything is '
                      'saved, and can undo the import afterwards.',
                      style:
                          TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _importCsv,
              icon: const Icon(Icons.description_rounded),
              label: const Text('Choose CSV & preview'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _restoreJson,
              icon: const Icon(Icons.data_object_rounded),
              label: const Text('Restore a JSON backup…'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _undoCard(ColorScheme cs, StatementCommitResult result) {
    return SoftCard(
      color: cs.secondaryContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.undo_rounded, color: cs.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Last import: ${result.added} new, '
                  '${result.duplicates} duplicate'
                  '${result.duplicates == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: cs.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            result.summary,
            style: TextStyle(fontSize: 12.5, color: cs.onSecondaryContainer),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: _undoLastImport,
              icon: const Icon(Icons.undo_rounded),
              label: const Text('Undo this import'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Back up & restore')),
      body: ContentWidth(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FadeSlideIn(
              index: 0,
              child: Text(
                'Import statements and export CSV or JSON, filtered by date and '
                'category if you want. A full backup also copies the whole '
                'database; restoring a backup can merge with or replace what '
                'is on the phone.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
              ),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              index: 1,
              child: _filterSection(cs),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 2,
              child: _importSection(cs),
            ),
            if (_lastImport != null) ...[
              const SizedBox(height: 12),
              FadeSlideIn(
                index: 3,
                child: _undoCard(cs, _lastImport!),
              ),
            ],
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 4,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.download_rounded,
                          color: cs.primary,
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Export full backup',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                'CSV of all transactions plus a copy of the '
                                'database. Share it or save it to a file.',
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
                        onPressed: _busy ? null : _export,
                        icon: const Icon(Icons.share_rounded),
                        label: const Text('Export & share'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeSlideIn(
              index: 5,
              child: SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: Icons.upload_file_rounded,
                          color: AppColors.chart[1],
                          size: 44,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Restore backup file',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                'Choose a .db file from a previous backup. '
                                'You can merge it or replace everything; the '
                                'schema version is checked first.',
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
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _restore,
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Restore from file…'),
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
            const SizedBox(height: 24),
            Center(
              child: Text(
                'Backups contain sensitive financial data. '
                'Store them somewhere safe.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

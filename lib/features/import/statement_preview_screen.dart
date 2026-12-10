import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/localization.dart';
import '../../core/models/mpesa_transaction.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import 'statement_import.dart';
import 'statement_preview.dart';

/// Shows what a statement import will do before anything is written, then
/// imports it and offers an undo.
class StatementPreviewScreen extends StatefulWidget {
  const StatementPreviewScreen({
    super.key,
    required this.db,
    required this.csv,
    this.bytes,
    this.sourceName,
    this.onFinished,
  });

  final AppDb db;
  final String csv;

  /// Raw file bytes, when the caller has them. Checked before [csv] is parsed
  /// so a PDF is never sent to the CSV parser as text.
  final Uint8List? bytes;

  /// File name shown in the header (no path), for context.
  final String? sourceName;

  /// Called with the commit result when the user finishes (including after an
  /// undo) so the caller can offer its own undo affordance.
  final ValueChanged<StatementCommitResult>? onFinished;

  @override
  State<StatementPreviewScreen> createState() => _StatementPreviewScreenState();
}

class _StatementPreviewScreenState extends State<StatementPreviewScreen> {
  final StatementPreviewer _previewer = const StatementPreviewer();
  final StatementCommitter _committer = const StatementCommitter();

  StatementPreview? _preview;
  StatementCommitResult? _result;
  Object? _error;
  bool _loading = true;
  bool _committing = false;
  bool _undone = false;
  bool _pdfUnsupported = false;

  @override
  void initState() {
    super.initState();
    if (_isPdfStatement) {
      // Never parse or commit a PDF: the message explains how to get a CSV.
      _pdfUnsupported = true;
      _loading = false;
    } else {
      _load();
    }
  }

  bool get _isPdfStatement {
    if (looksLikePdfFile(fileName: widget.sourceName, bytes: widget.bytes)) {
      return true;
    }
    // Fallback for callers that only have text (e.g. a PDF decoded as UTF-8).
    final head = widget.csv.isEmpty
        ? ''
        : (widget.csv.length > 1024
            ? widget.csv.substring(0, 1024)
            : widget.csv);
    return head.replaceFirst('\uFEFF', '').trimLeft().startsWith('%PDF');
  }

  String _appBarTitle(BuildContext context) {
    final s = AppStrings.of(context);
    if (_pdfUnsupported) return s.t('import.pdfUnsupportedTitle');
    return widget.sourceName == null
        ? s.t('import.previewTitle')
        : s.f('import.previewWithName', {'name': widget.sourceName!});
  }

  Future<void> _load() async {
    try {
      final preview = await _previewer.preview(widget.db, widget.csv);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _commit() async {
    final preview = _preview;
    if (preview == null || _committing) return;
    setState(() => _committing = true);
    final progress = ValueNotifier<(int, int)>((0, 0));
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder<(int, int)>(
            valueListenable: progress,
            builder: (_, p, __) {
              final (done, total) = p;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  const Icon(Icons.upload_file_rounded, size: 40),
                  const SizedBox(height: 16),
                  Text(
                    total == 0
                        ? 'Checking the statement…'
                        : 'Importing $done of $total',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 8,
                      value: total == 0 ? null : done / total,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              );
            },
          ),
        ),
      ),
    );

    try {
      final result = await _committer.commit(
        widget.db,
        preview,
        onProgress: (done, total) => progress.value = (done, total),
      );
      if (!mounted) return;
      nav.pop();
      setState(() {
        _result = result;
        _committing = false;
      });
    } catch (e) {
      if (!mounted) return;
      nav.pop();
      setState(() => _committing = false);
      messenger.showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    } finally {
      progress.dispose();
    }
  }

  Future<void> _undo() async {
    final result = _result;
    if (result == null || _undone) return;
    final removed = await widget.db.undoImport(
      result.insertedCodes,
      unparsedBodies: result.insertedUnparsedBodies,
    );
    if (!mounted) return;
    setState(() => _undone = true);
    widget.onFinished?.call(result);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(
              'Import undone — $removed row${removed == 1 ? '' : 's'} removed.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_appBarTitle(context)),
      ),
      body: _pdfUnsupported
          ? _pdfView(cs)
          : _loading
              ? const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text(
                        'Checking the statement against what is already saved…'),
                  ]),
                )
              : _error != null
                  ? _errorView(cs)
                  : _result != null
                      ? _resultView(cs)
                      : _previewView(cs),
    );
  }

  Widget _pdfView(ColorScheme cs) {
    final s = AppStrings.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SoftCard(
          color: cs.errorContainer,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.picture_as_pdf_rounded,
                      color: cs.onErrorContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.t('import.pdfUnsupportedTitle'),
                      style: TextStyle(
                        color: cs.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.sourceName != null) ...[
                const SizedBox(height: 12),
                Text(
                  s.f('import.file', {'name': widget.sourceName!}),
                  style: TextStyle(
                    color: cs.onErrorContainer.withValues(alpha: 0.85),
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                s.t('import.pdfUnsupportedBody'),
                style: TextStyle(color: cs.onErrorContainer),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(s.t('import.back')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorView(ColorScheme cs) {
    final message = _error is StatementFormatException
        ? (_error as StatementFormatException).message
        : 'This file could not be read.\n\n$_error';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SoftCard(
          color: cs.errorContainer,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: cs.onErrorContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Nothing was imported',
                      style: TextStyle(
                        color: cs.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: TextStyle(color: cs.onErrorContainer),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Back'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _previewView(ColorScheme cs) {
    final preview = _preview!;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            index: 0,
            child: Text(
              'Nothing is saved yet. Check the counts, then import.',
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
                  Text(preview.headline,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    '${preview.scanned} rows found'
                    '${preview.skippedNotCompleted > 0 ? ' · ${preview.skippedNotCompleted} not completed' : ''}',
                    style:
                        TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  _SummaryRow(
                    label: 'New transactions',
                    value: '${preview.newCount}',
                    color: cs.primary,
                  ),
                  _SummaryRow(
                    label: 'Duplicates skipped',
                    value: '${preview.duplicateCount}',
                    color: cs.outline,
                  ),
                  _SummaryRow(
                    label: 'Not recognised (saved for review)',
                    value: '${preview.errorCount}',
                    color: AppColors.warning(context),
                  ),
                  if (preview.skippedNotCompleted > 0)
                    _SummaryRow(
                      label: 'Not completed (not imported)',
                      value: '${preview.skippedNotCompleted}',
                      color: cs.outline,
                    ),
                ],
              ),
            ),
          ),
          if (preview.newCount > 0) ...[
            const SizedBox(height: 20),
            SectionHeader('Ready to import'),
            FadeSlideIn(
              index: 2,
              child: SoftCard(
                child: Column(
                  children: [
                    for (var i = 0; i < preview.toImport.length && i < 12; i++)
                      _ReadyRow(preview.toImport[i]),
                    if (preview.newCount > 12)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Text(
                          '+${preview.newCount - 12} more transaction(s) '
                          'will be added.',
                          style: TextStyle(
                              fontSize: 12.5, color: cs.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (preview.duplicates.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader('Duplicates skipped'),
            FadeSlideIn(
              index: 3,
              child: SoftCard(
                child: Column(
                  children: [
                    for (final entry in preview.duplicates.take(5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.copy_all_rounded),
                        title: Text(
                            entry.tx?.counterparty ?? 'Existing transaction'),
                        subtitle: Text(
                          'Receipt ${entry.tx?.code ?? '·'} · '
                          '${_formatDate(entry.tx?.timestamp)}',
                        ),
                        dense: true,
                      ),
                    if (preview.duplicates.length > 5)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '+${preview.duplicates.length - 5} more duplicate(s)',
                          style: TextStyle(
                              fontSize: 12.5, color: cs.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (preview.errors.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader('Not recognised'),
            FadeSlideIn(
              index: 4,
              child: SoftCard(
                color: cs.errorContainer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'These lines will be saved as unparsed so nothing is '
                      'lost. Check them in the statement and re-import the '
                      'fixed file.',
                      style: TextStyle(
                        color: cs.onErrorContainer,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final entry in preview.errors) _ErrorRow(entry, cs),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (_committing) ...[
            const LinearProgressIndicator(minHeight: 8),
            const SizedBox(height: 8),
            Text('Importing…', style: TextStyle(color: cs.onSurfaceVariant)),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _committing || preview.newCount == 0 ? null : _commit,
              icon: const Icon(Icons.check_rounded),
              label: Text(
                preview.newCount == 0
                    ? 'Nothing new to import'
                    : 'Import ${preview.newCount} new '
                        'transaction${preview.newCount == 1 ? '' : 's'}',
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _committing ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultView(ColorScheme cs) {
    final result = _result!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: SoftCard(
          color: _undone ? cs.surfaceContainerHigh : cs.primaryContainer,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _undone ? Icons.undo_rounded : Icons.check_circle_rounded,
                    color:
                        _undone ? cs.onSurfaceVariant : cs.onPrimaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _undone ? 'Import undone' : 'Import complete',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _undone ? cs.onSurface : cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _undone
                    ? 'The imported rows were removed. Your earlier data is unchanged.'
                    : result.summary,
                style: TextStyle(
                  color: _undone ? cs.onSurfaceVariant : cs.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 16),
              if (!_undone) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: _undo,
                    icon: const Icon(Icons.undo_rounded),
                    label: const Text('Undo import'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    widget.onFinished?.call(result);
                    Navigator.of(context).pop();
                  },
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime? dt) =>
      dt == null ? 'no date' : DateFormat('d MMM y, h:mm a').format(dt);
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(fontSize: 13.5, color: cs.onSurface)),
          ),
          Semantics(
            label: '$value, $label',
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadyRow extends StatelessWidget {
  const _ReadyRow(this.tx);

  final MpesaTransaction tx;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        tx.isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
        color: tx.isIncome
            ? AppColors.income(context)
            : AppColors.expense(context),
      ),
      title: Text(tx.counterparty ?? tx.type.name,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${tx.type.name} · ${_fmt(tx.timestamp)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        '${tx.isIncome ? '+' : '-'} ${ksh2(tx.amount)}',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }

  static String _fmt(DateTime? dt) =>
      dt == null ? 'no date' : DateFormat('d MMM y, h:mm a').format(dt);
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow(this.entry, this.cs);

  final StatementPreviewEntry entry;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    final where = entry.line > 0 ? 'Line ${entry.line}' : 'A row';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$where — ${entry.message}',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cs.onErrorContainer)),
          const SizedBox(height: 2),
          Text(
            entry.raw,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontFamily: 'monospace',
              color: cs.onErrorContainer.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

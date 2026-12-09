import 'dart:async';
import 'dart:isolate';

import 'package:drift/drift.dart'
    show InsertMode, Value;

import '../../core/bucket.dart';
import '../../core/models/mpesa_transaction.dart';
import '../../data/database.dart';
import '../categorize/categorizer.dart';
import 'statement_import.dart';

/// What happened to one row of a statement while it is being previewed.
enum PreviewKind {
  /// Valid and not in the database yet: it will be imported.
  ready,

  /// Valid, but the receipt number already exists (or was deleted).
  duplicate,

  /// Could not be understood; the raw line is saved as unparsed on commit.
  error,

  /// Excluded because the statement status was not completed.
  skipped,
}

/// One row shown on the preview screen. [line] is the 1-based line in the CSV
/// (the header is line 1), so errors can point at the exact row.
class StatementPreviewEntry {
  const StatementPreviewEntry({
    required this.line,
    required this.kind,
    required this.raw,
    this.message,
    this.tx,
  });

  final int line;
  final PreviewKind kind;
  final String raw;
  final String? message;
  final MpesaTransaction? tx;
}

/// The read-only result of looking a statement over before anything is written.
class StatementPreview {
  const StatementPreview({
    required this.entries,
    required this.skippedNotCompleted,
  });

  final List<StatementPreviewEntry> entries;

  /// Data rows whose status was not completed: not transactions and not stored.
  final int skippedNotCompleted;

  int get newCount => entries.where((e) => e.kind == PreviewKind.ready).length;
  int get duplicateCount =>
      entries.where((e) => e.kind == PreviewKind.duplicate).length;
  int get errorCount => entries.where((e) => e.kind == PreviewKind.error).length;
  int get scanned => entries.length + skippedNotCompleted;

  List<MpesaTransaction> get toImport => entries
      .where((e) => e.kind == PreviewKind.ready)
      .map((e) => e.tx!)
      .toList();

  /// Raw lines that will be saved to the unparsed table when the import runs.
  List<String> get unparsedBodies => entries
      .where((e) => e.kind == PreviewKind.error)
      .map((e) => e.raw)
      .toList();

  List<StatementPreviewEntry> get errors =>
      entries.where((e) => e.kind == PreviewKind.error).toList();

  List<StatementPreviewEntry> get duplicates => entries
      .where((e) => e.kind == PreviewKind.duplicate)
      .toList();

  String get headline {
    if (scanned == 0) return 'No statement rows found.';
    if (newCount == 0) {
      return 'Nothing new to import — $duplicateCount duplicate(s).';
    }
    return '$newCount new transaction${newCount == 1 ? '' : 's'} to import.';
  }
}

/// Reads and checks a statement without changing the database.
///
/// Parsing happens in an isolate for large files so the UI keeps painting.
class StatementPreviewer {
  const StatementPreviewer();

  /// Below this size the parse is cheap enough to keep on the UI isolate.
  static const int isolateThreshold = 128 * 1024;

  Future<StatementPreview> preview(AppDb db, String csv) async {
    final parsed = await _parse(csv);

    final codes = <String>[];
    for (final row in parsed.rows) {
      final tx = row.tx;
      if (tx != null) codes.add(tx.code);
    }
    final taken = await _existingCodes(db, codes.toList());

    final entries = <StatementPreviewEntry>[];
    for (final row in parsed.rows) {
      final tx = row.tx;
      if (tx == null) {
        entries.add(StatementPreviewEntry(
          line: row.line,
          kind: PreviewKind.error,
          raw: row.raw,
          message: row.error ?? 'Could not read this row.',
        ));
      } else if (taken.contains(tx.code)) {
        entries.add(StatementPreviewEntry(
          line: row.line,
          kind: PreviewKind.duplicate,
          raw: row.raw,
          message: 'Receipt ${tx.code} is already saved',
          tx: tx,
        ));
      } else {
        entries.add(StatementPreviewEntry(
          line: row.line,
          kind: PreviewKind.ready,
          raw: row.raw,
          tx: tx,
        ));
      }
    }

    return StatementPreview(
      entries: entries,
      skippedNotCompleted: parsed.skippedNotCompleted,
    );
  }

  Future<StatementCsvParseResult> _parse(String csv) async {
    if (csv.length <= isolateThreshold) return StatementCsvParser.parse(csv);
    try {
      return await Isolate.run(() => StatementCsvParser.parse(csv));
    } on StatementFormatException {
      rethrow;
    } catch (e) {
      throw StatementFormatException(
        'This CSV could not be read: $e\nCheck that it is a plain-text M-Pesa '
        'statement export and try again.',
      );
    }
  }

  /// Existing transaction and deleted-receipt codes, in chunks (SQLite has a
  /// limit on how many values one IN list can hold).
  Future<Set<String>> _existingCodes(AppDb db, List<String> codes) async {
    final taken = <String>{};
    for (var i = 0; i < codes.length; i += 500) {
      final chunk = codes.sublist(i, (i + 500).clamp(0, codes.length));
      final existing = await (db.select(db.transactions)
            ..where((t) => t.code.isIn(chunk)))
          .get();
      taken.addAll(existing.map((r) => r.code));
      final deleted = await (db.select(db.deletedTransactions)
            ..where((d) => d.code.isIn(chunk)))
          .get();
      taken.addAll(deleted.map((d) => d.code));
    }
    return taken;
  }
}

/// What a commit did, returned so the UI can show a summary and offer an undo.
class StatementCommitResult {
  const StatementCommitResult({
    required this.scanned,
    required this.added,
    required this.duplicates,
    required this.unparsed,
    required this.skippedNotCompleted,
    required this.insertedCodes,
    required this.insertedUnparsedBodies,
  });

  final int scanned;
  final int added;
  final int duplicates;
  final int unparsed;
  final int skippedNotCompleted;
  final List<String> insertedCodes;

  /// Only the unparsed lines this import added to the database (undo can remove
  /// exactly those and nothing else).
  final List<String> insertedUnparsedBodies;

  String get summary =>
      '$added new transaction${added == 1 ? '' : 's'}, '
      '$duplicates duplicate${duplicates == 1 ? '' : 's'} skipped'
      '${unparsed > 0 ? ', $unparsed not recognised' : ''}'
      '${skippedNotCompleted > 0 ? ', $skippedNotCompleted not completed' : ''}.';
}

/// Writes a previewed statement to the database.
///
/// Rows are re-checked immediately before insertion, so a preview that went
/// stale (e.g. the user deleted something meanwhile) cannot create duplicates.
class StatementCommitter {
  const StatementCommitter();

  Future<StatementCommitResult> commit(
    AppDb db,
    StatementPreview preview, {
    void Function(int done, int total)? onProgress,
  }) async {
    final ready = preview.toImport;
    final codes = ready.map((t) => t.code).toList();
    final takenBefore = await _existingCodes(db, codes);

    final categorizer = Categorizer(await db.learnedRules());
    final toInsert = <MpesaTransaction>[];
    for (final tx in ready) {
      if (!takenBefore.contains(tx.code)) toInsert.add(tx);
    }

    final before = (await db.select(db.transactions).get()).length;
    final insertedUnparsed = <String>[];

    await db.transaction(() async {
      for (var i = 0; i < toInsert.length; i++) {
        final tx = toInsert[i];
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                code: tx.code,
                type: tx.type.name,
                amount: tx.amount,
                fee: Value(tx.fee),
                balance: Value(tx.balance),
                counterparty: Value(tx.counterparty),
                account: Value(tx.account),
                timestamp: tx.timestamp ?? DateTime.now(),
                category: Value(categorizer.categorize(tx)),
                source: const Value('csv'),
                bucket: Value(defaultBucketForType(tx.type.name)),
                note: const Value(null),
                raw: tx.raw,
                categoryLocked: const Value(false),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        final done = i + 1;
        if (done % 100 == 0 || done == toInsert.length) {
          onProgress?.call(done, toInsert.length);
          await Future<void>.delayed(Duration.zero);
        }
      }

      final knownUnparsed = (await db.select(db.unparsedMessages).get())
          .map((r) => r.body)
          .toSet();
      for (final body in preview.unparsedBodies) {
        if (knownUnparsed.contains(body)) continue;
        await db.addUnparsed(body, null);
        knownUnparsed.add(body);
        insertedUnparsed.add(body);
      }
    });

    final after = (await db.select(db.transactions).get()).length;
    final added = after - before;
    final insertedCodes = <String>[];
    if (added > 0) {
      final takenAfter = await _existingCodes(db, codes);
      for (final code in codes) {
        if (!takenBefore.contains(code) && takenAfter.contains(code)) {
          insertedCodes.add(code);
        }
      }
    }

    return StatementCommitResult(
      scanned: preview.scanned,
      added: added,
      duplicates:
          preview.duplicateCount + (ready.length - insertedCodes.length),
      unparsed: insertedUnparsed.length,
      skippedNotCompleted: preview.skippedNotCompleted,
      insertedCodes: insertedCodes,
      insertedUnparsedBodies: insertedUnparsed,
    );
  }

  Future<Set<String>> _existingCodes(AppDb db, List<String> codes) async {
    final taken = <String>{};
    for (var i = 0; i < codes.length; i += 500) {
      final chunk = codes.sublist(i, (i + 500).clamp(0, codes.length));
      final existing = await (db.select(db.transactions)
            ..where((t) => t.code.isIn(chunk)))
          .get();
      taken.addAll(existing.map((r) => r.code));
      final deleted = await (db.select(db.deletedTransactions)
            ..where((d) => d.code.isIn(chunk)))
          .get();
      taken.addAll(deleted.map((d) => d.code));
    }
    return taken;
  }
}

/// Removes what an import added so the user can put it back.
///
/// Rows are deleted directly, not recorded as deleted: undoing an import should
/// not make a re-import skip the same receipts.
extension ImportUndo on AppDb {
  Future<int> undoImport(
    List<String> codes, {
    List<String> unparsedBodies = const [],
  }) async {
    return transaction(() async {
      var removed = 0;
      for (var i = 0; i < codes.length; i += 500) {
        final chunk = codes.sublist(i, (i + 500).clamp(0, codes.length));
        removed +=
            await (delete(transactions)..where((t) => t.code.isIn(chunk))).go();
      }
      for (var i = 0; i < unparsedBodies.length; i += 500) {
        final chunk =
            unparsedBodies.sublist(i, (i + 500).clamp(0, unparsedBodies.length));
        removed += await (delete(unparsedMessages)
              ..where((u) => u.body.isIn(chunk)))
            .go();
      }
      return removed;
    });
  }
}
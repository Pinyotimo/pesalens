import 'package:drift/drift.dart' show InsertMode, Value;

import '../../data/database.dart';

/// Header of the transaction CSV export. The order is part of the file format:
/// [decodeTransactionsCsv] reads columns by these names.
const List<String> kTransactionCsvHeaders = <String>[
  'code',
  'type',
  'amount',
  'fee',
  'balance',
  'counterparty',
  'account',
  'timestamp',
  'category',
  'bucket',
  'source',
  'note',
  'raw',
  'category_locked',
];

/// One row of a transaction CSV export, typed so it can be written back.
class CsvTransaction {
  const CsvTransaction({
    required this.code,
    required this.type,
    required this.amount,
    required this.fee,
    required this.balance,
    required this.counterparty,
    required this.account,
    required this.timestamp,
    required this.category,
    required this.bucket,
    required this.source,
    required this.note,
    required this.raw,
    this.categoryLocked = false,
  });

  final String code;
  final String type;
  final double amount;
  final double fee;
  final double? balance;
  final String? counterparty;
  final String? account;
  final DateTime timestamp;
  final String category;
  final String bucket;
  final String source;
  final String? note;
  final String raw;
  final bool categoryLocked;
}

/// A CSV export plus how many rows it holds.
class CsvExport {
  const CsvExport(this.csv, this.transactionCount);

  final String csv;
  final int transactionCount;
}

/// Encodes [rows] as RFC 4180 CSV. Null optional fields become empty cells.
String encodeTransactionsCsv(List<TxRow> rows) {
  final out = StringBuffer()
    ..write(kTransactionCsvHeaders.join(','))
    ..write('\n');
  for (final row in rows) {
    out.write([
      row.code,
      row.type,
      _number(row.amount),
      _number(row.fee),
      row.balance == null ? '' : _number(row.balance!),
      row.counterparty ?? '',
      row.account ?? '',
      row.timestamp.toIso8601String(),
      row.category,
      row.bucket,
      row.source,
      row.note ?? '',
      row.raw,
      row.categoryLocked ? '1' : '0',
    ].map(_csvField).join(','));
    out.write('\n');
  }
  return out.toString();
}

/// Reads a CSV produced by [encodeTransactionsCsv] (or a compatible export).
List<CsvTransaction> decodeTransactionsCsv(String csv) {
  final rows = _parseCsv(csv);
  if (rows.isEmpty) throw const FormatException('The CSV file is empty.');

  final header = rows.first;
  final index = <String, int>{
    for (var i = 0; i < header.length; i++) header[i].trim(): i,
  };
  for (final column in kTransactionCsvHeaders) {
    if (!index.containsKey(column)) {
      throw FormatException('Missing column "$column" in the CSV file.');
    }
  }

  final parsed = <CsvTransaction>[];
  for (var r = 1; r < rows.length; r++) {
    final row = rows[r];
    if (row.every((cell) => cell.trim().isEmpty)) continue;

    String? cell(String column) {
      final i = index[column]!;
      return i < row.length ? row[i] : null;
    }

    final code = (cell('code') ?? '').trim();
    if (code.isEmpty) continue;

    parsed.add(CsvTransaction(
      code: code,
      type: (cell('type') ?? '').trim().isEmpty
          ? 'unknown'
          : cell('type')!.trim(),
      amount: _parseDouble(cell('amount'), 'amount', r),
      fee: _parseDouble(cell('fee'), 'fee', r),
      balance: _parseOptionalDouble(cell('balance'), r),
      counterparty: _nullableCell(cell('counterparty')),
      account: _nullableCell(cell('account')),
      timestamp: DateTime.parse(_required(cell('timestamp'), 'timestamp', r)),
      category: _required(cell('category'), 'category', r),
      bucket: _required(cell('bucket'), 'bucket', r),
      source: _required(cell('source'), 'source', r),
      note: _nullableCell(cell('note')),
      raw: cell('raw') ?? '',
      categoryLocked: (cell('category_locked') ?? '0').trim() == '1',
    ));
  }
  return parsed;
}

/// Writes [rows] into [db] (skipping transaction codes that already exist).
/// Returns how many rows were inserted.
Future<int> importTransactionsCsv(AppDb db, String csv) async {
  final rows = decodeTransactionsCsv(csv);
  final before = (await db.select(db.transactions).get()).length;
  await db.transaction(() async {
    for (final row in rows) {
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              code: row.code,
              type: row.type,
              amount: row.amount,
              fee: Value(row.fee),
              balance: Value(row.balance),
              counterparty: Value(row.counterparty),
              account: Value(row.account),
              timestamp: row.timestamp,
              category: Value(row.category),
              bucket: Value(row.bucket),
              source: Value(row.source),
              note: Value(row.note),
              raw: row.raw,
              categoryLocked: Value(row.categoryLocked),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  });
  final after = (await db.select(db.transactions).get()).length;
  return after - before;
}

String _number(double value) => value.toString();

String _csvField(String value) {
  final needsQuotes = value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r');
  final escaped = value.replaceAll('"', '""');
  return needsQuotes ? '"$escaped"' : escaped;
}

String? _nullableCell(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : value;
}

String _required(String? value, String column, int row) {
  if (value == null || value.isEmpty) {
    throw FormatException('Row $row: missing "$column".');
  }
  return value;
}

double _parseDouble(String? value, String column, int row) {
  if (value == null || value.isEmpty) {
    throw FormatException('Row $row: missing "$column".');
  }
  final parsed = double.tryParse(value);
  if (parsed == null) {
    throw FormatException('Row $row: "$column" is not a number: "$value".');
  }
  return parsed;
}

double? _parseOptionalDouble(String? value, int row) {
  if (value == null || value.isEmpty) return null;
  final parsed = double.tryParse(value);
  if (parsed == null) {
    throw FormatException('Row $row: "balance" is not a number: "$value".');
  }
  return parsed;
}

/// Minimal RFC 4180 reader: quoted fields may contain commas, quotes and
/// newlines; "" inside a quoted field is a literal quote.
List<List<String>> _parseCsv(String input) {
  final rows = <List<String>>[];
  final row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  var i = 0;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    row.add(field.toString());
    field.clear();
    rows.add(List<String>.from(row));
    row.clear();
  }

  while (i < input.length) {
    final char = input[i];
    if (inQuotes) {
      if (char == '"') {
        if (i + 1 < input.length && input[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(char);
      }
    } else if (char == '"') {
      inQuotes = true;
    } else if (char == ',') {
      endField();
    } else if (char == '\n') {
      endRow();
    } else if (char == '\r') {
      if (i + 1 < input.length && input[i + 1] == '\n') i++;
      endRow();
    } else {
      field.write(char);
    }
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}
